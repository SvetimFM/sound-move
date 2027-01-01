import { describe, expect, it } from "vitest";
import {
  boxTypeHints,
  loadBoxTypeHints,
  type RawBoxTypeHint,
  type RawBoxTypeHintsFile,
  validateBoxTypeHintsFile,
} from "../src/box-type-hints";

const BOX_TYPES = ["small", "medium", "large", "wardrobe", "dish_pack"] as const;

function rawFixture(overrides: Record<string, RawBoxTypeHint> = {}): RawBoxTypeHintsFile {
  const hint: RawBoxTypeHint = { typicalCuFt: [1, 2], weightLimitLb: [10, 20], source: "test" };
  const base: RawBoxTypeHintsFile = {};
  for (const boxType of BOX_TYPES) base[boxType] = hint;
  return { ...base, ...overrides };
}

describe("box-type-hints.json", () => {
  it("loads without throwing, and the cached export matches a fresh load", () => {
    expect(() => loadBoxTypeHints()).not.toThrow();
    expect(loadBoxTypeHints()).toEqual(boxTypeHints);
  });

  it("has every PlanBoxActionBoxType covered", () => {
    for (const boxType of BOX_TYPES) {
      expect(boxTypeHints).toHaveProperty(boxType);
    }
  });

  it("every entry has low <= high for both typicalCuFt and weightLimitLb, and a non-empty source", () => {
    for (const boxType of BOX_TYPES) {
      const hint = boxTypeHints[boxType];
      expect(hint.typicalCuFt[0]).toBeLessThanOrEqual(hint.typicalCuFt[1]);
      expect(hint.weightLimitLb[0]).toBeLessThanOrEqual(hint.weightLimitLb[1]);
      expect(hint.source.length).toBeGreaterThan(0);
    }
  });

  it("wardrobe's typical weight limit is higher than dish_pack's, matching the brief's own worked contrast", () => {
    expect(boxTypeHints.wardrobe.weightLimitLb[1]).toBeGreaterThan(
      boxTypeHints.dish_pack.weightLimitLb[1],
    );
  });
});

describe("validateBoxTypeHintsFile", () => {
  it("accepts a well-formed table", () => {
    expect(() => validateBoxTypeHintsFile(rawFixture())).not.toThrow();
  });

  it("rejects a table missing an entry for a declared box type", () => {
    const raw = rawFixture();
    const { wardrobe: _wardrobe, ...withoutWardrobe } = raw;
    expect(() => validateBoxTypeHintsFile(withoutWardrobe)).toThrow(
      /missing an entry for "wardrobe"/,
    );
  });

  it("rejects an inverted typicalCuFt range", () => {
    const raw = rawFixture({
      small: { typicalCuFt: [5, 1], weightLimitLb: [10, 20], source: "x" },
    });
    expect(() => validateBoxTypeHintsFile(raw)).toThrow(/"small".typicalCuFt is not low <= high/);
  });

  it("rejects an inverted weightLimitLb range", () => {
    const raw = rawFixture({
      medium: { typicalCuFt: [1, 2], weightLimitLb: [50, 10], source: "x" },
    });
    expect(() => validateBoxTypeHintsFile(raw)).toThrow(
      /"medium".weightLimitLb is not low <= high/,
    );
  });
});
