import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { FakeAdapter, planPacking } from "@homer/ai";
import { describe, expect, it } from "vitest";
import { loadPlanningCases, scorePlan } from "../src/plan-packing-eval";
import { runEval } from "../src/run-eval";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "corpus");
const cases = loadPlanningCases(root);
describe("plan_packing evaluation", () => {
  it("runs synthetic households end to end through the task runner", async () => {
    const fake = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: cases.map(({ expected }) => ({ outputText: JSON.stringify(expected.script) })),
    });
    const result = await runEval(
      planPacking,
      cases,
      [{ adapter: "fake", model: "scripted" }],
      scorePlan,
      { adapters: { fake } },
    );
    expect(result.candidates[0]).toMatchObject({ cases: 5, failures: 0, averageScore: 1 });
  });
  it("gives no credit to broken references or a cross-room duplication", () => {
    const expected = cases.find((c) => c.id === "two-rooms")?.expected;
    if (!expected) throw new Error("missing fixture");
    const script = expected.script;
    const repeated = script.boxes.at(0);
    if (!repeated) throw new Error("missing box");
    expect(scorePlan({ ...script, boxes: [...script.boxes, repeated] }, expected).score).toBe(0);
    expect(scorePlan({ ...script, boxes: [{ ...repeated, roomIndex: 1 }] }, expected).score).toBe(
      0,
    );
  });
  it("penalizes an underreported load and an empty proposal even when the nominal weight looks fine", () => {
    const expected = cases.find((c) => c.id === "heavy-books")?.expected;
    if (!expected) throw new Error("missing fixture");
    const first = expected.script.boxes[0];
    if (!first) throw new Error("missing box");
    const itemRefs = expected.script.boxes.flatMap((box) => box.itemRefs);
    expect(
      scorePlan({ ...expected.script, boxes: [{ ...first, itemRefs }] }, expected).score,
    ).toBeLessThan(1);
    expect(scorePlan({ ...expected.script, boxes: [] }, expected).score).toBeLessThan(1);
  });
});
