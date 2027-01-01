import type { PackingInventoryItem, PlanBoxAction, PlanPackingInput } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { boxTypeHints } from "../src/box-type-hints";
import { buildPackingVerificationReport } from "../src/verifiers";
import {
  checkFragileMixedWithHeavy,
  checkItemReferences,
  checkOversizedItems,
  checkRoomReferences,
  checkWeightLimits,
  indexItemsById,
} from "../src/verifiers/packing";

function item(overrides: Partial<PackingInventoryItem> = {}): PackingInventoryItem {
  return {
    itemId: "11111111-1111-4111-8111-111111111111",
    label: "Floor lamp",
    category: "decor",
    quantity: 1,
    quantityIsEstimate: false,
    dimensionRange: null,
    volume: { lowCuFt: 3, highCuFt: 5, confidence: 0.5, method: "category_prior" },
    weight: { lowLb: 8, highLb: 15, confidence: 0.5, method: "category_prior" },
    fragile: false,
    disassemblyNotes: null,
    ...overrides,
  };
}

function box(overrides: Partial<PlanBoxAction> = {}): PlanBoxAction {
  return {
    ref: "box-1",
    roomIndex: 0,
    boxType: "medium",
    itemRefs: [],
    looseDescriptions: [],
    estimatedWeight: { lowLb: 8, highLb: 15, confidence: 0.5, method: "category_prior" },
    fragile: false,
    packingNotes: null,
    ...overrides,
  };
}

function input(overrides: Partial<PlanPackingInput> = {}): PlanPackingInput {
  return {
    rooms: [{ roomKind: "living", roomName: "Living room", items: [item()] }],
    whoPacks: "household",
    dateWindow: null,
    ...overrides,
  };
}

describe("indexItemsById", () => {
  it("indexes every item across every room by its own itemId", () => {
    const rooms = [
      { roomKind: "living" as const, roomName: "Living room", items: [item({ itemId: "a" })] },
      { roomKind: "kitchen" as const, roomName: "Kitchen", items: [item({ itemId: "b" })] },
    ];
    const map = indexItemsById(rooms);
    expect(map.size).toBe(2);
    expect(map.get("a")?.itemId).toBe("a");
    expect(map.get("b")?.itemId).toBe("b");
  });

  it("returns an empty map for no rooms, and skips a room with no items", () => {
    expect(indexItemsById([]).size).toBe(0);
    expect(indexItemsById([{ roomKind: "living", roomName: "Living room", items: [] }]).size).toBe(
      0,
    );
  });
});

describe("checkRoomReferences", () => {
  it("passes a box whose roomIndex is within range", () => {
    const checks = checkRoomReferences([box({ roomIndex: 0 })], 1);
    expect(checks).toHaveLength(1);
    expect(checks[0]?.passed).toBe(true);
    expect(checks[0]?.boxRefs).toEqual(["box-1"]);
  });

  it("fails a box whose roomIndex is out of range (empty rooms)", () => {
    const checks = checkRoomReferences([box({ roomIndex: 0 })], 0);
    expect(checks[0]?.passed).toBe(false);
    expect(checks[0]?.reason).toMatch(/out of range/);
  });

  it("fails a negative roomIndex", () => {
    const checks = checkRoomReferences([box({ roomIndex: -1 })], 2);
    expect(checks[0]?.passed).toBe(false);
  });
});

describe("checkItemReferences", () => {
  it("passes a box whose itemRefs all resolve to known items", () => {
    const itemsById = indexItemsById([
      { roomKind: "living", roomName: "Living room", items: [item({ itemId: "a" })] },
    ]);
    const checks = checkItemReferences([box({ itemRefs: ["a"] })], itemsById);
    expect(checks).toHaveLength(1);
    expect(checks[0]?.passed).toBe(true);
  });

  it("fails an itemRef that doesn't resolve to any item sent", () => {
    const itemsById = indexItemsById([]);
    const checks = checkItemReferences([box({ itemRefs: ["unknown-item"] })], itemsById);
    expect(checks[0]?.passed).toBe(false);
    expect(checks[0]?.reason).toMatch(/not one of the items sent/);
  });

  it("flags the same item claimed by two different boxes", () => {
    const itemsById = indexItemsById([
      { roomKind: "living", roomName: "Living room", items: [item({ itemId: "a" })] },
    ]);
    const boxes = [box({ ref: "box-1", itemRefs: ["a"] }), box({ ref: "box-2", itemRefs: ["a"] })];
    const checks = checkItemReferences(boxes, itemsById);
    // One passing reference check per box, plus one failing "claimed by both" flag.
    expect(checks.filter((c) => !c.passed)).toHaveLength(1);
    const flag = checks.find((c) => !c.passed);
    expect(flag?.boxRefs).toEqual(["box-1", "box-2"]);
  });

  it("rejects a repeated item even within one box", () => {
    const itemsById = indexItemsById([
      { roomKind: "living", roomName: "Living room", items: [item({ itemId: "a" })] },
    ]);
    const checks = checkItemReferences([box({ itemRefs: ["a", "a"] })], itemsById);
    expect(checks.some((c) => !c.passed)).toBe(true);
  });
});

describe("checkWeightLimits", () => {
  it("passes a box within its box type's typical weight limit", () => {
    const checks = checkWeightLimits(
      [
        box({
          boxType: "medium",
          estimatedWeight: { lowLb: 10, highLb: 20, confidence: 0.5, method: "x" },
        }),
      ],
      boxTypeHints,
    );
    expect(checks).toHaveLength(0);
  });

  it("flags a box over its box type's typical weight limit", () => {
    const checks = checkWeightLimits(
      [
        box({
          ref: "box-2",
          boxType: "dish_pack",
          estimatedWeight: { lowLb: 45, highLb: 70, confidence: 0.6, method: "x" },
        }),
      ],
      boxTypeHints,
    );
    expect(checks).toHaveLength(1);
    expect(checks[0]?.passed).toBe(false);
    expect(checks[0]?.boxRefs).toEqual(["box-2"]);
    expect(checks[0]?.reason).toMatch(/planning target/);
  });
});

describe("checkFragileMixedWithHeavy", () => {
  it("does not flag a box with only fragile, light items", () => {
    const itemsById = indexItemsById([
      {
        roomKind: "living",
        roomName: "Living room",
        items: [
          item({
            itemId: "a",
            fragile: true,
            weight: { lowLb: 1, highLb: 2, confidence: 0.5, method: "x" },
          }),
        ],
      },
    ]);
    const checks = checkFragileMixedWithHeavy([box({ itemRefs: ["a"] })], itemsById);
    expect(checks).toHaveLength(0);
  });

  it("flags a box with a fragile item and a heavy non-fragile item together", () => {
    const itemsById = indexItemsById([
      {
        roomKind: "living",
        roomName: "Living room",
        items: [
          item({
            itemId: "a",
            fragile: true,
            weight: { lowLb: 1, highLb: 2, confidence: 0.5, method: "x" },
          }),
          item({
            itemId: "b",
            label: "Dumbbell set",
            fragile: false,
            weight: { lowLb: 25, highLb: 30, confidence: 0.5, method: "x" },
          }),
        ],
      },
    ]);
    const checks = checkFragileMixedWithHeavy([box({ itemRefs: ["a", "b"] })], itemsById);
    expect(checks).toHaveLength(1);
    expect(checks[0]?.reason).toMatch(/Dumbbell set/);
  });

  it("flags a box.fragile box even when every item in it came back unknown", () => {
    // box.fragile true, but no known heavy item in itemsById - should not throw, and not flag
    // without a heavy item to point at.
    const checks = checkFragileMixedWithHeavy([box({ fragile: true, itemRefs: [] })], new Map());
    expect(checks).toHaveLength(0);
  });
});

describe("checkOversizedItems", () => {
  it("does not flag an item within every box type's typical capacity", () => {
    const itemsById = indexItemsById([
      { roomKind: "living", roomName: "Living room", items: [item({ itemId: "a" })] },
    ]);
    const checks = checkOversizedItems([box({ itemRefs: ["a"] })], itemsById, boxTypeHints);
    expect(checks).toHaveLength(0);
  });

  it("flags an item larger than the largest box type's typical capacity", () => {
    const hugeSofa = item({
      itemId: "a",
      label: "Sectional sofa",
      volume: { lowCuFt: 50, highCuFt: 80, confidence: 0.5, method: "x" },
    });
    const itemsById = indexItemsById([
      { roomKind: "living", roomName: "Living room", items: [hugeSofa] },
    ]);
    const checks = checkOversizedItems([box({ itemRefs: ["a"] })], itemsById, boxTypeHints);
    expect(checks).toHaveLength(1);
    expect(checks[0]?.reason).toMatch(/move loose or crated/);
  });
});

describe("buildPackingVerificationReport", () => {
  it("combines structural checks and soft flags into one report", () => {
    const report = buildPackingVerificationReport(
      { boxes: [box({ itemRefs: [] })], materials: [], questions: [], notes: [] },
      input(),
      boxTypeHints,
    );
    expect(report.structuralChecks.length).toBeGreaterThan(0);
    expect(report.softFlags).toEqual([]);
  });

  it("reports a structural issue for an out-of-range roomIndex", () => {
    const report = buildPackingVerificationReport(
      { boxes: [box({ roomIndex: 5 })], materials: [], questions: [], notes: [] },
      input(),
      boxTypeHints,
    );
    expect(report.structuralChecks.some((c) => !c.passed)).toBe(true);
  });
});
