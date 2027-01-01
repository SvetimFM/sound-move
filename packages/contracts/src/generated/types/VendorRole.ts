// GENERATED FILE - do not edit.
// Source: schemas/ai/VendorRole.schema.json

/** A moving-quote vendor's role (docs/glossary.md, US moving terms: Carrier, Broker). `unknown` means the document does not make the role clear. */
export type VendorRole = "carrier" | "broker" | "unknown";

export const VendorRoleValues = ["carrier", "broker", "unknown"] as const;
