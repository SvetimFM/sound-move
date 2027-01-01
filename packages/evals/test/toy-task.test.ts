import { readdirSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import type { Candidate, ModelRequest, TaskDefinition } from "@homer/ai";
import { FakeAdapter } from "@homer/ai";
import type { Money } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { renderMarkdownReport } from "../src/report";
import { runEval } from "../src/run-eval";
import type { EvalCase, Scorer } from "../src/types";

const corpusRoot = join(dirname(fileURLToPath(import.meta.url)), "..", "corpus", "toy_task");

interface ToyInput {
  readonly text: string;
}

function loadCases(): EvalCase<ToyInput, Money>[] {
  return readdirSync(corpusRoot, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => entry.name)
    .sort()
    .map((caseId) => {
      const casePath = join(corpusRoot, caseId);
      const text = readFileSync(join(casePath, "input", "text.txt"), "utf8").trim();
      const expected = JSON.parse(readFileSync(join(casePath, "expected.json"), "utf8")) as Money;
      return { id: caseId, input: { text }, expected };
    });
}

// A synthetic toy task: packages/evals exercises runEval/renderMarkdownReport against it, since
// no real task exists in this phase (docs/architecture/ai-layer.md marks the first real tasks
// "Phase 1"). It validates against the real Money schema through @homer/contracts.
const toyTask: TaskDefinition<ToyInput, Money> = {
  name: "toy_task",
  version: "1",
  outputSchema: "Money",
  privacy: "A",
  buildRequest: (input): ModelRequest => ({ prompt: `Extract the amount: ${input.text}` }),
};

const exactMoneyScorer: Scorer<Money, Money> = (output, expected) => ({
  score:
    output.amountCents === expected.amountCents && output.currency === expected.currency ? 1 : 0,
});

describe("runEval", () => {
  const cases = loadCases();

  it("loads all three toy_task corpus cases", () => {
    expect(cases.map((c) => c.id)).toEqual(["case-1", "case-2", "case-3"]);
  });

  it("scores a candidate that gets every case right", async () => {
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["A"],
      script: cases.map((c) => ({
        outputText: JSON.stringify(c.expected),
        costMicroUsd: 10,
        latencyMs: 5,
      })),
    });
    const candidates: Candidate[] = [{ adapter: "fake", model: "fake-1" }];

    const report = await runEval(toyTask, cases, candidates, exactMoneyScorer, {
      adapters: { fake: adapter },
    });

    expect(report.task).toBe("toy_task");
    expect(report.candidates).toEqual([
      {
        adapter: "fake",
        model: "fake-1",
        cases: 3,
        failures: 0,
        averageScore: 1,
        totalCostMicroUsd: 30,
        averageLatencyMs: 5,
      },
    ]);
  });

  it("compares two candidates, one of which gets a case wrong", async () => {
    const perfectAdapter = new FakeAdapter({
      id: "perfect",
      allowedPrivacy: ["A"],
      script: cases.map((c) => ({ outputText: JSON.stringify(c.expected) })),
    });
    const flakyAdapter = new FakeAdapter({
      id: "flaky",
      allowedPrivacy: ["A"],
      // case-1 right, case-2 wrong amount (still schema-valid Money, so no repair is triggered;
      // only the scorer catches it), case-3 right.
      script: [
        { outputText: JSON.stringify({ amountCents: 5000, currency: "USD" }) },
        { outputText: JSON.stringify({ amountCents: 999, currency: "USD" }) },
        { outputText: JSON.stringify({ amountCents: 0, currency: "USD" }) },
      ],
    });
    const candidates: Candidate[] = [
      { adapter: "perfect", model: "perfect-1" },
      { adapter: "flaky", model: "flaky-1" },
    ];

    const report = await runEval(toyTask, cases, candidates, exactMoneyScorer, {
      adapters: { perfect: perfectAdapter, flaky: flakyAdapter },
    });

    expect(report.candidates[0]?.averageScore).toBe(1);
    expect(report.candidates[1]?.averageScore).toBeCloseTo(2 / 3);
    expect(report.candidates[1]?.failures).toBe(0);
  });

  it("renders a markdown report comparing candidates", async () => {
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["A"],
      script: cases.map((c) => ({ outputText: JSON.stringify(c.expected) })),
    });
    const report = await runEval(
      toyTask,
      cases,
      [{ adapter: "fake", model: "fake-1" }],
      exactMoneyScorer,
      {
        adapters: { fake: adapter },
      },
    );

    const markdown = renderMarkdownReport(report);
    expect(markdown).toContain("# Eval report: toy_task");
    expect(markdown).toContain("| fake | fake-1 | 3 | 0 | 1.00 |");
  });
});
