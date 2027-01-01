/**
 * Scorers for inventory_from_capture (docs/briefs/phase-1c-inventory-task.md, "Evals": "item
 * recall and precision, matched by category plus fuzzy label", "quantity accuracy",
 * "volume-range coverage: the true volume falls inside the predicted range", "room-total
 * coverage"). Cost and latency are accumulated the same way every other eval runner does
 * (packages/evals/src/run-eval.ts, extract-quote-eval.ts) - directly from each attempt, not a
 * "scorer" of their own.
 *
 * `InventoryFromCaptureExpected` deliberately names only what a human labeler can reasonably
 * assert about a room's photos: one `volumeCuFt` per item (a single real-world estimate, not a
 * range - the model's own range either contains it or doesn't) and one room total. It does not
 * re-state the full InventoryCandidateItem shape (fragile, dimensionRange, confidence, ...) for
 * the same reason extract_quote's Expected types don't re-state spans (scorers.ts's module
 * note): a hand-authored "expected" mostly restating the output shape tests nothing useful.
 */

import { fuzzyLabelMatch, normalizeLabel } from "@homer/ai";
import type { InventoryCandidateItem, InventoryCandidates, ItemCategory } from "@homer/contracts";

export interface InventoryExpectedItem {
  readonly label: string;
  readonly category: ItemCategory;
  readonly quantity: number;
  /** The labeler's own real-world estimate, in cubic feet, for this item's (or group's) whole
   * quantity - a point value, not a range (docs/briefs/phase-1c-inventory-task.md: "the true
   * volume falls inside the predicted range"). */
  readonly volumeCuFt: number;
}

export interface InventoryFromCaptureExpected {
  readonly items: readonly InventoryExpectedItem[];
  /** The labeler's own estimate for the room's total moving volume, in cubic feet - independent
   * of whatever `items` happens to itemize by hand (docs/briefs/phase-1c-inventory-task.md:
   * "room-total coverage"). */
  readonly roomTotalVolumeCuFt: number;
}

export interface MatchedInventoryPair {
  readonly expected: InventoryExpectedItem;
  readonly predicted: InventoryCandidateItem;
}

export interface InventoryMatchResult {
  readonly matched: readonly MatchedInventoryPair[];
  readonly unmatchedExpectedCount: number;
  readonly unmatchedPredictedCount: number;
}

/**
 * Greedily pairs each expected item with at most one predicted item of the same category whose
 * label matches (docs/briefs/phase-1c-inventory-task.md: "matched by category plus fuzzy
 * label"), so recall/precision never double-count one predicted item against two expected ones.
 * Pure, and exported on its own so a future scorer (or a test) can inspect exactly which pairs
 * matched without recomputing the match.
 *
 * Correctness review 9: runs in two passes - every *exact* normalized-label match (within the
 * same category) first, then fuzzy matching on whatever is left - rather than one fuzzy pass in
 * `expectedItems` order. A single fuzzy pass is order-dependent: given predicted ["Box medium",
 * "Box small"] and expected ["Box", "Box medium"], matching expected items in order lets "Box"
 * greedily claim "Box medium" (a fuzzy match - "box" is a token of "box medium") before expected
 * "Box medium" gets a turn, leaving it unable to fuzzy-match the remaining "Box small" and
 * reporting an unmatched item that should have matched. Resolving exact matches first - "Box
 * medium" to "Box medium" - before fuzzy matching anything (leaving "Box" to fuzzy-match the
 * remaining "Box small") fixes this without needing a full optimal-assignment search.
 */
export function matchInventoryItems(
  predictedItems: readonly InventoryCandidateItem[],
  expectedItems: readonly InventoryExpectedItem[],
): InventoryMatchResult {
  const usedPredictedIndexes = new Set<number>();
  const matchedExpectedIndexes = new Set<number>();
  const matched: MatchedInventoryPair[] = [];

  const tryMatch = (
    expected: InventoryExpectedItem,
    expectedIndex: number,
    isMatch: (candidate: InventoryCandidateItem) => boolean,
  ): void => {
    if (matchedExpectedIndexes.has(expectedIndex)) return;
    const predictedIndex = predictedItems.findIndex(
      (candidate, index) =>
        !usedPredictedIndexes.has(index) &&
        candidate.category === expected.category &&
        isMatch(candidate),
    );
    if (predictedIndex === -1) return;
    const predicted = predictedItems[predictedIndex];
    if (!predicted) return;
    usedPredictedIndexes.add(predictedIndex);
    matchedExpectedIndexes.add(expectedIndex);
    matched.push({ expected, predicted });
  };

  expectedItems.forEach((expected, index) => {
    tryMatch(
      expected,
      index,
      (candidate) => normalizeLabel(candidate.label) === normalizeLabel(expected.label),
    );
  });
  expectedItems.forEach((expected, index) => {
    tryMatch(expected, index, (candidate) => fuzzyLabelMatch(candidate.label, expected.label));
  });

  return {
    matched,
    unmatchedExpectedCount: expectedItems.length - matched.length,
    unmatchedPredictedCount: predictedItems.length - matched.length,
  };
}

export interface InventoryFromCaptureScores {
  /** Matched expected items / total expected items. 1 when the case expects no items at all. */
  readonly itemRecall: number;
  /** Matched predicted items / total predicted items. 1 when the model predicted no items at all. */
  readonly itemPrecision: number;
  /** Of the matched pairs, the fraction whose predicted quantity exactly equals the expected
   * quantity. 1 when nothing matched (vacuously - there is nothing to have gotten wrong). */
  readonly quantityAccuracy: number;
  /** Of the matched pairs, the fraction whose expected volumeCuFt falls inside the predicted
   * item's [lowCuFt, highCuFt]. 1 when nothing matched. */
  readonly volumeRangeCoverage: number;
  /** Whether the room's expected total volume falls inside the sum of every *predicted* item's
   * range (matched or not - a room-total check is about the whole predicted set, not just the
   * items a human happened to itemize by hand). */
  readonly roomTotalCovered: boolean;
}

function sumRange(
  items: readonly InventoryCandidateItem[],
  pick: (item: InventoryCandidateItem) => number,
): number {
  return items.reduce((sum, item) => sum + pick(item), 0);
}

export function scoreInventoryFromCapture(
  output: InventoryCandidates,
  expected: InventoryFromCaptureExpected,
): InventoryFromCaptureScores {
  const { matched } = matchInventoryItems(output.items, expected.items);

  const itemRecall = expected.items.length > 0 ? matched.length / expected.items.length : 1;
  const itemPrecision = output.items.length > 0 ? matched.length / output.items.length : 1;

  const quantityAccuracy =
    matched.length > 0
      ? matched.filter((pair) => pair.predicted.quantity === pair.expected.quantity).length /
        matched.length
      : 1;

  const volumeRangeCoverage =
    matched.length > 0
      ? matched.filter(
          (pair) =>
            pair.expected.volumeCuFt >= pair.predicted.volume.lowCuFt &&
            pair.expected.volumeCuFt <= pair.predicted.volume.highCuFt,
        ).length / matched.length
      : 1;

  const totalLowCuFt = sumRange(output.items, (item) => item.volume.lowCuFt);
  const totalHighCuFt = sumRange(output.items, (item) => item.volume.highCuFt);
  const roomTotalCovered =
    expected.roomTotalVolumeCuFt >= totalLowCuFt && expected.roomTotalVolumeCuFt <= totalHighCuFt;

  return { itemRecall, itemPrecision, quantityAccuracy, volumeRangeCoverage, roomTotalCovered };
}
