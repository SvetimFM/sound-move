// GENERATED FILE - do not edit.
// Source: schemas/ai/QuoteVendor.schema.json

import type { SourcedText } from "./SourcedText";
import type { SourcedVendorRole } from "./SourcedVendorRole";

/** The moving company that issued a quote: its name and regulatory identifiers (docs/glossary.md, US moving terms: USDOT number, MC number), and whether it is the carrier or a broker. Leave `name`, `usdot` or `mcNumber` null when the document does not state them - do not guess or invent an identifier. */
export interface QuoteVendor {
  /** The vendor's company name. Null when the document does not state it. */
  name: SourcedText | null;
  /** The vendor's USDOT number, as printed (digits only or with any punctuation the document uses). Null when the document does not state one. */
  usdot: SourcedText | null;
  /** The vendor's MC (motor carrier operating authority) number, as printed. Null when the document does not state one. */
  mcNumber: SourcedText | null;
  /** Whether this vendor is the carrier that will move the goods or a broker arranging the move. */
  role: SourcedVendorRole;
}
