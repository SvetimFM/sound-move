// GENERATED FILE - do not edit.
// Source: schemas/events/MoverLeadChecked.schema.json

/** A cargo or general authority listing requires separate confirmation of the specific household goods service. */
export type MoverLeadCheckedService = "carrier_confirmed" | "broker_confirmed" | "restricted" | "unclear" | "carrier_listing" | "broker_listing" | "dual_listing";

export const MoverLeadCheckedServiceValues = ["carrier_confirmed", "broker_confirmed", "restricted", "unclear", "carrier_listing", "broker_listing", "dual_listing"] as const;
