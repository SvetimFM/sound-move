// GENERATED FILE - do not edit.
// Source: schemas/ai/SourcedDateWindow.schema.json

import type { DateWindow } from "./DateWindow";
import type { Span } from "./Span";

/** A date window (for example a quote's pickup or delivery window) extracted from a document, paired with where it was found. Every "Sourced*" type in schemas/ai/ shares this shape - `value` plus `span` - so the app can render any extracted fact as tap-to-source the same way. `span` is null when the model could not point to a specific supporting quote. */
export interface SourcedDateWindow {
  /** The date window. */
  value: DateWindow;
  /** Where this date window was found in the source document. Null when no specific supporting quote is available. */
  span: Span | null;
}
