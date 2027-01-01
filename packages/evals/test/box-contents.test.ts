import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { FakeAdapter } from "@homer/ai";
import { describe, expect, it } from "vitest";
import { boxScore, loadBoxSessions, replayBoxes, stepInput } from "../src/box-contents-eval";

const cases = loadBoxSessions(join(dirname(fileURLToPath(import.meta.url)), "..", "corpus"));
describe("box session replay", () => {
  it("carries previous observations and advice forward to the next step", () => {
    const session = cases.find((c) => c.id === "kitchen-padded");
    if (!session?.steps[0]) throw new Error("Missing kitchen case");
    const first = session.steps[0].script;
    const next = stepInput(session, 1, [first]);
    expect(next.seenRefs).toEqual([1]);
    expect(next.guidanceHistory[0]).toContain("Pad each plate");
    expect(boxScore(session, [first]).recall).toBe(0.5);
    expect(boxScore(session, [first, first]).precision).toBe(0.5);
  });
  it("penalizes missing guidance and a partial count", () => {
    const session = cases.find((c) => c.id === "incomplete-set");
    if (!session?.steps[0]) throw new Error("Missing fragile case");
    const first = session.steps[0].script;
    expect(
      boxScore(session, [
        {
          ...first,
          questions: [],
          guides: [],
          recordContents: first.recordContents.map((line) => ({ ...line, quantity: 6 })),
        },
      ]),
    ).toEqual({ recall: 0, precision: 0, advice: 0 });
  });
  it("reports cost across steps per carton and final recall", async () => {
    const fake = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: cases.flatMap((c) =>
        c.steps.map((s) => ({ outputText: JSON.stringify(s.script), costMicroUsd: 123 })),
      ),
    });
    const report = await replayBoxes(cases, [{ adapter: "fake", model: "test" }], { fake });
    expect(cases).toHaveLength(5);
    expect(report).toContain("mixed-items | 3 | 1.00 | 1.00 | 1.00 | 0.000369 | 0 | 0");
    expect(report.match(/1\.00 \| 1\.00 \| 1\.00/g)).toHaveLength(5);
  });
});

describe("evidence for one carton", () => {
  const base = cases.find((c) => c.id === "incomplete-set");
  if (!base?.steps[0] || !base.expected[0]) throw new Error("Missing first incomplete set");
  const session = base,
    first = base.steps[0].script,
    one = base.expected[0];
  it("carries a real reply and tip outcome and never invents a skipped reply", () => {
    const input = stepInput(session, 1, [first]);
    expect(input.guidanceHistory).toEqual(["Done · Cushion each glass."]);
    expect(input.answers).toEqual([
      { questionId: "q1", question: "Are all six packed?", answer: "No" },
    ]);
    const wrong = stepInput(session, 1, [
      { ...first, questions: [{ question: "Are the dishes packed?", options: ["Yes", "No"] }] },
    ]);
    expect(wrong.answers).toEqual([]);
    const changed = stepInput(session, 1, [
      { ...first, questions: [{ question: "Are all six packed?", options: ["All", "Maybe"] }] },
    ]);
    expect(changed.answers).toEqual([]);
    const skipped = structuredClone(session);
    const q = skipped.steps[0]?.decisions?.questions?.[0];
    if (!q) throw new Error("Missing tap");
    q.answer = null;
    expect(stepInput(skipped, 1, [first]).answers).toEqual([]);
    expect(stepInput(session, 1, [{ ...first, guides: [] }]).guidanceHistory).toEqual([]);
  });
  it("scores a sighting once and requires the right picture and carton", () => {
    const metric = boxScore({ ...session, expected: [one, one] }, [first]);
    expect(metric.recall).toBe(0.5);
    expect(metric.precision).toBe(1);
    for (const wrong of [
      { frameIndex: -1 },
      { frameIndex: 1 },
      { boxNumber: 9999 },
      { quantity: 6 },
      { itemRef: null },
    ]) {
      const recordContents = first.recordContents.map((f) => ({ ...f, ...wrong }));
      const m = boxScore(session, [{ ...first, recordContents }]);
      expect(m.precision).toBe(0);
      expect(m.recall).toBe(0);
    }
    const extra = {
      ...first,
      recordContents: first.recordContents.map((f) => ({
        ...f,
        itemRef: null,
        label: "Unsupported piece",
      })),
    };
    expect(boxScore(session, [first, extra]).precision).toBe(0.5);
  });
  it("distinguishes instructions and actual count questions from labels or negations", () => {
    const negative = {
      ...first,
      guides: ["Very heavy!", "Do not wrap the mugs.", "Fragile."],
      questions: [{ question: "Ready?", options: ["Yes", "No"] }],
    };
    const all = {
      ...session,
      guidance: ["fragile", "heavy", "uncertain"] as typeof session.guidance,
    };
    expect(boxScore(all, [negative]).advice).toBe(0);
    expect(
      boxScore(all, [
        { ...first, guides: ["Add padding between cups.", "Split this into two boxes."] },
      ]).advice,
    ).toBe(1);
  });
  it("includes repair attempts, paid failures and missing choices in the report", async () => {
    const fake = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [
        { outputText: "{}", costMicroUsd: 100 },
        { outputText: "{}", costMicroUsd: 200 },
        { outputText: JSON.stringify(session.steps[1]?.script), costMicroUsd: 500 },
      ],
    });
    const report = await replayBoxes([session], [{ adapter: "fake", model: "unit" }], { fake });
    expect(report).toContain("0.000800 | 0 | 1 | 0/2");
    expect(report).toContain("incomplete-set | 2 | 0.00 | 0.00");
  });
  it("does not present an unconfigured run as a completed evaluation", async () => {
    await expect(
      replayBoxes([session], [{ adapter: "unregistered", model: "unit" }], {}),
    ).rejects.toThrow();
  });
});
