// GENERATED FILE - do not edit.
// Source: schemas/events/CaptureAdded.schema.json

/** Whether this capture came from the in-app camera, was imported from the photo library, or is an on-device RoomPlan scan. The simulator has no camera and no LiDAR, so its captures are always photo_library. */
export type CaptureAddedSource = "camera" | "photo_library" | "roomplan_scan";

export const CaptureAddedSourceValues = ["camera", "photo_library", "roomplan_scan"] as const;
