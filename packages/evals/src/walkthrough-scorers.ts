/**
 * The item-matching half of walkthrough_step's scoring (docs/briefs/core-1-guided-walkthrough.md,
 * "Metrics": "recall and precision of items at session end"). Mirrors
 * inventory-scorers.ts's `matchInventoryItems` - same two-pass (exact label match first, then
 * fuzzy) greedy pairing, for the same reason (order-independence) - adapted to a session's final
 * known-item set (label/category only; there is no single candidate "volume" or "quantity" range
 * to score a whole session against, unlike one inventory_from_capture call's own items).
 */
import { fuzzyLabelMatch, normalizeLabel } from "@homer/ai";
import type { ItemCategory } from "@homer/contracts";
import type { WalkthroughExpectedItem } from "./walkthrough-corpus";

export interface WalkthroughKnownItemLike {
  readonly label: string;
  readonly category: ItemCategory;
}

export interface WalkthroughMatchResult {
  readonly matchedCount: number;
  readonly unmatchedExpectedCount: number;
  readonly unmatchedPredictedCount: number;
}

/** Greedily pairs each expected item with at most one predicted item of the same category whose
 * label matches - exact normalized match first, across every expected item, then fuzzy matching
 * on whatever is left (correctness review 9's fix for inventory-scorers.ts's own matcher:
 * resolving exact matches first avoids a fuzzy match on an earlier item greedily claiming a
 * predicted item that would otherwise have matched a *later* item exactly). */
export function matchWalkthroughItems(
  predicted: readonly WalkthroughKnownItemLike[],
  expected: readonly WalkthroughExpectedItem[],
): WalkthroughMatchResult {
  const usedPredictedIndexes = new Set<number>();
  const matchedExpectedIndexes = new Set<number>();

  const tryMatch = (
    expectedItem: WalkthroughExpectedItem,
    expectedIndex: number,
    isMatch: (candidate: WalkthroughKnownItemLike) => boolean,
  ): void => {
    if (matchedExpectedIndexes.has(expectedIndex)) return;
    const predictedIndex = predicted.findIndex(
      (candidate, index) =>
        !usedPredictedIndexes.has(index) &&
        candidate.category === expectedItem.category &&
        isMatch(candidate),
    );
    if (predictedIndex === -1) return;
    usedPredictedIndexes.add(predictedIndex);
    matchedExpectedIndexes.add(expectedIndex);
  };

  expected.forEach((expectedItem, index) => {
    tryMatch(
      expectedItem,
      index,
      (candidate) => normalizeLabel(candidate.label) === normalizeLabel(expectedItem.label),
    );
  });
  expected.forEach((expectedItem, index) => {
    tryMatch(expectedItem, index, (candidate) =>
      fuzzyLabelMatch(candidate.label, expectedItem.label),
    );
  });

  return {
    matchedCount: matchedExpectedIndexes.size,
    unmatchedExpectedCount: expected.length - matchedExpectedIndexes.size,
    unmatchedPredictedCount: predicted.length - matchedExpectedIndexes.size,
  };
}
