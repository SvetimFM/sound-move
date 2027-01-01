// GENERATED FILE - do not edit.
// Source: schemas/ai/SourcedQuoteType.schema.json

import type { QuoteType } from "./QuoteType";
import type { Span } from "./Span";

/** A quote-type conclusion, paired with where it was found. Every "Sourced*" type in schemas/ai/ shares this shape - `value` plus `span` - so the app can render any extracted fact as tap-to-source the same way. `span` is null when `value` is "unknown", or when the model could not point to a specific supporting quote. */
export interface SourcedQuoteType {
  /** How the quote's price is committed. */
  value: QuoteType;
  /** Where this conclusion is supported in the source document. Null when no specific supporting quote is available. */
  span: Span | null;
}
