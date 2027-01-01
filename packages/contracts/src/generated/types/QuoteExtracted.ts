// GENERATED FILE - do not edit.
// Source: schemas/events/QuoteExtracted.schema.json

import type { QuoteExtraction } from "./QuoteExtraction";

/** The extract_quote task's output, after the app re-checked every fact's span against its own copy of the document text (docs/architecture/domain-model.md, 'Proposals and the commit policy'). Only verified facts are present: commit-policy v1 nulls out (or, for an array, drops) any optional money-, date-, number-, identifier- or text-bearing fact whose span did not re-verify on device. vendor.role, quoteType, basis and valuation are non-nullable in QuoteExtraction, so an unverified one is downgraded to its enum's `unknown` member instead - never left holding an ungrounded value, since quoteType in particular represents an obligation ('nothing that changes money, dates, obligations, custody or claims auto-commits without a verified span'). A fact that did not verify (including a categorical one downgraded to `unknown`) becomes a review item instead (surfaced from the move's Proposal, not this event) until the user confirms or corrects it, at which point a `quote.fact_confirmed`/`quote.fact_corrected` event adds it. At most one of these is ever committed per document - a later correction is a `quote.fact_corrected`, not a second QuoteExtracted. */
export interface QuoteExtracted {
  /** Discriminator; always "quote.extracted". */
  type: "quote.extracted";
  /** The document this quote was extracted from. One document has at most one quote, so this doubles as the quote's own identity - there is no separate quoteId. */
  documentId: string;
  /** The quote's terms, with every unverified optional fact null and every unverified array entry removed. */
  extraction: QuoteExtraction;
}
