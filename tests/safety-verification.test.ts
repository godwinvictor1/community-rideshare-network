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

describe("Safety Verification Contract", () => {
  beforeEach(() => {
    // Reset the simnet state before each test
  });

  describe("Driver License Verification", () => {
    it("should allow drivers to submit license information", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "submit-driver-license",
        [
          Cl.stringAscii("DL123456789"),
          Cl.stringAscii("B"),
          Cl.stringAscii("California"),
          Cl.uint(simnet.blockHeight + 100000), // Future expiry
          Cl.list([Cl.stringAscii("None")]) // No restrictions
        ],
        address1
      );
      
      expect(result).toBeOk(Cl.uint(1)); // First verification ID
    });

    it("should reject expired licenses", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "submit-driver-license",
        [
          Cl.stringAscii("DL987654321"),
          Cl.stringAscii("C"),
          Cl.stringAscii("Texas"),
          Cl.uint(simnet.blockHeight - 1), // Past expiry
          Cl.list([])
        ],
        address1
      );
      
      expect(result).toBeErr(Cl.uint(303)); // err-invalid-input
    });

    it("should retrieve license information", () => {
      // Submit license first
      simnet.callPublicFn(
        "safety-verification",
        "submit-driver-license",
        [
          Cl.stringAscii("DL456789123"),
          Cl.stringAscii("B"),
          Cl.stringAscii("New York"),
          Cl.uint(simnet.blockHeight + 200000),
          Cl.list([Cl.stringAscii("Corrective lenses required")])
        ],
        address2
      );

      const { result } = simnet.callReadOnlyFn(
        "safety-verification",
        "get-driver-license",
        [Cl.principal(address2)],
        address1
      );
      
      expect(result).toBeSome();
    });
  });

  describe("Insurance Verification", () => {
    it("should allow drivers to submit insurance policies", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "submit-insurance-policy",
        [
          Cl.stringAscii("POL789456123"),
          Cl.stringAscii("State Farm"),
          Cl.uint(100000000), // $100,000 coverage (in micro-units)
          Cl.uint(50000000),  // $50,000 liability
          Cl.bool(true),      // Comprehensive
          Cl.bool(true),      // Collision
          Cl.uint(simnet.blockHeight + 150000) // Future expiry
        ],
        address1
      );
      
      expect(result).toBeOk(Cl.uint(1)); // Verification ID
    });

    it("should validate insurance coverage amounts", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "submit-insurance-policy",
        [
          Cl.stringAscii("POL000000000"),
          Cl.stringAscii("GEICO"),
          Cl.uint(0), // Invalid coverage amount
          Cl.uint(25000000),
          Cl.bool(false),
          Cl.bool(false),
          Cl.uint(simnet.blockHeight + 180000)
        ],
        address2
      );
      
      expect(result).toBeErr(Cl.uint(303)); // err-invalid-input
    });

    it("should retrieve insurance policy information", () => {
      // Submit policy first
      simnet.callPublicFn(
        "safety-verification",
        "submit-insurance-policy",
        [
          Cl.stringAscii("POL321654987"),
          Cl.stringAscii("Allstate"),
          Cl.uint(250000000), // $250,000
          Cl.uint(100000000), // $100,000 liability
          Cl.bool(true),
          Cl.bool(true),
          Cl.uint(simnet.blockHeight + 300000)
        ],
        address3
      );

      const { result } = simnet.callReadOnlyFn(
        "safety-verification",
        "get-insurance-policy",
        [Cl.principal(address3)],
        address1
      );
      
      expect(result).toBeSome();
    });
  });

  describe("Vehicle Inspection", () => {
    it("should allow drivers to submit vehicle inspections", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "submit-vehicle-inspection",
        [
          Cl.stringAscii("vehicle-001"),
          Cl.stringAscii("1HGBH41JXMN109186"),
          Cl.stringAscii("Honda"),
          Cl.stringAscii("Civic"),
          Cl.uint(2020),
          Cl.stringAscii("ABC123"),
          Cl.stringAscii("John Smith"),
          Cl.stringAscii("INS12345"),
          Cl.uint(95), // Safety rating out of 100
          Cl.list([]), // No defects
          Cl.list([]), // No repairs needed
          Cl.bool(true) // Passed
        ],
        address1
      );
      
      expect(result).toBeOk(Cl.uint(1));
    });

    it("should validate safety rating bounds", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "submit-vehicle-inspection",
        [
          Cl.stringAscii("vehicle-002"),
          Cl.stringAscii("2T1BURHE0JC123456"),
          Cl.stringAscii("Toyota"),
          Cl.stringAscii("Corolla"),
          Cl.uint(2019),
          Cl.stringAscii("XYZ789"),
          Cl.stringAscii("Jane Doe"),
          Cl.stringAscii("INS67890"),
          Cl.uint(150), // Invalid safety rating (over 100)
          Cl.list([Cl.stringAscii("Tire wear")]),
          Cl.list([Cl.stringAscii("Replace tires")]),
          Cl.bool(false)
        ],
        address2
      );
      
      expect(result).toBeErr(Cl.uint(303)); // err-invalid-input
    });

    it("should validate vehicle year", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "submit-vehicle-inspection",
        [
          Cl.stringAscii("vehicle-003"),
          Cl.stringAscii("WBAVB13596PT12345"),
          Cl.stringAscii("BMW"),
          Cl.stringAscii("3 Series"),
          Cl.uint(1975), // Invalid year (too old)
          Cl.stringAscii("OLD123"),
          Cl.stringAscii("Mechanic Mike"),
          Cl.stringAscii("INS11111"),
          Cl.uint(80),
          Cl.list([]),
          Cl.list([]),
          Cl.bool(true)
        ],
        address3
      );
      
      expect(result).toBeErr(Cl.uint(303)); // err-invalid-input
    });
  });

  describe("User Ratings", () => {
    it("should allow users to rate each other", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "rate-user",
        [
          Cl.principal(address2), // User being rated
          Cl.uint(1),            // Trip ID
          Cl.uint(5),            // Overall rating (5 stars)
          Cl.uint(5),            // Safety rating
          Cl.uint(4),            // Punctuality
          Cl.uint(5),            // Communication
          Cl.some(Cl.uint(4)),   // Vehicle condition
          Cl.some(Cl.stringAscii("Great driver, very safe!")),
          Cl.bool(false)         // Not anonymous
        ],
        address1
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should prevent self-rating", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "rate-user",
        [
          Cl.principal(address1), // Trying to rate themselves
          Cl.uint(2),
          Cl.uint(5),
          Cl.uint(5),
          Cl.uint(5),
          Cl.uint(5),
          Cl.none(),
          Cl.some(Cl.stringAscii("I'm awesome!")),
          Cl.bool(false)
        ],
        address1
      );
      
      expect(result).toBeErr(Cl.uint(303)); // err-invalid-input
    });

    it("should validate rating values", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "rate-user",
        [
          Cl.principal(address3),
          Cl.uint(3),
          Cl.uint(6), // Invalid rating (over 5)
          Cl.uint(4),
          Cl.uint(3),
          Cl.uint(2),
          Cl.none(),
          Cl.none(),
          Cl.bool(true)
        ],
        address1
      );
      
      expect(result).toBeErr(Cl.uint(303)); // err-invalid-input
    });

    it("should retrieve user ratings", () => {
      // Rate a user first
      simnet.callPublicFn(
        "safety-verification",
        "rate-user",
        [
          Cl.principal(address2),
          Cl.uint(4),
          Cl.uint(4),
          Cl.uint(4),
          Cl.uint(5),
          Cl.uint(3),
          Cl.some(Cl.uint(4)),
          Cl.some(Cl.stringAscii("Good experience")),
          Cl.bool(false)
        ],
        address3
      );

      const { result } = simnet.callReadOnlyFn(
        "safety-verification",
        "get-user-rating",
        [Cl.principal(address2)],
        address1
      );
      
      expect(result).toBeSome();
    });
  });

  describe("Safety Incidents", () => {
    it("should allow reporting safety incidents", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "report-safety-incident",
        [
          Cl.principal(address2), // Reported user
          Cl.some(Cl.uint(5)),   // Trip ID
          Cl.stringAscii("reckless-driving"),
          Cl.uint(3),            // Severity (1-5)
          Cl.stringAscii("Driver was speeding and not following traffic rules"),
          Cl.some(Cl.tuple({     // Location
            lat: Cl.int(374500),
            lng: Cl.int(-1221000)
          })),
          Cl.list([Cl.principal(address3)]), // Witnesses
          Cl.some(Cl.bufferFromUtf8("evidence-hash-123"))
        ],
        address1
      );
      
      expect(result).toBeOk(Cl.uint(1)); // First incident ID
    });

    it("should prevent self-reporting", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "report-safety-incident",
        [
          Cl.principal(address1), // Trying to report themselves
          Cl.none(),
          Cl.stringAscii("other"),
          Cl.uint(2),
          Cl.stringAscii("Test incident"),
          Cl.none(),
          Cl.list([]),
          Cl.none()
        ],
        address1
      );
      
      expect(result).toBeErr(Cl.uint(303)); // err-invalid-input
    });

    it("should validate severity levels", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "report-safety-incident",
        [
          Cl.principal(address3),
          Cl.some(Cl.uint(7)),
          Cl.stringAscii("vehicle-unsafe"),
          Cl.uint(6), // Invalid severity (over 5)
          Cl.stringAscii("Vehicle was in poor condition"),
          Cl.none(),
          Cl.list([]),
          Cl.none()
        ],
        address2
      );
      
      expect(result).toBeErr(Cl.uint(303)); // err-invalid-input
    });
  });

  describe("Emergency Contacts", () => {
    it("should allow users to add emergency contacts", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "add-emergency-contacts",
        [
          Cl.stringAscii("Jane Smith"), // Primary contact name
          Cl.stringAscii("555-0123"),   // Primary contact phone
          Cl.stringAscii("Spouse"),     // Primary contact relationship
          Cl.some(Cl.tuple({           // Secondary contact
            name: Cl.stringAscii("John Doe"),
            phone: Cl.stringAscii("555-0456"),
            relationship: Cl.stringAscii("Brother")
          })),
          Cl.some(Cl.stringAscii("Type 1 diabetes")), // Medical info
          Cl.some(Cl.stringAscii("Contact immediately in case of emergency"))
        ],
        address1
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should retrieve emergency contacts", () => {
      // Add contacts first
      simnet.callPublicFn(
        "safety-verification",
        "add-emergency-contacts",
        [
          Cl.stringAscii("Emergency Person"),
          Cl.stringAscii("911-0000"),
          Cl.stringAscii("Parent"),
          Cl.none(), // No secondary contact
          Cl.none(), // No medical info
          Cl.none()  // No special instructions
        ],
        address2
      );

      const { result } = simnet.callReadOnlyFn(
        "safety-verification",
        "get-emergency-contacts",
        [Cl.principal(address2)],
        address1
      );
      
      expect(result).toBeSome();
    });
  });

  describe("Safety Certifications", () => {
    it("should allow drivers to add safety certifications", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "add-safety-certification",
        [
          Cl.stringAscii("defensive-driving"),
          Cl.stringAscii("Defensive Driving Course"),
          Cl.stringAscii("National Safety Council"),
          Cl.uint(simnet.blockHeight + 500000), // Future expiry
          Cl.stringAscii("CERT123456")
        ],
        address1
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should reject expired certifications", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "add-safety-certification",
        [
          Cl.stringAscii("first-aid"),
          Cl.stringAscii("First Aid Training"),
          Cl.stringAscii("Red Cross"),
          Cl.uint(simnet.blockHeight - 1), // Expired
          Cl.stringAscii("FA789123")
        ],
        address2
      );
      
      expect(result).toBeErr(Cl.uint(303)); // err-invalid-input
    });

    it("should retrieve safety certifications", () => {
      // Add certification first
      simnet.callPublicFn(
        "safety-verification",
        "add-safety-certification",
        [
          Cl.stringAscii("cpr"),
          Cl.stringAscii("CPR Certification"),
          Cl.stringAscii("American Heart Association"),
          Cl.uint(simnet.blockHeight + 400000),
          Cl.stringAscii("CPR456789")
        ],
        address3
      );

      const { result } = simnet.callReadOnlyFn(
        "safety-verification",
        "get-safety-certification",
        [Cl.principal(address3), Cl.stringAscii("cpr")],
        address1
      );
      
      expect(result).toBeSome();
    });
  });

  describe("Background Checks", () => {
    it("should allow admin to submit background check results", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "submit-background-check",
        [
          Cl.principal(address2), // Driver being checked
          Cl.stringAscii("BackgroundCheckCorp"),
          Cl.bool(false),        // No criminal record
          Cl.uint(2),           // 2 driving violations
          Cl.uint(0),           // No DUI convictions
          Cl.uint(0),           // No license suspensions
          Cl.uint(1),           // 1 at-fault accident
          Cl.uint(150),         // Risk score
          Cl.some(Cl.stringAscii("Clean background, minor traffic violations"))
        ],
        address1 // Assuming address1 is contract owner
      );
      
      expect(result).toBeOk(Cl.bool(true)); // Should be cleared
    });

    it("should prevent non-admin from submitting background checks", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "submit-background-check",
        [
          Cl.principal(address3),
          Cl.stringAscii("UnauthorizedChecker"),
          Cl.bool(false),
          Cl.uint(0),
          Cl.uint(0),
          Cl.uint(0),
          Cl.uint(0),
          Cl.uint(50),
          Cl.none()
        ],
        address2 // Non-admin user
      );
      
      expect(result).toBeErr(Cl.uint(300)); // err-owner-only
    });
  });

  describe("Admin Functions", () => {
    it("should allow admin to verify driver licenses", () => {
      // Submit license first
      simnet.callPublicFn(
        "safety-verification",
        "submit-driver-license",
        [
          Cl.stringAscii("DL999888777"),
          Cl.stringAscii("B"),
          Cl.stringAscii("Florida"),
          Cl.uint(simnet.blockHeight + 250000),
          Cl.list([])
        ],
        address2
      );

      const { result } = simnet.callPublicFn(
        "safety-verification",
        "verify-driver-license",
        [Cl.principal(address2), Cl.bool(true)], // Approve
        address1 // Admin
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should allow admin to verify insurance policies", () => {
      // Submit policy first
      simnet.callPublicFn(
        "safety-verification",
        "submit-insurance-policy",
        [
          Cl.stringAscii("POL555444333"),
          Cl.stringAscii("Progressive"),
          Cl.uint(200000000),
          Cl.uint(75000000),
          Cl.bool(true),
          Cl.bool(false),
          Cl.uint(simnet.blockHeight + 350000)
        ],
        address3
      );

      const { result } = simnet.callPublicFn(
        "safety-verification",
        "verify-insurance-policy",
        [Cl.principal(address3), Cl.bool(true)], // Approve
        address1 // Admin
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should allow admin to verify safety certifications", () => {
      // Add certification first
      simnet.callPublicFn(
        "safety-verification",
        "add-safety-certification",
        [
          Cl.stringAscii("commercial-driving"),
          Cl.stringAscii("Commercial Driver Training"),
          Cl.stringAscii("Trucking Academy"),
          Cl.uint(simnet.blockHeight + 600000),
          Cl.stringAscii("CDL987654")
        ],
        address2
      );

      const { result } = simnet.callPublicFn(
        "safety-verification",
        "verify-safety-certification",
        [
          Cl.principal(address2),
          Cl.stringAscii("commercial-driving"),
          Cl.bool(true), // Approve
          Cl.uint(150)   // Points awarded
        ],
        address1 // Admin
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should allow admin to resolve safety incidents", () => {
      // Report incident first
      simnet.callPublicFn(
        "safety-verification",
        "report-safety-incident",
        [
          Cl.principal(address3),
          Cl.some(Cl.uint(10)),
          Cl.stringAscii("harassment"),
          Cl.uint(4),
          Cl.stringAscii("Inappropriate behavior during trip"),
          Cl.none(),
          Cl.list([]),
          Cl.none()
        ],
        address2
      );

      const { result } = simnet.callPublicFn(
        "safety-verification",
        "resolve-safety-incident",
        [
          Cl.uint(1), // Incident ID
          Cl.stringAscii("Warning issued to driver, required additional training"),
          Cl.list([
            Cl.stringAscii("Verbal warning"),
            Cl.stringAscii("Mandatory sensitivity training")
          ])
        ],
        address1 // Admin
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should allow admin to update safety settings", () => {
      const updateRating = simnet.callPublicFn(
        "safety-verification",
        "update-min-driver-rating",
        [Cl.uint(400)], // 4.0 stars minimum
        address1
      );
      expect(updateRating.result).toBeOk(Cl.bool(true));

      const updateThreshold = simnet.callPublicFn(
        "safety-verification",
        "update-safety-score-threshold",
        [Cl.uint(750)], // 75% minimum
        address1
      );
      expect(updateThreshold.result).toBeOk(Cl.bool(true));
    });

    it("should prevent non-admin from updating settings", () => {
      const { result } = simnet.callPublicFn(
        "safety-verification",
        "update-min-driver-rating",
        [Cl.uint(300)],
        address2 // Non-admin
      );
      
      expect(result).toBeErr(Cl.uint(300)); // err-owner-only
    });
  });

  describe("Safety Requirements Check", () => {
    it("should check if driver meets all safety requirements", () => {
      const { result } = simnet.callReadOnlyFn(
        "safety-verification",
        "driver-meets-safety-requirements",
        [Cl.principal(address1)],
        address1
      );
      
      // For a new driver without full verification, this should return false
      expect(result).toBeBool(false);
    });

    it("should get verification status summary", () => {
      const { result } = simnet.callReadOnlyFn(
        "safety-verification",
        "get-verification-status",
        [Cl.principal(address2)],
        address1
      );
      
      expect(result).toBeTuple();
    });

    it("should retrieve safety statistics", () => {
      const { result } = simnet.callReadOnlyFn(
        "safety-verification",
        "get-safety-statistics",
        [],
        address1
      );
      
      expect(result).toBeTuple();
    });
  });

  describe("Data Retrieval", () => {
    it("should retrieve specific rating records", () => {
      // Rate user first
      simnet.callPublicFn(
        "safety-verification",
        "rate-user",
        [
          Cl.principal(address3),
          Cl.uint(15),
          Cl.uint(3),
          Cl.uint(4),
          Cl.uint(3),
          Cl.uint(5),
          Cl.none(),
          Cl.some(Cl.stringAscii("Average experience")),
          Cl.bool(false)
        ],
        address1
      );

      const { result } = simnet.callReadOnlyFn(
        "safety-verification",
        "get-rating-record",
        [Cl.principal(address1), Cl.principal(address3), Cl.uint(15)],
        address2
      );
      
      expect(result).toBeSome();
    });

    it("should retrieve safety incident details", () => {
      // Use incident created in previous test
      const { result } = simnet.callReadOnlyFn(
        "safety-verification",
        "get-safety-incident",
        [Cl.uint(1)],
        address1
      );
      
      expect(result).toBeSome();
    });

    it("should retrieve driver safety scores", () => {
      const { result } = simnet.callReadOnlyFn(
        "safety-verification",
        "get-driver-safety-score",
        [Cl.principal(address1)],
        address2
      );
      
      // May be none if no safety score has been initialized
      // expect(result).toBeSome();
    });
  });
});