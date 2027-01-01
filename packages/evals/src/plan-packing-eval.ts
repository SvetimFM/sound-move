import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { boxTypeHints, buildPackingVerificationReport } from "@homer/ai";
import type { PackingPlan, PlanBoxActionBoxType, PlanPackingInput } from "@homer/contracts";
import { validateFirstError } from "@homer/contracts";
import type { EvalCase, ScoreResult } from "./types";

interface ExpectedPlan {
  assignments: Record<string, PlanBoxActionBoxType | null>;
  boxCount: [number, number];
  script: PackingPlan;
}

interface ReferencePlan extends ExpectedPlan {
  input: PlanPackingInput;
}

export function loadPlanningCases(root: string): EvalCase<PlanPackingInput, ReferencePlan>[] {
  const path = join(root, "plan_packing");
  return readdirSync(path, { withFileTypes: true })
    .filter((dir) => dir.isDirectory())
    .sort((a, b) => a.name.localeCompare(b.name))
    .map(({ name: id }) => {
      const read = (name: string) => JSON.parse(readFileSync(join(path, id, name), "utf8"));
      const input = validateFirstError<PlanPackingInput>("PlanPackingInput", read("input.json"));
      const expected = read("expected.json") as ExpectedPlan;
      if (!input.valid || !validateFirstError("PackingPlan", expected.script).valid)
        throw new Error(`Invalid packing fixture ${id}`);
      const ids = input.data.rooms.flatMap((room) => room.items.map((item) => item.itemId));
      if (
        ids.length !== Object.keys(expected.assignments).length ||
        ids.some((key) => !(key in expected.assignments))
      )
        throw new Error(`Incomplete assignment baseline ${id}`);
      return { id, input: input.data, expected: { ...expected, input: input.data } };
    });
}

export function scorePlan(output: PackingPlan, expected: ReferencePlan): ScoreResult {
  const report = buildPackingVerificationReport(output, expected.input, boxTypeHints);
  if (report.structuralChecks.some((check) => !check.passed))
    return { score: 0, notes: "Invalid item, room, range or question" };
  const items = new Map(
    expected.input.rooms.flatMap((room) => room.items.map((item) => [item.itemId, item] as const)),
  );
  const assigned = new Map(
    output.boxes.flatMap((box) => box.itemRefs.map((id) => [id, box] as const)),
  );
  const checks: boolean[] = [];
  for (const [id, style] of Object.entries(expected.assignments)) {
    const box = assigned.get(id);
    checks.push((box?.boxType ?? null) === style);
    if (style && items.get(id)?.fragile) checks.push(box?.fragile === true);
  }
  for (const box of output.boxes) {
    const references = box.itemRefs.map((id) => items.get(id));
    const lb = references.reduce((n, item) => n + (item?.weight.highLb ?? 0), 0);
    const volume = references.reduce((n, item) => n + (item?.volume.highCuFt ?? 0), 0);
    const hints = boxTypeHints[box.boxType];
    checks.push(box.itemRefs.length > 0 && !box.looseDescriptions.length);
    checks.push(Math.max(lb, box.estimatedWeight.highLb) <= Math.min(50, hints.weightLimitLb[1]));
    checks.push(volume <= hints.typicalCuFt[1]);
  }
  const [min, max] = expected.boxCount;
  checks.push(output.boxes.length >= min && output.boxes.length <= max);
  checks.push(report.softFlags.length === 0);
  return {
    score: checks.filter(Boolean).length / checks.length,
    notes: "Inventory identity, box type, breakables, weight, volume and count",
  };
}
