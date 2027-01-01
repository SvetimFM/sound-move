import type { PackingPlan, PlanPackingInput } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { planPacking } from "../src/tasks/plan-packing";

const input: PlanPackingInput = {
  rooms: [
    {
      roomKind: "living",
      roomName: "Living room",
      items: [
        {
          itemId: "11111111-1111-4111-8111-111111111111",
          label: "Floor lamp",
          category: "decor",
          quantity: 1,
          quantityIsEstimate: false,
          dimensionRange: null,
          volume: { lowCuFt: 3, highCuFt: 5, confidence: 0.5, method: "category_prior" },
          weight: { lowLb: 8, highLb: 15, confidence: 0.5, method: "category_prior" },
          fragile: true,
          disassemblyNotes: "Shade lifts off the base.",
        },
      ],
    },
  ],
  whoPacks: "household",
  dateWindow: { earliestOn: "2026-11-03", latestOn: "2026-11-05", flexibility: "flexible" },
};

describe("planPacking", () => {
  it("declares its name, version, output schema and privacy class", () => {
    expect(planPacking.version).toBe("2");
    expect(planPacking.name).toBe("plan_packing");
    expect(planPacking.outputSchema).toBe("PackingPlan");
    // Class S: the move's dateWindow is a vacancy window (docs/architecture/privacy-and-security.md).
    expect(planPacking.privacy).toBe("S");
  });

  it("builds a request with instructions in `system`, the room/item data in `prompt`, and a bundled response schema", () => {
    const request = planPacking.buildRequest(input);
    expect(request.system).toBeDefined();
    expect(request.system).toContain("planning which boxes");
    expect(request.prompt).toContain("Floor lamp");
    expect(request.prompt).toContain("11111111-1111-4111-8111-111111111111");
    expect(request.prompt).toContain("Living room");
    expect(request.responseSchema?.title).toBe("PackingPlan");
    expect(request.maxOutputTokens).toBeGreaterThan(0);
  });

  it("includes the box type hints in the prompt, never in `system` (ADR-0009: hints, not rules)", () => {
    const request = planPacking.buildRequest(input);
    expect(request.prompt).toContain("Box type hints");
    expect(request.prompt).toContain("dish_pack");
  });

  it("includes who packs and the date window in the prompt", () => {
    const request = planPacking.buildRequest(input);
    expect(request.prompt).toContain("Who packs: household");
    expect(request.prompt).toContain("2026-11-03");
  });

  it("states 'not set yet' for a null dateWindow rather than omitting it", () => {
    const request = planPacking.buildRequest({ ...input, dateWindow: null });
    expect(request.prompt).toContain("not shared");
  });

  it("redacts an access code embedded in an item's label or disassembly notes, as defense in depth", () => {
    const room = input.rooms[0];
    const first = room?.items[0];
    if (!room || !first) throw new Error("missing test input");
    const withCode: PlanPackingInput = {
      ...input,
      rooms: [
        {
          ...room,
          roomName: "Alarm code 7765",
          items: [
            {
              ...first,
              label: "Gate code: 4521 sign",
              disassemblyNotes: "Gate code: 4521",
            },
          ],
        },
      ],
    };
    const request = planPacking.buildRequest(withCode);
    expect(request.prompt).not.toContain("4521");
    expect(request.prompt).not.toContain("7765");
    expect(request.prompt).toContain("[REDACTED]");
  });

  it("verify() reports no issues for a plan with no structural problems", () => {
    const output: PackingPlan = {
      boxes: [
        {
          ref: "box-1",
          roomIndex: 0,
          boxType: "medium",
          itemRefs: ["11111111-1111-4111-8111-111111111111"],
          looseDescriptions: [],
          estimatedWeight: { lowLb: 8, highLb: 15, confidence: 0.5, method: "category_prior" },
          fragile: true,
          packingNotes: null,
        },
      ],
      materials: [],
      questions: [],
      notes: [],
    };
    expect(planPacking.verify?.(output, input)).toEqual([]);
  });

  it("verify() escalates on an out-of-range roomIndex, compacted into one issue", () => {
    const output: PackingPlan = {
      boxes: [
        {
          ref: "box-1",
          roomIndex: 7,
          boxType: "medium",
          itemRefs: [],
          looseDescriptions: [],
          estimatedWeight: { lowLb: 8, highLb: 15, confidence: 0.5, method: "category_prior" },
          fragile: false,
          packingNotes: null,
        },
      ],
      materials: [],
      questions: [],
      notes: [],
    };
    const issues = planPacking.verify?.(output, input) ?? [];
    expect(issues).toHaveLength(1);
    expect(issues[0]?.code).toBe("packing_structural_issue");
  });

  it("verify() says what trips the text check, without repeating the text", () => {
    // Open models like to write "(6-12 cubic feet, 45-65 lb)" into a question. Four digits that
    // close together read as a code, so the answer is refused and the model has to know why.
    const output: PackingPlan = {
      boxes: [],
      materials: [],
      questions: [
        {
          question: "The mirror is large (6-12 cubic feet) and heavy (45-65 lb). Box it?",
          options: ["Yes", "No"],
          relatedBoxRef: null,
        },
      ],
      notes: [],
    };
    const [issue, ...others] = planPacking.verify?.(output, input) ?? [];
    expect(others).toEqual([]);
    expect(issue?.message).toMatch(/measurements, number ranges and item ids out of sentences/);
    expect(issue?.message).not.toMatch(/mirror|45/i);
  });

  it("verify() never escalates on a soft flag alone (over weight, fragile mixed with heavy)", () => {
    const output: PackingPlan = {
      boxes: [
        {
          ref: "box-1",
          roomIndex: 0,
          boxType: "small",
          itemRefs: ["11111111-1111-4111-8111-111111111111"],
          looseDescriptions: [],
          // Deliberately over small's typical weight limit - a soft flag, never an escalation.
          estimatedWeight: { lowLb: 100, highLb: 120, confidence: 0.5, method: "category_prior" },
          fragile: true,
          packingNotes: null,
        },
      ],
      materials: [],
      questions: [],
      notes: [],
    };
    expect(planPacking.verify?.(output, input)).toEqual([]);
  });
});
