// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysisInventoryCount.schema.json

import type { ItemCategory } from "./ItemCategory";

/** One household inventory concept (a synonym group's canonical member, e.g. 'sofa') compared against the quote's listed inventory - used for both the matched and the missing side of a QuoteAnalysisInventoryComparison (docs/briefs/phase-1d-diff-and-risk.md deliverable 2). Mirrors HomerDomain's own MatchedInventoryItem/MissingInventoryItem, which share this same shape. */
export interface QuoteAnalysisInventoryCount {
  /** The household's own label for this concept (for example "Sofa"). */
  label: string;
  /** The item's broad category. */
  category: ItemCategory;
  /** How many of this concept the household has. */
  householdQuantity: number;
  /** How many of this concept the quote lists. Less than householdQuantity for a missing entry (zero when the quote doesn't list it at all); greater than or equal to householdQuantity for a matched entry. */
  quotedQuantity: number;
}
