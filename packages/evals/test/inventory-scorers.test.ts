import type { InventoryCandidateItem, InventoryCandidates } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import type { InventoryExpectedItem, InventoryFromCaptureExpected } from "../src/inventory-scorers";
import { matchInventoryItems, scoreInventoryFromCapture } from "../src/inventory-scorers";

function predictedItem(overrides: Partial<InventoryCandidateItem> = {}): InventoryCandidateItem {
  return {
    label: "Blue sofa",
    category: "furniture",
    quantity: 1,
    quantityIsEstimate: false,
    volume: { lowCuFt: 30, highCuFt: 45, confidence: 0.6, method: "category_prior" },
    weight: { lowLb: 100, highLb: 180, confidence: 0.6, method: "category_prior" },
    dimensionRange: null,
    seenInImageIndex: 0,
    boundingBox: null,
    fragile: false,
    disassemblyNotes: null,
    confidence: 0.8,
    ...overrides,
  };
}

function expectedItem(overrides: Partial<InventoryExpectedItem> = {}): InventoryExpectedItem {
  return { label: "Sofa", category: "furniture", quantity: 1, volumeCuFt: 38, ...overrides };
}

describe("matchInventoryItems", () => {
  it("matches a predicted item to an expected item of the same category with a fuzzy label match", () => {
    const result = matchInventoryItems([predictedItem()], [expectedItem()]);
    expect(result.matched).toHaveLength(1);
    expect(result.unmatchedExpectedCount).toBe(0);
    expect(result.unmatchedPredictedCount).toBe(0);
  });

  it("does not match across categories, even with identical labels", () => {
    const result = matchInventoryItems(
      [predictedItem({ label: "Box", category: "boxes" })],
      [expectedItem({ label: "Box", category: "other" })],
    );
    expect(result.matched).toHaveLength(0);
    expect(result.unmatchedExpectedCount).toBe(1);
    expect(result.unmatchedPredictedCount).toBe(1);
  });

  it("never matches one predicted item to two expected items", () => {
    const result = matchInventoryItems(
      [predictedItem({ label: "Sofa" })],
      [expectedItem({ label: "Sofa" }), expectedItem({ label: "Sofa" })],
    );
    expect(result.matched).toHaveLength(1);
    expect(result.unmatchedExpectedCount).toBe(1);
  });

  it("reports unmatched counts for extra predicted or expected items", () => {
    const result = matchInventoryItems(
      [
        predictedItem({ label: "Sofa" }),
        predictedItem({ label: "Dresser", category: "furniture" }),
      ],
      [expectedItem({ label: "Sofa" })],
    );
    expect(result.matched).toHaveLength(1);
    expect(result.unmatchedExpectedCount).toBe(0);
    expect(result.unmatchedPredictedCount).toBe(1);
  });

  // Correctness review 9 - the exact repro: predicted ["Box medium", "Box small"] vs expected
  // ["Box", "Box medium"] must both match. A single fuzzy pass in `expectedItems` order lets
  // "Box" greedily claim "Box medium" (a fuzzy match) before expected "Box medium" gets a turn,
  // leaving it unable to match the remaining "Box small" (not a fuzzy match for "Box medium").
  // Matching exact normalized labels first - "Box medium" to "Box medium" - before any fuzzy
  // matching fixes this.
  it("matches both items for predicted ['Box medium', 'Box small'] vs expected ['Box', 'Box medium']", () => {
    const result = matchInventoryItems(
      [
        predictedItem({ label: "Box medium", category: "boxes" }),
        predictedItem({ label: "Box small", category: "boxes" }),
      ],
      [
        expectedItem({ label: "Box", category: "boxes" }),
        expectedItem({ label: "Box medium", category: "boxes" }),
      ],
    );
    expect(result.matched).toHaveLength(2);
    expect(result.unmatchedExpectedCount).toBe(0);
    expect(result.unmatchedPredictedCount).toBe(0);
    // The exact match is the one that pairs "Box medium" with "Box medium", not the fuzzy "Box".
    const exactPair = result.matched.find((pair) => pair.expected.label === "Box medium");
    expect(exactPair?.predicted.label).toBe("Box medium");
  });
});

describe("scoreInventoryFromCapture", () => {
  it("scores a perfect match as 1 across every metric", () => {
    const output: InventoryCandidates = { items: [predictedItem()], roomNotes: null };
    const expected: InventoryFromCaptureExpected = {
      items: [expectedItem()],
      roomTotalVolumeCuFt: 38,
    };
    const scores = scoreInventoryFromCapture(output, expected);
    expect(scores).toEqual({
      itemRecall: 1,
      itemPrecision: 1,
      quantityAccuracy: 1,
      volumeRangeCoverage: 1,
      roomTotalCovered: true,
    });
  });

  it("scores recall and precision as 1 when both sides are empty", () => {
    const output: InventoryCandidates = { items: [], roomNotes: null };
    const expected: InventoryFromCaptureExpected = { items: [], roomTotalVolumeCuFt: 0 };
    const scores = scoreInventoryFromCapture(output, expected);
    expect(scores.itemRecall).toBe(1);
    expect(scores.itemPrecision).toBe(1);
  });

  it("scores recall at 0.5 when only one of two expected items is found", () => {
    const output: InventoryCandidates = {
      items: [predictedItem({ label: "Sofa" })],
      roomNotes: null,
    };
    const expected: InventoryFromCaptureExpected = {
      items: [
        expectedItem({ label: "Sofa" }),
        expectedItem({ label: "Dresser", category: "furniture" }),
      ],
      roomTotalVolumeCuFt: 38,
    };
    expect(scoreInventoryFromCapture(output, expected).itemRecall).toBe(0.5);
  });

  it("scores precision at 0.5 when the model over-predicts", () => {
    const output: InventoryCandidates = {
      items: [
        predictedItem({ label: "Sofa" }),
        predictedItem({ label: "Made-up item", category: "other" }),
      ],
      roomNotes: null,
    };
    const expected: InventoryFromCaptureExpected = {
      items: [expectedItem({ label: "Sofa" })],
      roomTotalVolumeCuFt: 38,
    };
    expect(scoreInventoryFromCapture(output, expected).itemPrecision).toBe(0.5);
  });

  it("flags a quantity mismatch on a matched pair", () => {
    const output: InventoryCandidates = {
      items: [predictedItem({ quantity: 2 })],
      roomNotes: null,
    };
    const expected: InventoryFromCaptureExpected = {
      items: [expectedItem({ quantity: 1 })],
      roomTotalVolumeCuFt: 38,
    };
    expect(scoreInventoryFromCapture(output, expected).quantityAccuracy).toBe(0);
  });

  it("flags a true volume outside the predicted range", () => {
    const output: InventoryCandidates = { items: [predictedItem()], roomNotes: null }; // 30-45
    const expected: InventoryFromCaptureExpected = {
      items: [expectedItem({ volumeCuFt: 100 })], // well outside 30-45
      roomTotalVolumeCuFt: 100,
    };
    expect(scoreInventoryFromCapture(output, expected).volumeRangeCoverage).toBe(0);
  });

  it("checks room-total coverage against the sum of every predicted item, matched or not", () => {
    const output: InventoryCandidates = {
      items: [
        predictedItem({ label: "Sofa" }),
        predictedItem({ label: "Unmatched decor", category: "decor" }),
      ],
      roomNotes: null,
    };
    const expected: InventoryFromCaptureExpected = {
      items: [expectedItem({ label: "Sofa" })], // only one item hand-itemized
      roomTotalVolumeCuFt: 50, // within the *combined* 60-90 range of both predicted items... see below
    };
    // Both predicted items use the default 30-45 volume range, so the combined range is 60-90.
    expect(scoreInventoryFromCapture(output, expected).roomTotalCovered).toBe(false);
    const coveredExpected: InventoryFromCaptureExpected = { ...expected, roomTotalVolumeCuFt: 70 };
    expect(scoreInventoryFromCapture(output, coveredExpected).roomTotalCovered).toBe(true);
  });
});
