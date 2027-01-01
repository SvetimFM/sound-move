// GENERATED FILE - do not edit.
// Source: schemas/common/ReleaseReport.schema.json

/** What the resident observed. A delay or no reply is distinct from an explicit refusal. */
export type ReleaseReportKind = "late" | "no_reply" | "delivery_refused" | "location_refused" | "both_refused";

export const ReleaseReportKindValues = ["late", "no_reply", "delivery_refused", "location_refused", "both_refused"] as const;
