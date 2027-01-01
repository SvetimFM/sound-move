// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysis.schema.json

import type { QuoteAnalysisCheckNote } from "./QuoteAnalysisCheckNote";
import type { QuoteAnalysisCostRange } from "./QuoteAnalysisCostRange";
import type { QuoteAnalysisFlag } from "./QuoteAnalysisFlag";
import type { QuoteAnalysisInventoryComparison } from "./QuoteAnalysisInventoryComparison";

/** A quote's full analysis against the household's own inventory, the risk rules and the realistic cost range (docs/briefs/phase-1d-diff-and-risk.md), committed as a quote.analyzed event's payload. Deterministic and idempotent to recompute: the same quote, items and vendor registration always produce the same QuoteAnalysis, so the app only ever commits a new quote.analyzed when this value actually differs from the last one. */
export interface QuoteAnalysis {
  /** The household's items matched against the quote's listed inventory. Null when the household has no items yet ('no inventory yet' - the UI says 'Scan your home to compare'). */
  inventoryComparison: QuoteAnalysisInventoryComparison | null;
  /** Every risk rule that fired, ranked in the risk-rule table's own order. */
  flags: (QuoteAnalysisFlag)[];
  /** Every risk rule that couldn't yet decide because a fact it needs hasn't verified. */
  checkNotes: (QuoteAnalysisCheckNote)[];
  /** The realistic cost range next to the quoted total. Null when the quote states no total at all - there is nothing to range yet. */
  costRange: QuoteAnalysisCostRange | null;
}
