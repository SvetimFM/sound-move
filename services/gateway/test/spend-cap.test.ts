import {
  ADAPTION_MODELS,
  adaptionCostMicroUsd,
  classifyDocument,
  defaultRouterConfig,
  extractQuote,
  extractRentalReservation,
  joinPages,
  moverCheck,
} from "@homer/ai";
import type { DocumentText } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { DailySpendTracker, worstCaseCostMicroUsd } from "../src/spend-cap";

describe("worst-case reservations", () => {
  // The largest document the contract allows, written as nothing but short payment lines, so that
  // no privacy filter shortens it. Two characters a token is denser than either language is.
  const line = "Pay the $500.00 deposit by card before pickup.\n";
  const document: DocumentText = {
    text: joinPages([line.repeat(Math.floor(199_000 / line.length))]),
    pageCount: 1,
  };

  it.each([classifyDocument, extractQuote, extractRentalReservation, moverCheck])(
    "covers every call $name could make to its routed models",
    (task) => {
      const request = task.buildRequest(document);
      const characters = JSON.stringify(request).length;
      const routes = defaultRouterConfig[task.name] ?? [];
      const worst = routes.reduce(
        (sum, { model }) =>
          sum +
          2 * adaptionCostMicroUsd(model, characters / 2, request.maxOutputTokens ?? Number.NaN),
        0,
      );
      expect(routes.every(({ model }) => ADAPTION_MODELS[model] !== undefined)).toBe(true);
      expect(worst).toBeGreaterThan(0);
      expect(worstCaseCostMicroUsd(task.name)).toBeGreaterThanOrEqual(worst);
      // Registered on purpose, not covered by luck: the unlisted-task figure is for mistakes.
      if (task.name === "mover_check") expect(characters).toBeGreaterThan(190_000);
    },
  );
});

const ONE_DAY_MS = 24 * 60 * 60 * 1000;

/** security review M2 remainder: GATEWAY_DAILY_SPEND_CAP_USD is a per-instance counter of
 * recorded attempt cost, partials included, reset at UTC midnight. An injectable clock makes the
 * UTC-midnight rollover deterministic - no real timers, no flakiness. */
describe("DailySpendTracker", () => {
  it("admits only complete reservations and returns unused funds on settlement", () => {
    const tracker = new DailySpendTracker({ capUsd: 1 });
    expect(tracker.tryReserve(1_000_001)).toBeNull();
    expect(tracker.tryReserve(-1)).toBeNull();
    expect(tracker.tryReserve(Number.NaN)).toBeNull();
    expect(tracker.spentUsd).toBe(0);
    const key = tracker.tryReserve(800_000);
    if (key == null) throw new Error("Expected a reservation");
    expect(tracker.tryReserve(200_001)).toBeNull();
    expect(tracker.tryReserve(200_000)).toBe(key);
    expect(tracker.isExhausted()).toBe(true);
    tracker.settle(800_000, 10_000, key);
    expect(tracker.tryReserve(790_000)).toBe(key);
    expect(tracker.spentUsd).toBe(1);
  });

  it("is not exhausted with no recorded spend", () => {
    const tracker = new DailySpendTracker({ capUsd: 25 });
    expect(tracker.isExhausted()).toBe(false);
    expect(tracker.spentUsd).toBe(0);
  });

  it("becomes exhausted once recorded spend reaches the cap", () => {
    const tracker = new DailySpendTracker({ capUsd: 1 });
    tracker.record(999_999); // $0.999999 - just under the $1 cap
    expect(tracker.isExhausted()).toBe(false);
    tracker.record(1); // crosses to exactly $1.000000
    expect(tracker.isExhausted()).toBe(true);
    expect(tracker.spentUsd).toBe(1);
  });

  it("stays exhausted as further cost is recorded past the cap", () => {
    const tracker = new DailySpendTracker({ capUsd: 1 });
    tracker.record(2_000_000); // $2 - already over a $1 cap
    expect(tracker.isExhausted()).toBe(true);
  });

  it("counts a partial attempt's cost toward the cap, the same as a full attempt's (security review N5 interaction)", () => {
    const tracker = new DailySpendTracker({ capUsd: 1 });
    // Several small partial-attempt costs (e.g. repair calls that each hit a retryable error
    // after a billed first call) accumulate the same way a single full attempt's cost would.
    tracker.record(400_000);
    tracker.record(400_000);
    expect(tracker.isExhausted()).toBe(false);
    tracker.record(400_000);
    expect(tracker.isExhausted()).toBe(true);
  });

  it("resets at the next UTC midnight", () => {
    let now = Date.UTC(2026, 9, 9, 23, 0, 0); // 2026-10-09T23:00:00Z
    const tracker = new DailySpendTracker({ capUsd: 1, now: () => now });

    tracker.record(2_000_000); // well over the cap
    expect(tracker.isExhausted()).toBe(true);

    now = Date.UTC(2026, 9, 9, 23, 59, 59); // still 2026-10-09, one second before midnight
    expect(tracker.isExhausted()).toBe(true);

    now = Date.UTC(2026, 9, 10, 0, 0, 0); // 2026-10-10T00:00:00Z - midnight has passed
    expect(tracker.isExhausted()).toBe(false);
    expect(tracker.spentUsd).toBe(0);
  });

  it("keeps accumulating correctly across multiple days", () => {
    let now = Date.UTC(2026, 9, 9, 12, 0, 0);
    const tracker = new DailySpendTracker({ capUsd: 10, now: () => now });

    tracker.record(5_000_000); // $5 on day 1
    expect(tracker.spentUsd).toBe(5);

    now += ONE_DAY_MS; // day 2
    tracker.record(3_000_000); // should start fresh, not add to day 1's total
    expect(tracker.spentUsd).toBe(3);
    expect(tracker.isExhausted()).toBe(false);
  });

  it("defaults the cap to the configured capUsd, not a hardcoded value", () => {
    const generous = new DailySpendTracker({ capUsd: 1000 });
    generous.record(25_000_000); // $25 - would exhaust the default 25 cap, not this one
    expect(generous.isExhausted()).toBe(false);
  });

  it("record() returns a day key, the same value across calls on the same day", () => {
    const now = Date.UTC(2026, 9, 9, 12, 0, 0);
    const tracker = new DailySpendTracker({ capUsd: 25, now: () => now });
    const firstKey = tracker.record(1_000_000);
    const secondKey = tracker.record(1_000_000);
    expect(firstKey).toBe(secondKey);
  });

  describe("settle (security review L2 / fix round 2 item 2 & 6)", () => {
    it("nets a reservation back out against the real cost, same day", () => {
      const tracker = new DailySpendTracker({ capUsd: 25 });
      const dayKey = tracker.record(2_000_000); // reserve $2
      expect(tracker.spentUsd).toBe(2);
      tracker.settle(2_000_000, 100_000, dayKey); // really cost $0.10
      expect(tracker.spentUsd).toBe(0.1);
    });

    it("settling for more than the reservation (an underestimated worst case) still lands correctly", () => {
      const tracker = new DailySpendTracker({ capUsd: 25 });
      const dayKey = tracker.record(1_000_000);
      tracker.settle(1_000_000, 1_500_000, dayKey);
      expect(tracker.spentUsd).toBe(1.5);
    });

    // Security review fix round 2, item 6 ("midnight"): a reservation made just before a UTC
    // rollover must net out only against the day it was reserved in - midnight.mts found that
    // settling it after the rollover instead corrupted the *new* day's total, because the old
    // `settle` rolled the day over as a side effect of its own `record` call and then applied
    // the correction to the now-reset (and wrong) total.
    describe("midnight", () => {
      it("a reservation settled after the UTC rollover does not corrupt the new day's total", () => {
        let now = Date.UTC(2026, 9, 9, 23, 59, 50);
        const tracker = new DailySpendTracker({ capUsd: 25, now: () => now });

        const dayKey = tracker.record(2_000_000); // reserve $2 just before midnight, on day 1
        expect(tracker.spentUsd).toBe(2);

        now += 20_000; // now day 2 (past midnight)
        tracker.settle(2_000_000, 100_000, dayKey); // really cost $0.10, but on day 1's key

        // The correction is a no-op: day 1 already closed out (irrelevant now), and day 2's
        // fresh total must still read exactly 0 - not a large negative number from day 1's
        // $1.90 "unrefunded" difference landing on day 2 instead.
        expect(tracker.spentUsd).toBe(0);
        expect(tracker.isExhausted()).toBe(false);
      });

      it("reproduces midnight.mts: 3 inventory + 5 extract_quote reservations settled just after midnight leave day 2 at exactly its own real spend", () => {
        let now = Date.UTC(2026, 9, 9, 23, 59, 50);
        const tracker = new DailySpendTracker({ capUsd: 25, now: () => now });
        const INVENTORY_RESERVED = 2_000_000;
        const QUOTE_RESERVED = 1_000_000;

        const inventoryKeys = Array.from({ length: 3 }, () => tracker.record(INVENTORY_RESERVED));
        const quoteKeys = Array.from({ length: 5 }, () => tracker.record(QUOTE_RESERVED));
        expect(tracker.spentUsd).toBe(3 * 2 + 5 * 1); // $11 reserved on day 1

        now += 20_000; // past midnight - day 2
        for (const dayKey of inventoryKeys) tracker.settle(INVENTORY_RESERVED, 100_000, dayKey);
        for (const dayKey of quoteKeys) tracker.settle(QUOTE_RESERVED, 100_000, dayKey);

        // None of those 8 settles should move day 2's total at all - they all belong to day 1.
        expect(tracker.spentUsd).toBe(0);
      });

      it("a reservation recorded and settled entirely within the same day still works normally after a tracker has already rolled over once", () => {
        let now = Date.UTC(2026, 9, 9, 23, 59, 50);
        const tracker = new DailySpendTracker({ capUsd: 25, now: () => now });
        const staleDayKey = tracker.record(2_000_000);

        now += 20_000; // day 2 begins
        tracker.settle(2_000_000, 0, staleDayKey); // stale key - correctly a no-op

        const freshDayKey = tracker.record(1_000_000); // a fresh reservation, actually on day 2
        expect(tracker.spentUsd).toBe(1); // only the fresh reservation counts
        tracker.settle(1_000_000, 500_000, freshDayKey);
        expect(tracker.spentUsd).toBe(0.5);
      });
    });
  });
});
