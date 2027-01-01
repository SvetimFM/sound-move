// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysisExtraItem.schema.json

/** A concept the quote lists that no household item matches (docs/briefs/phase-1d-diff-and-risk.md deliverable 2: 'extra on the quote'). Mirrors HomerDomain's own ExtraQuoteItem. */
export interface QuoteAnalysisExtraItem {
  /** The quote's own text for this item. */
  description: string;
  /** How many the quote lists. */
  quantity: number;
}
