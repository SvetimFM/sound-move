// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysisInventoryComparison.schema.json

import type { QuoteAnalysisExtraItem } from "./QuoteAnalysisExtraItem";
import type { QuoteAnalysisInventoryCount } from "./QuoteAnalysisInventoryCount";

/** The household's inventory matched against a quote's listed inventory (docs/briefs/phase-1d-diff-and-risk.md deliverable 2: 'match_inventory'). Mirrors HomerDomain's own InventoryMatchResult/BoxCountComparison. Present on a QuoteAnalysis only once the household has items to compare against; null means 'no inventory yet' (the UI then says 'Scan your home to compare'). */
export interface QuoteAnalysisInventoryComparison {
  /** Household concepts the quote covers (quotedQuantity >= householdQuantity). */
  matched: (QuoteAnalysisInventoryCount)[];
  /** Household concepts the quote doesn't fully cover: entirely absent or short by count. */
  missing: (QuoteAnalysisInventoryCount)[];
  /** Concepts the quote lists that no household item matches. */
  extra: (QuoteAnalysisExtraItem)[];
  /** How many boxes the quote lists. */
  quotedBoxCount: number;
  /** How many boxes the household's own box-category items estimate, for comparison (for example '18 boxes quoted, ~34 estimated'). */
  estimatedBoxCount: number;
}
