// GENERATED FILE - do not edit.
// Source: schemas/common/VendorRegistration.schema.json

/** A human-facing summary of `allowedToOperate` and the out-of-service flag together: "out_of_service" takes priority over "not_authorized" when both would otherwise apply, since an out-of-service order is the more specific and more urgent fact. */
export type VendorRegistrationOperatingStatus = "active" | "not_authorized" | "out_of_service";

export const VendorRegistrationOperatingStatusValues = ["active", "not_authorized", "out_of_service"] as const;
