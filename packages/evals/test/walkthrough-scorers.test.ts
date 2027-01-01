import { describe, expect, it } from "vitest";
import { matchWalkthroughItems } from "../src/walkthrough-scorers";

describe("matchWalkthroughItems", () => {
  it("matches an exact label and category", () => {
    const result = matchWalkthroughItems(
      [{ label: "Blue sofa", category: "furniture" }],
      [{ label: "Blue sofa", category: "furniture", quantity: 1 }],
    );
    expect(result).toEqual({
      matchedCount: 1,
      unmatchedExpectedCount: 0,
      unmatchedPredictedCount: 0,
    });
  });

  it("matches fuzzily when a word-token subset matches within the same category", () => {
    const result = matchWalkthroughItems(
      [{ label: "Sofa", category: "furniture" }],
      [{ label: "Blue sofa", category: "furniture", quantity: 1 }],
    );
    expect(result.matchedCount).toBe(1);
  });

  it("never matches across categories, even with an identical label", () => {
    const result = matchWalkthroughItems(
      [{ label: "Boxes", category: "boxes" }],
      [{ label: "Boxes", category: "other", quantity: 1 }],
    );
    expect(result.matchedCount).toBe(0);
  });

  it("resolves exact matches before fuzzy ones, so an earlier item can't greedily steal a later item's exact match", () => {
    // correctness review 9 (inventory-scorers.ts's matchInventoryItems): predicted ["Box medium",
    // "Box small"], expected ["Box", "Box medium"] - a naive single fuzzy pass lets "Box" claim
    // "Box medium" before expected "Box medium" gets a turn.
    const result = matchWalkthroughItems(
      [
        { label: "Box medium", category: "boxes" },
        { label: "Box small", category: "boxes" },
      ],
      [
        { label: "Box", category: "boxes", quantity: 1 },
        { label: "Box medium", category: "boxes", quantity: 1 },
      ],
    );
    expect(result.matchedCount).toBe(2);
  });

  it("counts unmatched items on both sides", () => {
    const result = matchWalkthroughItems(
      [{ label: "Lamp", category: "decor" }],
      [{ label: "Blue sofa", category: "furniture", quantity: 1 }],
    );
    expect(result).toEqual({
      matchedCount: 0,
      unmatchedExpectedCount: 1,
      unmatchedPredictedCount: 1,
    });
  });

  it("handles empty predicted and expected lists", () => {
    expect(matchWalkthroughItems([], [])).toEqual({
      matchedCount: 0,
      unmatchedExpectedCount: 0,
      unmatchedPredictedCount: 0,
    });
  });

  it("never double-counts one predicted item against two expected ones", () => {
    const result = matchWalkthroughItems(
      [{ label: "Sofa", category: "furniture" }],
      [
        { label: "Sofa", category: "furniture", quantity: 1 },
        { label: "Sofa", category: "furniture", quantity: 1 },
      ],
    );
    expect(result.matchedCount).toBe(1);
    expect(result.unmatchedExpectedCount).toBe(1);
  });
});
