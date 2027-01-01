// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteAnalysisCostRange.schema.json

import type { Money } from "./Money";

/** A realistic cost estimate as a range, never a point value (docs/briefs/phase-1d-diff-and-risk.md deliverable 4: 'Never show it as a single number'). Mirrors HomerDomain's own QuoteCostRange. `method` is shown next to the range so the user always knows how it was produced. */
export interface QuoteAnalysisCostRange {
  /** The low end of the realistic range. */
  low: Money;
  /** The high end of the realistic range. */
  high: Money;
  /** How confident this v0, rule-based method is in the range it produced, from 0 to 1. */
  confidence: number;
  /** A short label for how the range was produced (for example "binding_plus_10pct" or "nonbinding_volume_ratio") - the method text always shown next to the range. */
  method: string;
}
