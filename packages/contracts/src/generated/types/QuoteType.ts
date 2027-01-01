// GENERATED FILE - do not edit.
// Source: schemas/ai/QuoteType.schema.json

/** How a moving quote's price is committed (docs/glossary.md, US moving terms: Binding estimate, Non-binding estimate, Binding not-to-exceed). `hourly` is a local/hourly-rate quote rather than a weight- or volume-based estimate. `unknown` means the document does not state this. */
export type QuoteType = "binding" | "nonbinding" | "binding_not_to_exceed" | "hourly" | "unknown";

export const QuoteTypeValues = ["binding", "nonbinding", "binding_not_to_exceed", "hourly", "unknown"] as const;
