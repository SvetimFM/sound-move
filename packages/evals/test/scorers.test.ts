import type { ClassifyDocumentOutput, QuoteExtraction } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import {
  classifyDocumentScorer,
  extractQuoteFieldScorer,
  TOTAL_CENTS_SCORING_TOLERANCE,
} from "../src/scorers";

describe("classifyDocumentScorer", () => {
  it("scores 1 on an exact kind match", () => {
    const output: ClassifyDocumentOutput = { kind: "quote", confidence: 0.9 };
    expect(classifyDocumentScorer(output, { kind: "quote" })).toEqual({ score: 1 });
  });

  it("scores 0 with a note on a mismatch", () => {
    const output: ClassifyDocumentOutput = { kind: "invoice", confidence: 0.9 };
    const result = classifyDocumentScorer(output, { kind: "quote" });
    expect(result.score).toBe(0);
    expect(result.notes).toMatch(/quote.*invoice/);
  });
});

const BASE_EXTRACTION: QuoteExtraction = {
  vendor: { name: null, usdot: null, mcNumber: null, role: { value: "carrier", span: null } },
  quoteType: { value: "binding", span: null },
  total: { value: { amountCents: 100000, currency: "USD" }, span: null },
  lineItems: [],
  includedServices: [],
  excludedServices: [],
  inventory: [],
  basis: { value: "weight", span: null },
  estimatedWeightLb: null,
  estimatedVolumeCuFt: null,
  valuation: { value: "released_value", span: null },
  pickupWindow: {
    value: { earliestOn: "2026-11-03", latestOn: "2026-11-05", flexibility: "flexible" },
    span: null,
  },
  deliveryWindow: {
    value: { earliestOn: "2026-11-08", latestOn: "2026-11-10", flexibility: "flexible" },
    span: null,
  },
  deposit: null,
  cancellationTerms: null,
};

const MATCHING_EXPECTED = {
  vendorRole: "carrier",
  quoteType: "binding",
  valuation: "released_value",
  totalCents: 100000,
  pickupEarliestOn: "2026-11-03",
  deliveryEarliestOn: "2026-11-08",
  pickupLatestOn: "2026-11-05",
  deliveryLatestOn: "2026-11-10",
} as const;

describe("extractQuoteFieldScorer", () => {
  it("scores 1 when every field matches exactly", () => {
    expect(extractQuoteFieldScorer(BASE_EXTRACTION, MATCHING_EXPECTED)).toEqual({ score: 1 });
  });

  it("requires an exact USD denomination and integer cents even inside the legacy tolerance", () => {
    for (const value of [
      { amountCents: 100000, currency: "CAD" },
      { amountCents: 100000.5, currency: "USD" },
    ]) {
      const score = extractQuoteFieldScorer(
        { ...BASE_EXTRACTION, total: { value, span: null } },
        MATCHING_EXPECTED,
      );
      expect(score.score).toBeCloseTo(5 / 6);
    }
  });
  it("accepts a total within the scoring tolerance", () => {
    const expected = { ...MATCHING_EXPECTED, totalCents: 100000 + TOTAL_CENTS_SCORING_TOLERANCE };
    expect(extractQuoteFieldScorer(BASE_EXTRACTION, expected).score).toBe(1);
  });

  it("rejects a total outside the scoring tolerance", () => {
    const expected = {
      ...MATCHING_EXPECTED,
      totalCents: 100000 + TOTAL_CENTS_SCORING_TOLERANCE + 1,
    };
    const result = extractQuoteFieldScorer(BASE_EXTRACTION, expected);
    expect(result.score).toBeCloseTo(5 / 6);
    expect(result.notes).toMatch(/totalCents/);
  });

  it("treats a null expected total as correct only when the output also has no total", () => {
    const noTotalOutput: QuoteExtraction = { ...BASE_EXTRACTION, total: null };
    const expected = { ...MATCHING_EXPECTED, totalCents: null };
    expect(extractQuoteFieldScorer(noTotalOutput, expected).score).toBe(1);
    expect(extractQuoteFieldScorer(BASE_EXTRACTION, expected).score).toBeCloseTo(5 / 6);
  });

  it("scores a date mismatch and a categorical mismatch independently, each costing one of six", () => {
    const expected = {
      ...MATCHING_EXPECTED,
      pickupEarliestOn: "2026-01-01",
      valuation: "full_value" as const,
    };
    const result = extractQuoteFieldScorer(BASE_EXTRACTION, expected);
    expect(result.score).toBeCloseTo(4 / 6);
    expect(result.notes).toMatch(/pickupEarliestOn/);
    expect(result.notes).toMatch(/valuation/);
  });

  it("never gives credit for just the beginning or the wrong flexibility", () => {
    for (const [latestOn, flexibility] of [
      ["2026-11-03", "exact"],
      ["2026-11-05", "exact"],
      ["2026-11-04", "flexible"],
    ] as const) {
      const pickupWindow = {
        value: { earliestOn: MATCHING_EXPECTED.pickupEarliestOn, latestOn, flexibility },
        span: null,
      };
      const result = extractQuoteFieldScorer(
        { ...BASE_EXTRACTION, pickupWindow },
        MATCHING_EXPECTED,
      );
      expect(result.score).toBeCloseTo(5 / 6);
      expect(result.notes).toMatch(/pickup(LatestOn|Flexibility)/);
      expect(result.notes).not.toContain("2026");
    }
    expect(() =>
      extractQuoteFieldScorer(BASE_EXTRACTION, { ...MATCHING_EXPECTED, pickupLatestOn: null }),
    ).toThrow(/Incomplete pickup/);
  });

  it("scores 0 when every field is wrong", () => {
    const allWrong = {
      vendorRole: "broker",
      quoteType: "nonbinding",
      valuation: "full_value",
      totalCents: 1,
      pickupEarliestOn: "1999-01-01",
      deliveryEarliestOn: "1999-01-01",
      pickupLatestOn: "1999-01-02",
      deliveryLatestOn: "1999-01-02",
    } as const;
    expect(extractQuoteFieldScorer(BASE_EXTRACTION, allWrong).score).toBe(0);
  });
});
