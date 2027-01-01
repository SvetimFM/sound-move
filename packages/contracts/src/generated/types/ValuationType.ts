// GENERATED FILE - do not edit.
// Source: schemas/ai/ValuationType.schema.json

/** The liability protection a moving quote offers for loss or damage (docs/glossary.md, US moving terms: Released Value Protection, Full Value Protection). `other` covers a named valuation scheme that is neither of those (for example third-party insurance). `unknown` means the document does not state this. */
export type ValuationType = "released_value" | "full_value" | "other" | "unknown";

export const ValuationTypeValues = ["released_value", "full_value", "other", "unknown"] as const;
