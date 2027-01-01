// GENERATED FILE - do not edit.
// Source: schemas/gateway/MoverCheckResponse.schema.json

/** `found`, `not_found` when FMCSA has no such number, `not_checked` when there was no number to look up, `unavailable` when FMCSA did not answer. */
export type MoverCheckResponseRecordStatus = "found" | "not_found" | "not_checked" | "unavailable";

export const MoverCheckResponseRecordStatusValues = ["found", "not_found", "not_checked", "unavailable"] as const;
