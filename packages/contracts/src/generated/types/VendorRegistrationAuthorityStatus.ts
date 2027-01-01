// GENERATED FILE - do not edit.
// Source: schemas/common/VendorRegistrationAuthority.schema.json

/** `active` means currently authorized. `inactive` means revoked, suspended, or otherwise no longer in effect. `pending` means an application is in progress. `none` means FMCSA has no record of this authority kind for this carrier at all. `unknown` means FMCSA returned a status value this client doesn't recognize - the upstream vocabulary for this field is not fully documented (packages/fmcsa/src/mapping.ts's module note), so an unrecognized value is reported as unknown rather than guessed at as `none` (fix round 1, correctness item 1). */
export type VendorRegistrationAuthorityStatus = "active" | "inactive" | "pending" | "none" | "unknown";

export const VendorRegistrationAuthorityStatusValues = ["active", "inactive", "pending", "none", "unknown"] as const;
