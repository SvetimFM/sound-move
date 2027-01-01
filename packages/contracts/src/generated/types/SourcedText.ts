// GENERATED FILE - do not edit.
// Source: schemas/ai/SourcedText.schema.json

import type { Span } from "./Span";

/** A short text fact extracted from a document, paired with where it was found. Every "Sourced*" type in schemas/ai/ shares this shape - `value` plus `span` - so the app can render any extracted fact as tap-to-source the same way. `span` is null when the model could not point to a specific quote for this value; a null span is reported as unverified rather than failing extraction. */
export interface SourcedText {
  /** The extracted text, exactly as it should be shown to the user (not necessarily the verbatim quote - for example a cleaned-up vendor name). */
  value: string;
  /** Where this value was found in the source document. Null when no specific supporting quote is available. */
  span: Span | null;
}
