import type { Candidate } from "@homer/ai";
import { FakeAdapter, joinPages } from "@homer/ai";
import { describe, expect, it } from "vitest";
import { runExtractQuoteEval } from "../src/extract-quote-eval";
import { renderExtractQuoteMarkdownReport } from "../src/report";
import type { ExtractQuoteExpected } from "../src/scorers";
import type { EvalCase } from "../src/types";

const sourceText = joinPages(["Smith Movers LLC\nThis is a binding estimate.", "Total: $1,000.00"]);

function outputJson(overrides: Record<string, unknown> = {}): string {
  return JSON.stringify({
    vendor: { name: null, usdot: null, mcNumber: null, role: { value: "carrier", span: null } },
    quoteType: {
      value: "binding",
      span: { page: 1, quote: "This is a binding estimate." },
    },
    total: {
      value: { amountCents: 100000, currency: "USD" },
      span: { page: 2, quote: "Total: $1,000.00" },
    },
    lineItems: [],
    includedServices: [],
    excludedServices: [],
    inventory: [],
    basis: { value: "unknown", span: null },
    estimatedWeightLb: null,
    estimatedVolumeCuFt: null,
    valuation: { value: "unknown", span: null },
    pickupWindow: null,
    deliveryWindow: null,
    deposit: null,
    cancellationTerms: null,
    ...overrides,
  });
}

const expected: ExtractQuoteExpected = {
  vendorRole: "carrier",
  quoteType: "binding",
  valuation: "unknown",
  totalCents: 100000,
  pickupEarliestOn: null,
  deliveryEarliestOn: null,
  pickupLatestOn: null,
  deliveryLatestOn: null,
};

const cases: EvalCase<{ text: string; pageCount: number }, ExtractQuoteExpected>[] = [
  { id: "case-1", input: { text: sourceText, pageCount: 2 }, expected },
];

describe("runExtractQuoteEval", () => {
  it("reports a perfect field score and full span accuracy when both spans verify", async () => {
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: outputJson(), costMicroUsd: 10, latencyMs: 5 }],
    });
    const candidates: Candidate[] = [{ adapter: "fake", model: "fake-1" }];

    const report = await runExtractQuoteEval(cases, candidates, { adapters: { fake: adapter } });

    expect(report.task).toBe("extract_quote");
    expect(report.candidates).toEqual([
      {
        adapter: "fake",
        model: "fake-1",
        cases: 1,
        failures: 0,
        averageFieldScore: 1,
        spanAccuracy: 1,
        givenSpans: 2,
        verifiedSpans: 2,
        expectedTotals: 1,
        supportedTotals: 1,
        incorrectVerifiedTotals: 0,
        expectedWindows: 0,
        exactWindows: 0,
        supportedWindows: 0,
        incorrectVerifiedWindows: 0,
        unexpectedWindows: 0,
        totalCostMicroUsd: 10,
        averageLatencyMs: 5,
      },
    ]);
  });

  it("separates complete answers and their source support, even on failed cases", async () => {
    const pickup = "Pickup window: 2028-02-29 to 2028-03-01";
    const dates = { earliestOn: "2028-02-29", latestOn: "2028-03-01", flexibility: "flexible" };
    const reference = {
      ...expected,
      pickupEarliestOn: dates.earliestOn,
      pickupLatestOn: dates.latestOn,
    };
    const text = `${sourceText}\n${pickup}`;
    const cited = outputJson({ pickupWindow: { value: dates, span: { page: 2, quote: pickup } } });
    const bare = outputJson({ pickupWindow: { value: dates, span: null } });
    const cases = [
      reference,
      reference,
      { ...reference, pickupLatestOn: "2028-03-02" },
      expected,
      reference,
    ].map((expected, index) => ({ id: String(index), input: { text, pageCount: 2 }, expected }));
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [cited, bare, cited, cited, "bad", "bad"].map((outputText) => ({ outputText })),
    });
    const result = await runExtractQuoteEval(cases, [{ adapter: "fake", model: "check" }], {
      adapters: { fake: adapter },
    });
    expect(result.candidates[0]).toMatchObject({
      expectedWindows: 4,
      exactWindows: 2,
      supportedWindows: 1,
      incorrectVerifiedWindows: 2,
      unexpectedWindows: 1,
      failures: 1,
    });
    const report = renderExtractQuoteMarkdownReport(result);
    expect(report).toContain("1 / 4");
    expect(report).not.toContain("2028");
  });

  it("lowers span accuracy when a given span does not actually verify, without affecting field score", async () => {
    // A 2/3 span ratio is below extract_quote's verifiedSpanRatioFloor (0.9 -
    // packages/ai/src/tasks/extract-quote.ts), so this is now also a repair-then-"inconsistent"
    // case (security review, "Escalation policy") rather than a plain "valid" one - the FakeAdapter
    // needs a second scripted response for the repair attempt. As the only candidate, its output
    // is still returned (not discarded), which is what this eval reads either way.
    const flawedOutput = outputJson({
      valuation: { value: "unknown", span: { page: 1, quote: "text that is not on page 1" } },
    });
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: flawedOutput }, { outputText: flawedOutput }],
    });
    const candidates: Candidate[] = [{ adapter: "fake", model: "fake-1" }];

    const report = await runExtractQuoteEval(cases, candidates, { adapters: { fake: adapter } });

    expect(report.candidates[0]?.failures).toBe(0);
    expect(report.candidates[0]?.averageFieldScore).toBe(1);
    // 2 of 3 given spans verify (quoteType, total); the fabricated valuation span does not.
    expect(report.candidates[0]?.spanAccuracy).toBeCloseTo(2 / 3);
  });

  it("leaves an empty denominator unmeasured and counts the missing price", async () => {
    const candidate = { adapter: "fake", model: "test" };
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [
        {
          outputText: outputJson({
            quoteType: { value: "binding", span: null },
            total: { value: { amountCents: 100000, currency: "USD" }, span: null },
          }),
        },
      ],
    });
    const result = await runExtractQuoteEval(cases, [candidate], { adapters: { fake: adapter } });
    expect(result.candidates[0]).toMatchObject({
      averageFieldScore: 1,
      spanAccuracy: null,
      givenSpans: 0,
      verifiedSpans: 0,
      expectedTotals: 1,
      supportedTotals: 0,
    });
    const rendered = renderExtractQuoteMarkdownReport(result);
    expect(rendered).toContain("Unmeasured");
    expect(rendered).toContain("Scripted replay");
    expect(rendered).not.toContain("Smith Movers");
  });
  it("separates the exact supported price from the field score's tolerance", async () => {
    const candidate = { adapter: "fake", model: "test" };
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: outputJson() }],
    });
    const result = await runExtractQuoteEval(
      [
        {
          id: "wrong-price",
          input: { text: sourceText, pageCount: 2 },
          expected: { ...expected, totalCents: 100001 },
        },
      ],
      [candidate],
      { adapters: { fake: adapter } },
    );
    expect(result.candidates[0]).toMatchObject({
      averageFieldScore: 1,
      spanAccuracy: 1,
      supportedTotals: 0,
      incorrectVerifiedTotals: 1,
    });
  });

  it("counts a candidate that never produces valid output as a failure, not a crash", async () => {
    const adapter = new FakeAdapter({
      id: "bad",
      allowedPrivacy: ["S"],
      script: [{ outputText: "not json" }, { outputText: "still not json" }],
    });
    const candidates: Candidate[] = [{ adapter: "bad", model: "bad-1" }];

    const report = await runExtractQuoteEval(cases, candidates, { adapters: { bad: adapter } });

    expect(report.candidates[0]).toMatchObject({ cases: 1, failures: 1, averageFieldScore: 0 });
  });
});
