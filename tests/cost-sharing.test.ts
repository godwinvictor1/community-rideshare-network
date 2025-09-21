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

describe("Cost Sharing Contract", () => {
  beforeEach(() => {
    // Reset the simnet state before each test
  });

  describe("Vehicle Registration", () => {
    it("should allow drivers to register vehicles", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "register-vehicle",
        [
          Cl.stringAscii("Toyota"),
          Cl.stringAscii("Prius"),
          Cl.uint(2020),
          Cl.stringAscii("hybrid"),
          Cl.uint(20), // 20 km/liter
          Cl.uint(5), // 5 STX per km maintenance
          Cl.uint(200), // 200 STX monthly insurance
          Cl.uint(2) // 2 STX per km depreciation
        ],
        address1
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should validate vehicle data", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "register-vehicle",
        [
          Cl.stringAscii("Honda"),
          Cl.stringAscii("Civic"),
          Cl.uint(1900), // Invalid year
          Cl.stringAscii("gasoline"),
          Cl.uint(15),
          Cl.uint(7),
          Cl.uint(150),
          Cl.uint(3)
        ],
        address1
      );
      
      expect(result).toBeErr(Cl.uint(203)); // err-invalid-input
    });

    it("should require positive fuel efficiency", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "register-vehicle",
        [
          Cl.stringAscii("Ford"),
          Cl.stringAscii("Focus"),
          Cl.uint(2018),
          Cl.stringAscii("gasoline"),
          Cl.uint(0), // Invalid fuel efficiency
          Cl.uint(6),
          Cl.uint(180),
          Cl.uint(2)
        ],
        address2
      );
      
      expect(result).toBeErr(Cl.uint(203)); // err-invalid-input
    });

    it("should retrieve vehicle profiles correctly", () => {
      // Register vehicle first
      simnet.callPublicFn(
        "cost-sharing",
        "register-vehicle",
        [
          Cl.stringAscii("Nissan"),
          Cl.stringAscii("Leaf"),
          Cl.uint(2021),
          Cl.stringAscii("electric"),
          Cl.uint(25), // 25 km/kWh equivalent
          Cl.uint(3),
          Cl.uint(250),
          Cl.uint(4)
        ],
        address2
      );

      const { result } = simnet.callReadOnlyFn(
        "cost-sharing",
        "get-vehicle-profile",
        [Cl.principal(address2)],
        address1
      );
      
      expect(result).toBeSome();
    });
  });

  describe("Fuel Price Management", () => {
    it("should allow updating fuel prices", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "update-fuel-prices",
        [
          Cl.uint(150000), // 1.50 STX per liter gasoline
          Cl.uint(140000), // 1.40 STX per liter diesel
          Cl.uint(50000)   // 0.50 STX per kWh electricity
        ],
        address1
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should retrieve fuel prices", () => {
      // Set fuel prices first
      simnet.callPublicFn(
        "cost-sharing",
        "update-fuel-prices",
        [
          Cl.uint(160000),
          Cl.uint(150000),
          Cl.uint(45000)
        ],
        address1
      );

      const { result } = simnet.callReadOnlyFn(
        "cost-sharing",
        "get-fuel-prices",
        [Cl.uint(simnet.blockHeight)],
        address1
      );
      
      expect(result).toBeSome();
    });
  });

  describe("Trip Cost Calculation", () => {
    beforeEach(() => {
      // Register a vehicle for testing
      simnet.callPublicFn(
        "cost-sharing",
        "register-vehicle",
        [
          Cl.stringAscii("Honda"),
          Cl.stringAscii("Accord"),
          Cl.uint(2019),
          Cl.stringAscii("gasoline"),
          Cl.uint(12), // 12 km/liter
          Cl.uint(8),  // 8 STX per km maintenance
          Cl.uint(300), // 300 STX monthly insurance
          Cl.uint(5)   // 5 STX per km depreciation
        ],
        address1
      );

      // Set fuel prices
      simnet.callPublicFn(
        "cost-sharing",
        "update-fuel-prices",
        [
          Cl.uint(120000), // 1.20 STX per liter
          Cl.uint(110000),
          Cl.uint(40000)
        ],
        address1
      );
    });

    it("should calculate trip costs correctly", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "calculate-trip-cost",
        [
          Cl.uint(1), // trip-id
          Cl.uint(50), // 50 km distance
          Cl.principal(address1), // driver
          Cl.uint(2) // 2 passengers
        ],
        address1
      );
      
      expect(result).toBeOk();
    });

    it("should require valid vehicle profile for cost calculation", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "calculate-trip-cost",
        [
          Cl.uint(2),
          Cl.uint(30),
          Cl.principal(address3), // No vehicle registered
          Cl.uint(1)
        ],
        address2
      );
      
      expect(result).toBeErr(Cl.uint(201)); // err-not-found
    });

    it("should provide cost estimates", () => {
      const { result } = simnet.callReadOnlyFn(
        "cost-sharing",
        "estimate-trip-cost",
        [
          Cl.principal(address1), // driver with registered vehicle
          Cl.uint(75), // 75 km distance
          Cl.uint(3)   // 3 passengers
        ],
        address2
      );
      
      expect(result).toBeSome();
    });
  });

  describe("Payment Processing", () => {
    beforeEach(() => {
      // Register vehicle and calculate trip cost
      simnet.callPublicFn(
        "cost-sharing",
        "register-vehicle",
        [
          Cl.stringAscii("BMW"),
          Cl.stringAscii("X3"),
          Cl.uint(2020),
          Cl.stringAscii("gasoline"),
          Cl.uint(10), // 10 km/liter
          Cl.uint(12), // 12 STX per km maintenance
          Cl.uint(500), // 500 STX monthly insurance
          Cl.uint(8)   // 8 STX per km depreciation
        ],
        address1
      );

      simnet.callPublicFn(
        "cost-sharing",
        "calculate-trip-cost",
        [
          Cl.uint(1),
          Cl.uint(100),
          Cl.principal(address1),
          Cl.uint(2)
        ],
        address1
      );
    });

    it("should process payments between participants", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "process-payment",
        [
          Cl.uint(1), // trip-id
          Cl.principal(address1), // recipient (driver)
          Cl.uint(500000) // 5 STX payment
        ],
        address2
      );
      
      expect(result).toBeOk();
    });

    it("should validate payment amounts", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "process-payment",
        [
          Cl.uint(1),
          Cl.principal(address1),
          Cl.uint(0) // Invalid amount
        ],
        address2
      );
      
      expect(result).toBeErr(Cl.uint(203)); // err-invalid-input
    });

    it("should retrieve payment details", () => {
      // Make a payment first
      simnet.callPublicFn(
        "cost-sharing",
        "process-payment",
        [
          Cl.uint(1),
          Cl.principal(address1),
          Cl.uint(750000) // 7.5 STX
        ],
        address2
      );

      const { result } = simnet.callReadOnlyFn(
        "cost-sharing",
        "get-payment",
        [Cl.uint(1)], // payment-id
        address1
      );
      
      expect(result).toBeSome();
    });
  });

  describe("Expense Tracking", () => {
    it("should allow drivers to record expenses", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "record-expense",
        [
          Cl.uint(1), // expense-id
          Cl.some(Cl.uint(1)), // trip-id
          Cl.stringAscii("fuel"),
          Cl.uint(50000), // 0.5 STX expense
          Cl.some(Cl.uint(125000)), // odometer reading
          Cl.none() // no receipt hash
        ],
        address1
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should validate expense amounts", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "record-expense",
        [
          Cl.uint(2),
          Cl.none(),
          Cl.stringAscii("maintenance"),
          Cl.uint(0), // Invalid amount
          Cl.none(),
          Cl.none()
        ],
        address1
      );
      
      expect(result).toBeErr(Cl.uint(203)); // err-invalid-input
    });

    it("should retrieve driver expenses", () => {
      // Record expense first
      simnet.callPublicFn(
        "cost-sharing",
        "record-expense",
        [
          Cl.uint(3),
          Cl.some(Cl.uint(2)),
          Cl.stringAscii("insurance"),
          Cl.uint(30000),
          Cl.some(Cl.uint(130000)),
          Cl.some(Cl.bufferFromUtf8("receipt-hash-123"))
        ],
        address2
      );

      const { result } = simnet.callReadOnlyFn(
        "cost-sharing",
        "get-driver-expense",
        [Cl.principal(address2), Cl.uint(3)],
        address1
      );
      
      expect(result).toBeSome();
    });
  });

  describe("Incentive System", () => {
    it("should distribute incentives to users", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "distribute-incentive",
        [
          Cl.principal(address2), // recipient
          Cl.uint(100000), // 1 STX incentive
          Cl.stringAscii("loyalty-bonus")
        ],
        address1
      );
      
      expect(result).toBeOk();
    });

    it("should validate incentive amounts", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "distribute-incentive",
        [
          Cl.principal(address2),
          Cl.uint(0), // Invalid amount
          Cl.stringAscii("eco-bonus")
        ],
        address1
      );
      
      expect(result).toBeErr(Cl.uint(203)); // err-invalid-input
    });

    it("should retrieve user incentive stats", () => {
      // Distribute incentive first
      simnet.callPublicFn(
        "cost-sharing",
        "distribute-incentive",
        [
          Cl.principal(address3),
          Cl.uint(150000),
          Cl.stringAscii("referral-bonus")
        ],
        address1
      );

      const { result } = simnet.callReadOnlyFn(
        "cost-sharing",
        "get-user-incentives",
        [Cl.principal(address3)],
        address1
      );
      
      expect(result).toBeSome();
    });
  });

  describe("Refund Processing", () => {
    beforeEach(() => {
      // Set up vehicle, trip cost, and make a payment
      simnet.callPublicFn(
        "cost-sharing",
        "register-vehicle",
        [
          Cl.stringAscii("Audi"),
          Cl.stringAscii("A4"),
          Cl.uint(2021),
          Cl.stringAscii("gasoline"),
          Cl.uint(14),
          Cl.uint(10),
          Cl.uint(400),
          Cl.uint(6)
        ],
        address1
      );

      simnet.callPublicFn(
        "cost-sharing",
        "calculate-trip-cost",
        [
          Cl.uint(10),
          Cl.uint(60),
          Cl.principal(address1),
          Cl.uint(1)
        ],
        address1
      );

      // Make a payment to be refunded
      simnet.callPublicFn(
        "cost-sharing",
        "process-payment",
        [
          Cl.uint(10),
          Cl.principal(address1),
          Cl.uint(400000) // 4 STX
        ],
        address2
      );
    });

    it("should process refunds for authorized recipients", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "process-refund",
        [
          Cl.uint(1), // original payment ID
          Cl.uint(400000), // refund amount
          Cl.stringAscii("Trip cancelled by driver")
        ],
        address1 // Driver (recipient of original payment) processing refund
      );
      
      expect(result).toBeOk();
    });

    it("should prevent unauthorized refunds", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "process-refund",
        [
          Cl.uint(1),
          Cl.uint(200000),
          Cl.stringAscii("Unauthorized refund attempt")
        ],
        address3 // Unauthorized user
      );
      
      expect(result).toBeErr(Cl.uint(202)); // err-unauthorized
    });
  });

  describe("Cost Splitting", () => {
    beforeEach(() => {
      // Calculate trip cost for testing
      simnet.callPublicFn(
        "cost-sharing",
        "register-vehicle",
        [
          Cl.stringAscii("Mercedes"),
          Cl.stringAscii("C-Class"),
          Cl.uint(2022),
          Cl.stringAscii("gasoline"),
          Cl.uint(11),
          Cl.uint(15),
          Cl.uint(600),
          Cl.uint(10)
        ],
        address1
      );

      simnet.callPublicFn(
        "cost-sharing",
        "calculate-trip-cost",
        [
          Cl.uint(5),
          Cl.uint(80),
          Cl.principal(address1),
          Cl.uint(3)
        ],
        address1
      );
    });

    it("should split costs among participants", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "split-trip-cost",
        [
          Cl.uint(5), // trip-id
          Cl.list([
            Cl.tuple({
              participant: Cl.principal(address2),
              seats: Cl.uint(1),
              "distance-share": Cl.uint(100)
            }),
            Cl.tuple({
              participant: Cl.principal(address3),
              seats: Cl.uint(2),
              "distance-share": Cl.uint(80)
            })
          ])
        ],
        address1
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should retrieve participant cost information", () => {
      // First split the costs
      simnet.callPublicFn(
        "cost-sharing",
        "split-trip-cost",
        [
          Cl.uint(5),
          Cl.list([
            Cl.tuple({
              participant: Cl.principal(address2),
              seats: Cl.uint(1),
              "distance-share": Cl.uint(90)
            })
          ])
        ],
        address1
      );

      const { result } = simnet.callReadOnlyFn(
        "cost-sharing",
        "get-participant-cost",
        [Cl.uint(5), Cl.principal(address2)],
        address1
      );
      
      expect(result).toBeSome();
    });
  });

  describe("Platform Statistics", () => {
    it("should retrieve platform statistics", () => {
      const { result } = simnet.callReadOnlyFn(
        "cost-sharing",
        "get-platform-stats",
        [],
        address1
      );
      
      expect(result).toBeTuple();
    });
  });

  describe("Admin Functions", () => {
    it("should allow contract owner to update platform fee rate", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "update-platform-fee-rate",
        [Cl.uint(300)], // 3%
        address1
      );
      
      // This might fail if address1 is not the contract owner
      expect(result).toBeOk(Cl.bool(true));
    });

    it("should prevent non-owners from updating rates", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "update-platform-fee-rate",
        [Cl.uint(250)],
        address2 // Non-owner
      );
      
      expect(result).toBeErr(Cl.uint(200)); // err-owner-only
    });

    it("should validate fee rate limits", () => {
      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "update-platform-fee-rate",
        [Cl.uint(1500)], // 15% - too high
        address1
      );
      
      expect(result).toBeErr(Cl.uint(203)); // err-invalid-input
    });

    it("should allow updating base rates", () => {
      const updateBase = simnet.callPublicFn(
        "cost-sharing",
        "update-base-rate",
        [Cl.uint(20)], // 0.20 STX per km
        address1
      );
      expect(updateBase.result).toBeOk(Cl.bool(true));

      const updateMaintenance = simnet.callPublicFn(
        "cost-sharing",
        "update-maintenance-rate",
        [Cl.uint(8)], // 0.08 STX per km
        address1
      );
      expect(updateMaintenance.result).toBeOk(Cl.bool(true));

      const updateInsurance = simnet.callPublicFn(
        "cost-sharing",
        "update-insurance-rate",
        [Cl.uint(75)], // 0.75 STX per trip
        address1
      );
      expect(updateInsurance.result).toBeOk(Cl.bool(true));
    });

    it("should allow verifying driver expenses", () => {
      // Record an expense first
      simnet.callPublicFn(
        "cost-sharing",
        "record-expense",
        [
          Cl.uint(100),
          Cl.some(Cl.uint(1)),
          Cl.stringAscii("fuel"),
          Cl.uint(75000),
          Cl.some(Cl.uint(150000)),
          Cl.some(Cl.bufferFromUtf8("receipt-abc123"))
        ],
        address2
      );

      const { result } = simnet.callPublicFn(
        "cost-sharing",
        "verify-expense",
        [Cl.principal(address2), Cl.uint(100)],
        address1 // Contract owner
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });
  });
});