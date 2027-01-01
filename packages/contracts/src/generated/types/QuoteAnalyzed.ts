// GENERATED FILE - do not edit.
// Source: schemas/events/QuoteAnalyzed.schema.json

import type { QuoteAnalysis } from "./QuoteAnalysis";

/** A quote's analysis against the household's own inventory, the risk rules and the realistic cost range (docs/briefs/phase-1d-diff-and-risk.md; docs/briefs/phase-1d-wiring.md deliverable 2). Recomputed whenever a quote is committed or corrected, items change, or a vendor is verified - but committed only when the result differs from the last one (deterministic and idempotent), so this event never fires on every recompute. Lives on the quote's own document stream, like quote.extracted. */
export interface QuoteAnalyzed {
  /** Discriminator; always "quote.analyzed". */
  type: "quote.analyzed";
  /** The document whose quote this analysis is for. */
  documentId: string;
  /** The analysis itself. */
  analysis: QuoteAnalysis;
}
