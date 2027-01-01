import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { auditBookingControls, loadBookings, scoreBooking } from "../src/reservation-eval";

const root = fileURLToPath(new URL("../corpus", import.meta.url));
const cases = loadBookings(root);
describe("reservation controls", () => {
  it("checks the actual provider prompt and each incorrect field in isolation", () => {
    expect(cases.length).toBeGreaterThanOrEqual(9);
    expect(auditBookingControls(cases)).toContain("**Total**");
  });
  it("penalizes unsupported guesses even when the check later removes them", () => {
    for (const { expected } of cases) {
      expect(
        scoreBooking({ ...expected.reference, ...expected.reject }, expected).score,
      ).toBeLessThan(1);
    }
  });
  it("gives no partial credit for null fields shared with an incomplete answer", () => {
    const sparse = cases.find((c) => c.id === "no-supported-fields");
    if (!sparse) throw new Error("Missing negative case");
    for (const row of cases) {
      expect(scoreBooking(sparse.expected.reference, row.expected).score).toBe(
        row === sparse ? 1 : 0,
      );
    }
  });
});
