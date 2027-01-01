// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysisFlag.schema.json

import type { QuoteAnalysisFlagSeverity } from "./QuoteAnalysisFlagSeverity";
import type { QuoteAnalysisRiskRule } from "./QuoteAnalysisRiskRule";

/** One risk flag committed as part of a QuoteAnalysis (docs/briefs/phase-1d-diff-and-risk.md deliverable 3): a severity, a plain-language explanation that assists rather than accuses, and which facts it rests on. Mirrors HomerDomain's own QuoteRiskFlag/QuoteRiskSource, flattened to a serializable shape: `sourceFactPaths` holds a quote fact path (for example "vendor.role") when the flag rests on one or more quote facts, a "vendorRegistration." - prefixed field name when it rests on the FMCSA registration, and is empty when it rests on the household/quote inventory comparison as a whole (there is no single fact to point to). */
export interface QuoteAnalysisFlag {
  /** Which risk rule produced this flag. */
  rule: QuoteAnalysisRiskRule;
  /** How urgently this flag needs the user's attention. `critical` is most urgent. */
  severity: QuoteAnalysisFlagSeverity;
  /** Plain-language text shown to the user: what this means and why it matters, never an accusation. */
  explanation: string;
  /** The fact path(s) this flag rests on, for "tap to source": a quote fact path, a "vendorRegistration."-prefixed field name, or empty for the inventory comparison as a whole. */
  sourceFactPaths: (string)[];
}
