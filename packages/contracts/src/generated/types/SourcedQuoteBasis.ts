// GENERATED FILE - do not edit.
// Source: schemas/ai/SourcedQuoteBasis.schema.json

import type { QuoteBasis } from "./QuoteBasis";
import type { Span } from "./Span";

/** A quote-basis conclusion, paired with where it was found. Every "Sourced*" type in schemas/ai/ shares this shape - `value` plus `span` - so the app can render any extracted fact as tap-to-source the same way. `span` is null when `value` is "unknown", or when the model could not point to a specific supporting quote. */
export interface SourcedQuoteBasis {
  /** What the quote's total is primarily calculated on. */
  value: QuoteBasis;
  /** Where this conclusion is supported in the source document. Null when no specific supporting quote is available. */
  span: Span | null;
}
