// GENERATED FILE - do not edit.
// Source: schemas/ai/QuoteLineItem.schema.json

import type { Money } from "./Money";
import type { Span } from "./Span";

/** One priced line on a moving quote (for example a base transportation charge, a packing fee, or an accessorial charge such as a stair carry - docs/glossary.md, US moving terms: Accessorial charges). `span` should cover the line as it appears in the document, including both its description and its amount when they appear together. */
export interface QuoteLineItem {
  /** A short label for this charge, as written or lightly cleaned up from the document (for example "Fuel surcharge" or "Stair carry - 2 flights"). */
  description: string;
  /** This line's charge. */
  amount: Money;
  /** Where this line was found in the source document. Null when no specific supporting quote is available. */
  span: Span | null;
}
