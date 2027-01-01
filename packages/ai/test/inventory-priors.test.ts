import { describe, expect, it } from "vitest";
import {
  inventoryPriors,
  loadInventoryPriors,
  type RawPriorsFile,
  type RawRange,
  validatePriorsFile,
} from "../src/inventory-priors";

const ITEM_CATEGORIES = [
  "furniture",
  "appliance",
  "electronics",
  "boxes",
  "decor",
  "kitchenware",
  "books",
  "clothing",
  "outdoor",
  "fitness",
  "tools",
  "other",
] as const;

function rawFixture(overrides: Partial<RawPriorsFile> = {}): RawPriorsFile {
  const categories: Record<string, RawRange> = {};
  for (const category of ITEM_CATEGORIES) {
    categories[category] = { volumeCuFt: [1, 2], weightLb: [1, 2] };
  }
  return {
    items: { furniture: { sofa: { volumeCuFt: [30, 80], weightLb: [80, 300] } } },
    categories,
    ...overrides,
  };
}

describe("inventory-priors.json", () => {
  it("loads without throwing, and the cached export matches a fresh load", () => {
    expect(() => loadInventoryPriors()).not.toThrow();
    expect(loadInventoryPriors()).toEqual(inventoryPriors);
  });

  it("has every ItemCategory covered in the categories fallback table", () => {
    for (const category of ITEM_CATEGORIES) {
      expect(inventoryPriors.categories).toHaveProperty(category);
    }
  });

  it("matches the brief's own worked examples", () => {
    expect(inventoryPriors.items.furniture?.sofa).toEqual({
      volumeCuFt: [30, 80],
      weightLb: [80, 300],
    });
    expect(inventoryPriors.items.boxes?.["box medium"]).toEqual({
      volumeCuFt: [2, 4],
      weightLb: [10, 50],
    });
  });

  it("every item category key is a real ItemCategory, and every item is nested under its real category", () => {
    for (const category of Object.keys(inventoryPriors.items)) {
      expect(ITEM_CATEGORIES).toContain(category);
    }
    // The brief's box-size keywords live under "boxes", not any other category (correctness
    // review 8: "the prior item lookup is restricted to the item's own category").
    expect(inventoryPriors.items.furniture).not.toHaveProperty("box medium");
    expect(inventoryPriors.items.boxes).not.toHaveProperty("sofa");
  });

  it("every item and category range has low <= high for both volume and weight", () => {
    const itemRanges = Object.values(inventoryPriors.items).flatMap((keywords) =>
      Object.values(keywords ?? {}),
    );
    const allRanges = [...itemRanges, ...Object.values(inventoryPriors.categories)];
    expect(allRanges.length).toBeGreaterThan(0);
    for (const range of allRanges) {
      expect(range.volumeCuFt[0]).toBeLessThanOrEqual(range.volumeCuFt[1]);
      expect(range.weightLb[0]).toBeLessThanOrEqual(range.weightLb[1]);
    }
  });
});

describe("validatePriorsFile", () => {
  it("accepts a well-formed table", () => {
    expect(() => validatePriorsFile(rawFixture())).not.toThrow();
  });

  it("accepts a category with no item-level entries at all (an empty object)", () => {
    expect(() => validatePriorsFile(rawFixture({ items: { decor: {} } }))).not.toThrow();
  });

  it("rejects a table missing a categories entry for a declared ItemCategory", () => {
    const raw = rawFixture();
    const { furniture: _furniture, ...withoutFurniture } = raw.categories;
    expect(() => validatePriorsFile({ ...raw, categories: withoutFurniture })).toThrow(
      /missing a "categories" entry for "furniture"/,
    );
  });

  it("rejects an inverted volume range on an item entry", () => {
    const raw = rawFixture({
      items: { furniture: { sofa: { volumeCuFt: [80, 30], weightLb: [80, 300] } } },
    });
    expect(() => validatePriorsFile(raw)).toThrow(/"furniture.sofa".volumeCuFt is not low <= high/);
  });

  it("rejects an inverted weight range on a category entry", () => {
    const raw = rawFixture();
    const brokenRange: RawRange = { volumeCuFt: [1, 2], weightLb: [50, 10] };
    const broken = { ...raw, categories: { ...raw.categories, boxes: brokenRange } };
    expect(() => validatePriorsFile(broken)).toThrow(/"boxes".weightLb is not low <= high/);
  });
});
