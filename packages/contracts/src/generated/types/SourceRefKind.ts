// GENERATED FILE - do not edit.
// Source: schemas/common/SourceRef.schema.json

/** The category of source. `document` is an uploaded or forwarded file, `capture` is a photo, video frame or RoomPlan scan, `user_input` is something a member typed or chose, `external_api` is data fetched from a third-party service (for example FMCSA), and `derived` is a fact computed from other already-committed facts. */
export type SourceRefKind = "document" | "capture" | "user_input" | "external_api" | "derived";

export const SourceRefKindValues = ["document", "capture", "user_input", "external_api", "derived"] as const;
