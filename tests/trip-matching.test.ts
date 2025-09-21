import { describe, expect, it, beforeEach } from "vitest";
import { Cl } from "@stacks/transactions";

const accounts = simnet.getAccounts();
const address1 = accounts.get("wallet_1")!;
const address2 = accounts.get("wallet_2")!;
const address3 = accounts.get("wallet_3")!;

/*
  The test below is an example. To learn more, read the testing documentation here:
  https://docs.hiro.so/clarinet/feature-guides/test-contract-with-clarinet-sdk
*/

describe("Trip Matching Contract", () => {
  beforeEach(() => {
    // Reset the simnet state before each test
  });

  describe("User Profile Management", () => {
    it("should allow users to create profiles", () => {
      const { result } = simnet.callPublicFn(
        "trip-matching",
        "create-user-profile",
        [
          Cl.stringAscii("John Doe"),
          Cl.stringAscii("555-0123"),
          Cl.stringAscii("john@example.com"),
          Cl.bool(false), // no smoking
          Cl.bool(true),  // music ok
          Cl.stringAscii("moderate"),
          Cl.stringAscii("cool")
        ],
        address1
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should prevent duplicate profile creation", () => {
      // Create first profile
      simnet.callPublicFn(
        "trip-matching",
        "create-user-profile",
        [
          Cl.stringAscii("John Doe"),
          Cl.stringAscii("555-0123"),
          Cl.stringAscii("john@example.com"),
          Cl.bool(false),
          Cl.bool(true),
          Cl.stringAscii("moderate"),
          Cl.stringAscii("cool")
        ],
        address1
      );

      // Try to create duplicate
      const { result } = simnet.callPublicFn(
        "trip-matching",
        "create-user-profile",
        [
          Cl.stringAscii("John Smith"),
          Cl.stringAscii("555-9999"),
          Cl.stringAscii("johnsmith@example.com"),
          Cl.bool(true),
          Cl.bool(false),
          Cl.stringAscii("quiet"),
          Cl.stringAscii("warm")
        ],
        address1
      );
      
      expect(result).toBeErr(Cl.uint(104)); // err-already-exists
    });

    it("should retrieve user profiles correctly", () => {
      // Create profile
      simnet.callPublicFn(
        "trip-matching",
        "create-user-profile",
        [
          Cl.stringAscii("Alice Johnson"),
          Cl.stringAscii("555-0456"),
          Cl.stringAscii("alice@example.com"),
          Cl.bool(false),
          Cl.bool(true),
          Cl.stringAscii("chatty"),
          Cl.stringAscii("moderate")
        ],
        address2
      );

      const { result } = simnet.callReadOnlyFn(
        "trip-matching",
        "get-user-profile",
        [Cl.principal(address2)],
        address1
      );
      
      expect(result).toBeSome();
    });
  });

  describe("Trip Posting", () => {
    beforeEach(() => {
      // Create user profile for driver
      simnet.callPublicFn(
        "trip-matching",
        "create-user-profile",
        [
          Cl.stringAscii("Driver Bob"),
          Cl.stringAscii("555-0789"),
          Cl.stringAscii("bob@example.com"),
          Cl.bool(false),
          Cl.bool(true),
          Cl.stringAscii("moderate"),
          Cl.stringAscii("cool")
        ],
        address1
      );
    });

    it("should allow drivers to post trips", () => {
      const { result } = simnet.callPublicFn(
        "trip-matching",
        "post-trip",
        [
          Cl.int(374500), // origin lat (37.45 * 10000)
          Cl.int(-1221000), // origin lng (-122.1 * 10000)
          Cl.int(374600), // dest lat
          Cl.int(-1220500), // dest lng
          Cl.uint(1000000), // departure time (future block)
          Cl.uint(3), // available seats
          Cl.uint(1500), // price per seat (15.00 in cents)
          Cl.bool(false), // not recurring
          Cl.list([]), // no recurring days
          Cl.bool(false), // no smoking
          Cl.bool(true), // music ok
          Cl.stringAscii("moderate"), // conversation
          Cl.stringAscii("cool"), // temperature
          Cl.stringAscii("Toyota"), // make
          Cl.stringAscii("Camry"), // model
          Cl.uint(2020), // year
          Cl.stringAscii("Blue"), // color
          Cl.stringAscii("ABC123"), // license plate
          Cl.none() // no notes
        ],
        address1
      );
      
      expect(result).toBeOk(Cl.uint(1)); // First trip ID
    });

    it("should validate trip coordinates", () => {
      const { result } = simnet.callPublicFn(
        "trip-matching",
        "post-trip",
        [
          Cl.int(999999999), // invalid lat
          Cl.int(-1221000),
          Cl.int(374600),
          Cl.int(-1220500),
          Cl.uint(1000000),
          Cl.uint(3),
          Cl.uint(1500),
          Cl.bool(false),
          Cl.list([]),
          Cl.bool(false),
          Cl.bool(true),
          Cl.stringAscii("moderate"),
          Cl.stringAscii("cool"),
          Cl.stringAscii("Toyota"),
          Cl.stringAscii("Camry"),
          Cl.uint(2020),
          Cl.stringAscii("Blue"),
          Cl.stringAscii("ABC123"),
          Cl.none()
        ],
        address1
      );
      
      expect(result).toBeErr(Cl.uint(103)); // err-invalid-input
    });

    it("should require user profile to post trips", () => {
      const { result } = simnet.callPublicFn(
        "trip-matching",
        "post-trip",
        [
          Cl.int(374500),
          Cl.int(-1221000),
          Cl.int(374600),
          Cl.int(-1220500),
          Cl.uint(1000000),
          Cl.uint(3),
          Cl.uint(1500),
          Cl.bool(false),
          Cl.list([]),
          Cl.bool(false),
          Cl.bool(true),
          Cl.stringAscii("moderate"),
          Cl.stringAscii("cool"),
          Cl.stringAscii("Toyota"),
          Cl.stringAscii("Camry"),
          Cl.uint(2020),
          Cl.stringAscii("Blue"),
          Cl.stringAscii("ABC123"),
          Cl.none()
        ],
        address3 // No profile created for address3
      );
      
      expect(result).toBeErr(Cl.uint(102)); // err-unauthorized
    });
  });

  describe("Ride Requests", () => {
    beforeEach(() => {
      // Create passenger profile
      simnet.callPublicFn(
        "trip-matching",
        "create-user-profile",
        [
          Cl.stringAscii("Passenger Carol"),
          Cl.stringAscii("555-0321"),
          Cl.stringAscii("carol@example.com"),
          Cl.bool(false),
          Cl.bool(true),
          Cl.stringAscii("quiet"),
          Cl.stringAscii("warm")
        ],
        address2
      );
    });

    it("should allow passengers to request rides", () => {
      const { result } = simnet.callPublicFn(
        "trip-matching",
        "request-ride",
        [
          Cl.int(374510), // origin lat
          Cl.int(-1220900), // origin lng
          Cl.int(374590), // dest lat
          Cl.int(-1220400), // dest lng
          Cl.uint(1000100), // desired time
          Cl.uint(30), // 30 minute flexibility
          Cl.uint(2000), // max price $20.00
          Cl.uint(1), // seats needed
          Cl.bool(false), // no smoking
          Cl.bool(true), // music ok
          Cl.stringAscii("quiet"), // conversation
          Cl.stringAscii("warm"), // temperature
          Cl.none() // no notes
        ],
        address2
      );
      
      expect(result).toBeOk(Cl.uint(1)); // First request ID
    });

    it("should validate request coordinates", () => {
      const { result } = simnet.callPublicFn(
        "trip-matching",
        "request-ride",
        [
          Cl.int(-999999999), // invalid lng
          Cl.int(-1220900),
          Cl.int(374590),
          Cl.int(-1220400),
          Cl.uint(1000100),
          Cl.uint(30),
          Cl.uint(2000),
          Cl.uint(1),
          Cl.bool(false),
          Cl.bool(true),
          Cl.stringAscii("quiet"),
          Cl.stringAscii("warm"),
          Cl.none()
        ],
        address2
      );
      
      expect(result).toBeErr(Cl.uint(103)); // err-invalid-input
    });
  });

  describe("Trip Matching", () => {
    beforeEach(() => {
      // Create driver profile
      simnet.callPublicFn(
        "trip-matching",
        "create-user-profile",
        [
          Cl.stringAscii("Driver Dave"),
          Cl.stringAscii("555-0111"),
          Cl.stringAscii("dave@example.com"),
          Cl.bool(false),
          Cl.bool(true),
          Cl.stringAscii("moderate"),
          Cl.stringAscii("cool")
        ],
        address1
      );

      // Create passenger profile
      simnet.callPublicFn(
        "trip-matching",
        "create-user-profile",
        [
          Cl.stringAscii("Passenger Eve"),
          Cl.stringAscii("555-0222"),
          Cl.stringAscii("eve@example.com"),
          Cl.bool(false),
          Cl.bool(true),
          Cl.stringAscii("moderate"),
          Cl.stringAscii("cool")
        ],
        address2
      );

      // Post a trip
      simnet.callPublicFn(
        "trip-matching",
        "post-trip",
        [
          Cl.int(374500),
          Cl.int(-1221000),
          Cl.int(374600),
          Cl.int(-1220500),
          Cl.uint(1000000),
          Cl.uint(3),
          Cl.uint(1500),
          Cl.bool(false),
          Cl.list([]),
          Cl.bool(false),
          Cl.bool(true),
          Cl.stringAscii("moderate"),
          Cl.stringAscii("cool"),
          Cl.stringAscii("Honda"),
          Cl.stringAscii("Civic"),
          Cl.uint(2019),
          Cl.stringAscii("Red"),
          Cl.stringAscii("XYZ789"),
          Cl.none()
        ],
        address1
      );

      // Request a ride
      simnet.callPublicFn(
        "trip-matching",
        "request-ride",
        [
          Cl.int(374510),
          Cl.int(-1220900),
          Cl.int(374590),
          Cl.int(-1220400),
          Cl.uint(1000100),
          Cl.uint(30),
          Cl.uint(2000),
          Cl.uint(1),
          Cl.bool(false),
          Cl.bool(true),
          Cl.stringAscii("moderate"),
          Cl.stringAscii("cool"),
          Cl.none()
        ],
        address2
      );
    });

    it("should create matches between compatible trips and requests", () => {
      const { result } = simnet.callPublicFn(
        "trip-matching",
        "create-match",
        [
          Cl.uint(1), // trip-id
          Cl.uint(1), // request-id
          Cl.int(374510), // pickup lat
          Cl.int(-1220900), // pickup lng
          Cl.int(374590), // dropoff lat
          Cl.int(-1220400), // dropoff lng
          Cl.uint(1) // seats allocated
        ],
        address1 // Driver creates the match
      );
      
      expect(result).toBeOk(Cl.uint(1)); // First match ID
    });

    it("should allow both parties to confirm matches", () => {
      // Create match first
      simnet.callPublicFn(
        "trip-matching",
        "create-match",
        [
          Cl.uint(1),
          Cl.uint(1),
          Cl.int(374510),
          Cl.int(-1220900),
          Cl.int(374590),
          Cl.int(-1220400),
          Cl.uint(1)
        ],
        address1
      );

      // Driver confirms
      const driverConfirm = simnet.callPublicFn(
        "trip-matching",
        "confirm-match",
        [Cl.uint(1)],
        address1
      );
      expect(driverConfirm.result).toBeOk(Cl.bool(true));

      // Passenger confirms
      const passengerConfirm = simnet.callPublicFn(
        "trip-matching",
        "confirm-match",
        [Cl.uint(1)],
        address2
      );
      expect(passengerConfirm.result).toBeOk(Cl.bool(true));
    });

    it("should calculate compatibility scores", () => {
      const { result } = simnet.callReadOnlyFn(
        "trip-matching",
        "calculate-compatibility",
        [Cl.uint(1), Cl.uint(1)],
        address1
      );
      
      expect(result).toBeUint(); // Should return a numeric score
    });
  });

  describe("Trip Management", () => {
    beforeEach(() => {
      // Create driver profile and post trip
      simnet.callPublicFn(
        "trip-matching",
        "create-user-profile",
        [
          Cl.stringAscii("Driver Frank"),
          Cl.stringAscii("555-0333"),
          Cl.stringAscii("frank@example.com"),
          Cl.bool(false),
          Cl.bool(true),
          Cl.stringAscii("moderate"),
          Cl.stringAscii("cool")
        ],
        address1
      );

      simnet.callPublicFn(
        "trip-matching",
        "post-trip",
        [
          Cl.int(374500),
          Cl.int(-1221000),
          Cl.int(374600),
          Cl.int(-1220500),
          Cl.uint(1000000),
          Cl.uint(2),
          Cl.uint(1800),
          Cl.bool(false),
          Cl.list([]),
          Cl.bool(false),
          Cl.bool(true),
          Cl.stringAscii("moderate"),
          Cl.stringAscii("cool"),
          Cl.stringAscii("Ford"),
          Cl.stringAscii("Focus"),
          Cl.uint(2021),
          Cl.stringAscii("White"),
          Cl.stringAscii("DEF456"),
          Cl.none()
        ],
        address1
      );
    });

    it("should allow drivers to cancel their trips", () => {
      const { result } = simnet.callPublicFn(
        "trip-matching",
        "cancel-trip",
        [Cl.uint(1)],
        address1
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should prevent non-drivers from canceling trips", () => {
      const { result } = simnet.callPublicFn(
        "trip-matching",
        "cancel-trip",
        [Cl.uint(1)],
        address2 // Different address
      );
      
      expect(result).toBeErr(Cl.uint(102)); // err-unauthorized
    });

    it("should allow drivers to update trip status", () => {
      const { result } = simnet.callPublicFn(
        "trip-matching",
        "update-trip-status",
        [Cl.uint(1), Cl.uint(2)], // Set to full
        address1
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should allow drivers to complete trips", () => {
      const { result } = simnet.callPublicFn(
        "trip-matching",
        "complete-trip",
        [Cl.uint(1), Cl.uint(25000)], // 25km distance
        address1
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });
  });

  describe("Data Retrieval", () => {
    it("should retrieve trip details", () => {
      // Create profile and trip first
      simnet.callPublicFn(
        "trip-matching",
        "create-user-profile",
        [
          Cl.stringAscii("Driver Grace"),
          Cl.stringAscii("555-0444"),
          Cl.stringAscii("grace@example.com"),
          Cl.bool(false),
          Cl.bool(false),
          Cl.stringAscii("quiet"),
          Cl.stringAscii("warm")
        ],
        address1
      );

      simnet.callPublicFn(
        "trip-matching",
        "post-trip",
        [
          Cl.int(374700),
          Cl.int(-1219000),
          Cl.int(374800),
          Cl.int(-1218500),
          Cl.uint(1000200),
          Cl.uint(4),
          Cl.uint(1200),
          Cl.bool(true), // recurring
          Cl.list([Cl.uint(1), Cl.uint(2), Cl.uint(3)]), // Mon, Tue, Wed
          Cl.bool(false),
          Cl.bool(false),
          Cl.stringAscii("quiet"),
          Cl.stringAscii("warm"),
          Cl.stringAscii("Nissan"),
          Cl.stringAscii("Altima"),
          Cl.uint(2018),
          Cl.stringAscii("Silver"),
          Cl.stringAscii("GHI789"),
          Cl.some(Cl.stringAscii("Weekly commute to downtown"))
        ],
        address1
      );

      const { result } = simnet.callReadOnlyFn(
        "trip-matching",
        "get-trip",
        [Cl.uint(1)],
        address1
      );
      
      expect(result).toBeSome();
    });

    it("should check trip seat availability", () => {
      // Use existing trip from previous test
      const { result } = simnet.callReadOnlyFn(
        "trip-matching",
        "trip-has-seats",
        [Cl.uint(1)],
        address1
      );
      
      expect(result).toBeBool(true);
    });

    it("should retrieve platform settings", () => {
      const { result } = simnet.callReadOnlyFn(
        "trip-matching",
        "get-platform-settings",
        [],
        address1
      );
      
      expect(result).toBeTuple();
    });
  });

  describe("Platform Administration", () => {
    it("should allow contract owner to update platform fee", () => {
      // This test assumes the contract owner is the first address
      const { result } = simnet.callPublicFn(
        "trip-matching",
        "update-platform-fee",
        [Cl.uint(300)], // 3%
        address1
      );
      
      // This might fail if address1 is not the contract owner
      // The actual behavior depends on how the test environment is set up
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should prevent non-owners from updating settings", () => {
      const { result } = simnet.callPublicFn(
        "trip-matching",
        "update-platform-fee",
        [Cl.uint(300)],
        address2 // Non-owner
      );
      
      expect(result).toBeErr(Cl.uint(100)); // err-owner-only
    });

    it("should validate platform fee limits", () => {
      const { result } = simnet.callPublicFn(
        "trip-matching",
        "update-platform-fee",
        [Cl.uint(1500)], // 15% - too high
        address1
      );
      
      expect(result).toBeErr(Cl.uint(103)); // err-invalid-input
    });
  });
});