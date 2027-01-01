// GENERATED FILE - do not edit.
// Source: schemas/events/CaptureAdded.schema.json

/** The encoding of the stored plaintext content, before encryption. HEIC is preferred for a photo; JPEG is the fallback on a device or simulator without HEIC encoding. roomplan_summary is a JSON-encoded RoomPlanSummary, from an on-device RoomPlan scan, not an image at all. */
export type CaptureAddedMediaType = "heic" | "jpeg" | "roomplan_summary";

export const CaptureAddedMediaTypeValues = ["heic", "jpeg", "roomplan_summary"] as const;
