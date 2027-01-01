// GENERATED FILE - do not edit.
// Source: schemas/ai/QuoteBasis.schema.json

/** What a moving quote's total is primarily calculated on. `weight` and `volume` are shipment-size based; `flat_rate` is a single fixed price regardless of size; `hourly` is a local/hourly-rate job. `unknown` means the document does not state this. */
export type QuoteBasis = "weight" | "volume" | "flat_rate" | "hourly" | "unknown";

export const QuoteBasisValues = ["weight", "volume", "flat_rate", "hourly", "unknown"] as const;
