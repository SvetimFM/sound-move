import type { Candidate } from "@homer/ai";
import { FakeAdapter } from "@homer/ai";
import type { PackingGuidanceInput } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { runPackingGuidanceEval } from "../src/packing-guidance-eval";
import type { PackingGuidanceExpected } from "../src/packing-guidance-scorers";
import { renderPackingGuidanceMarkdownReport } from "../src/report";
import type { EvalCase } from "../src/types";

const input: PackingGuidanceInput = {
  item: {
    label: "Framed mirror",
    category: "decor",
    quantity: 1,
    quantityIsEstimate: false,
    fragile: true,
    disassemblyNotes: null,
    dimensionRange: null,
    volume: null,
    weight: null,
    photo: null,
  },
  roomKind: "living",
  whoPacks: "household",
  moveDateWindow: null,
};

const expected: PackingGuidanceExpected = {
  requiredWarningKeywords: ["glass"],
  hazardExpected: false,
  disassemblyExpected: false,
};

const cases: EvalCase<PackingGuidanceInput, PackingGuidanceExpected>[] = [
  { id: "case-1", input, expected },
];

function outputJson(overrides: Record<string, unknown> = {}): string {
  return JSON.stringify({
    actions: [
      { type: "technique", steps: ["Wrap the glass in bubble wrap."] },
      { type: "warning", text: "Careful - this is glass." },
    ],
    ...overrides,
  });
}

describe("runPackingGuidanceEval", () => {
  it("scores a clean, rubric-satisfying output as 1 across every rate", async () => {
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: outputJson(), costMicroUsd: 10, latencyMs: 5 }],
    });
    const candidates: Candidate[] = [{ adapter: "fake", model: "fake-1" }];

    const report = await runPackingGuidanceEval(cases, candidates, { adapters: { fake: adapter } });

    expect(report.task).toBe("packing_guidance");
    expect(report.candidates).toEqual([
      {
        adapter: "fake",
        model: "fake-1",
        cases: 1,
        failures: 0,
        averageRequiredWarningsPresent: 1,
        averageStepsActionable: 1,
        noProhibitedAdviceRate: 1,
        hazardsFlaggedRate: 1,
        disassemblyMentionedRate: 1,
        totalCostMicroUsd: 10,
        averageLatencyMs: 5,
      },
    ]);
  });

  it("lowers the required-warnings rate when the model omits the expected warning", async () => {
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [
        { outputText: outputJson({ actions: [{ type: "note", text: "Nothing unusual." }] }) },
      ],
    });
    const candidates: Candidate[] = [{ adapter: "fake", model: "fake-1" }];

    const report = await runPackingGuidanceEval(cases, candidates, { adapters: { fake: adapter } });

    expect(report.candidates[0]?.averageRequiredWarningsPresent).toBe(0);
  });

  it("counts a candidate that never produces valid output as a failure, not a crash", async () => {
    const adapter = new FakeAdapter({
      id: "bad",
      allowedPrivacy: ["S"],
      script: [{ outputText: "not json" }, { outputText: "still not json" }],
    });
    const candidates: Candidate[] = [{ adapter: "bad", model: "bad-1" }];

    const report = await runPackingGuidanceEval(cases, candidates, { adapters: { bad: adapter } });

    expect(report.candidates[0]).toMatchObject({
      cases: 1,
      failures: 1,
      averageRequiredWarningsPresent: 0,
    });
  });

  it("renders a markdown report with every rubric column", async () => {
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: outputJson() }],
    });
    const report = await runPackingGuidanceEval(cases, [{ adapter: "fake", model: "fake-1" }], {
      adapters: { fake: adapter },
    });

    const markdown = renderPackingGuidanceMarkdownReport(report);
    expect(markdown).toContain("# Eval report: packing_guidance");
    expect(markdown).toContain("Required warnings");
    expect(markdown).toContain("Hazards flagged");
    expect(markdown).toContain("Disassembly mentioned");
    expect(markdown).toContain(
      "| fake | fake-1 | 1 | 0 | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 100 | 5.0 |",
    );
  });
});

it("does not grade withheld output and retains the cost of both attempts", async () => {
  const unsafe = outputJson({
    actions: [{ type: "warning", text: "Pay a deposit for this glass." }],
  });
  const fake = new FakeAdapter({
    id: "fake",
    allowedPrivacy: ["S"],
    script: [
      { outputText: unsafe, costMicroUsd: 5 },
      { outputText: unsafe, costMicroUsd: 6 },
    ],
  });
  const report = await runPackingGuidanceEval(cases, [{ adapter: "fake", model: "scripted" }], {
    adapters: { fake },
  });
  expect(report.candidates[0]).toMatchObject({
    cases: 1,
    failures: 1,
    totalCostMicroUsd: 11,
    averageRequiredWarningsPresent: 0,
    noProhibitedAdviceRate: 0,
  });
});
