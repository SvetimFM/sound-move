// GENERATED FILE - do not edit.
// Source: schemas/common/VendorRegistrationAuthority.schema.json

/** `carrier_common` and `carrier_contract` are the two forms of for-hire motor carrier authority; `broker` is household-goods broker authority. A mover needs carrier_common or carrier_contract authority to transport goods itself, or broker authority to arrange the move through another carrier (docs/glossary.md: Carrier, Broker). */
export type VendorRegistrationAuthorityKind = "carrier_common" | "carrier_contract" | "broker";

export const VendorRegistrationAuthorityKindValues = ["carrier_common", "carrier_contract", "broker"] as const;
