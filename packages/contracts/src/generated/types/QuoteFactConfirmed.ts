// GENERATED FILE - do not edit.
// Source: schemas/events/QuoteFactConfirmed.schema.json

/** The user confirmed an unverified quote fact's model-suggested value as-is, as part of reviewing a document's extracted quote (docs/architecture/domain-model.md, 'Proposals and the commit policy': needs_review -> the user accepts, edits or rejects -> events with actor = user). `value` is the same text the model suggested; provenance on this event's envelope carries both the user's action and the model's original suggestion. */
export interface QuoteFactConfirmed {
  /** Discriminator; always "quote.fact_confirmed". */
  type: "quote.fact_confirmed";
  /** The document whose quote this fact belongs to. */
  documentId: string;
  /** Which fact this is, as a short dotted/bracketed path matching FactSpanCheck.factPath (for example "vendor.name" or "total"). */
  factPath: string;
  /** The confirmed value, as display text (for example "$4,020.00" or "June 17, 2027"). */
  value: string;
}
