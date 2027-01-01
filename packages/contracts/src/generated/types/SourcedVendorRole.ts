// GENERATED FILE - do not edit.
// Source: schemas/ai/SourcedVendorRole.schema.json

import type { Span } from "./Span";
import type { VendorRole } from "./VendorRole";

/** A vendor role conclusion, paired with where it was found. Every "Sourced*" type in schemas/ai/ shares this shape - `value` plus `span` - so the app can render any extracted fact as tap-to-source the same way. `span` is null when `value` is "unknown", or when the model could not point to a specific supporting quote. */
export interface SourcedVendorRole {
  /** The vendor's role. */
  value: VendorRole;
  /** Where this conclusion is supported in the source document. Null when no specific supporting quote is available. */
  span: Span | null;
}
