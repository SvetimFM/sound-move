// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysisCheckNote.schema.json

import type { QuoteAnalysisRiskRule } from "./QuoteAnalysisRiskRule";

/** A risk rule that would fire or clear if a fact were verified, but can't yet because the fact hasn't been re-checked against its source on device (docs/briefs/phase-1d-diff-and-risk.md: an unverified fact can't trigger or clear a flag; instead it adds a 'check this' note). Mirrors HomerDomain's own QuoteRiskCheckNote. */
export interface QuoteAnalysisCheckNote {
  /** Which risk rule this note is about. */
  rule: QuoteAnalysisRiskRule;
  /** Every unverified fact path behind this note (for example both "deposit" and "total" when both are unverified). */
  factPaths: (string)[];
  /** Plain-language text explaining what still needs confirming before this rule can decide. */
  note: string;
}
