// GENERATED FILE - do not edit.
// Source: schemas/ai/SourcedNumber.schema.json

import type { Span } from "./Span";

/** A numeric fact extracted from a document (for example an estimated weight or volume - the referencing field's own name and description say which unit), paired with where it was found. Every "Sourced*" type in schemas/ai/ shares this shape - `value` plus `span` - so the app can render any extracted fact as tap-to-source the same way. `span` is null when the model could not point to a specific quote for this value; a null span is reported as unverified rather than failing extraction. */
export interface SourcedNumber {
  /** The extracted numeric magnitude, in the unit named by the field that references this type. */
  value: number;
  /** Where this value was found in the source document. Null when no specific supporting quote is available. */
  span: Span | null;
}
