// GENERATED FILE - do not edit.
// Source: schemas/ai/SourcedMoney.schema.json

import type { Money } from "./Money";
import type { Span } from "./Span";

/** A monetary fact extracted from a document, paired with where it was found. Every "Sourced*" type in schemas/ai/ shares this shape - `value` plus `span` - so the app can render any extracted fact as tap-to-source the same way. `span` is null when the model could not point to a specific quote for this value; a null span is reported as unverified rather than failing extraction. */
export interface SourcedMoney {
  /** The extracted amount. */
  value: Money;
  /** Where this amount was found in the source document. Null when no specific supporting quote is available. */
  span: Span | null;
}
