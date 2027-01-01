import { describe, expect, it } from "vitest";
import {
  formatPackingHints,
  loadPackingHints,
  type PackingHintsTable,
  packingHints,
  validatePackingHintsFile,
} from "../src/packing-hints";

function tableFixture(overrides: Partial<PackingHintsTable> = {}): PackingHintsTable {
  return {
    hazardCategories: [{ category: "Flammables", examples: ["gasoline"], source: "FMCSA" }],
    commonPackingPractices: [
      { text: "Wrap fragile items individually.", source: "Common practice" },
    ],
    ...overrides,
  };
}

describe("packing-hints.json", () => {
  it("loads without throwing, and the cached export matches a fresh load", () => {
    expect(() => loadPackingHints()).not.toThrow();
    expect(loadPackingHints()).toEqual(packingHints);
  });

  it("has at least one hazard category and one common practice hint", () => {
    expect(packingHints.hazardCategories.length).toBeGreaterThan(0);
    expect(packingHints.commonPackingPractices.length).toBeGreaterThan(0);
  });

  it("every hazard category and practice hint carries a non-empty source", () => {
    for (const hazard of packingHints.hazardCategories) {
      expect(hazard.source.trim().length).toBeGreaterThan(0);
      expect(hazard.examples.length).toBeGreaterThan(0);
    }
    for (const practice of packingHints.commonPackingPractices) {
      expect(practice.source.trim().length).toBeGreaterThan(0);
    }
  });
});

describe("validatePackingHintsFile", () => {
  it("accepts a well-formed table", () => {
    expect(() => validatePackingHintsFile(tableFixture())).not.toThrow();
  });

  it("rejects a hazard category missing a source", () => {
    const table = tableFixture({
      hazardCategories: [{ category: "Flammables", examples: ["gasoline"], source: "" }],
    });
    expect(() => validatePackingHintsFile(table)).toThrow(/missing a source/);
  });

  it("rejects a hazard category with no examples", () => {
    const table = tableFixture({
      hazardCategories: [{ category: "Flammables", examples: [], source: "FMCSA" }],
    });
    expect(() => validatePackingHintsFile(table)).toThrow(/no examples/);
  });

  it("rejects a practice hint missing a source", () => {
    const table = tableFixture({
      commonPackingPractices: [{ text: "Wrap fragile items.", source: "" }],
    });
    expect(() => validatePackingHintsFile(table)).toThrow(/missing a source/);
  });
});

describe("formatPackingHints", () => {
  it("includes every hazard category, its examples and its source", () => {
    const text = formatPackingHints(tableFixture());
    expect(text).toContain("Flammables");
    expect(text).toContain("gasoline");
    expect(text).toContain("[source: FMCSA]");
  });

  it("includes every common practice hint and its source", () => {
    const text = formatPackingHints(tableFixture());
    expect(text).toContain("Wrap fragile items individually.");
    expect(text).toContain("[source: Common practice]");
  });

  it("tells the model never to suggest packing a hazardous item", () => {
    const text = formatPackingHints(tableFixture());
    expect(text).toMatch(/never suggest/i);
  });
});
