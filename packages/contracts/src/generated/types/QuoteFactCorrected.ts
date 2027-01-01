// GENERATED FILE - do not edit.
// Source: schemas/events/QuoteFactCorrected.schema.json

/** The user corrected a quote fact to a different value than the model suggested, as part of reviewing a document's extracted quote (docs/architecture/domain-model.md, 'Proposals and the commit policy'). `previousValue` keeps what the model said next to what the user says is true - domain-model.md: 'the most valuable eval data we will get, used only with consent.' */
export interface QuoteFactCorrected {
  /** Discriminator; always "quote.fact_corrected". */
  type: "quote.fact_corrected";
  /** The document whose quote this fact belongs to. */
  documentId: string;
  /** Which fact this is, as a short dotted/bracketed path matching FactSpanCheck.factPath (for example "vendor.name" or "total"). */
  factPath: string;
  /** The user's corrected value, as display text. */
  value: string;
  /** What the model suggested for this fact, as display text. Null when the model suggested no value at all (for example the user is adding a fact the extraction missed entirely). */
  previousValue: string | null;
}
