// GENERATED FILE - do not edit.
// Source: schemas/common/CaptureIntent.schema.json

/** How the household wants to capture what they're moving, chosen on the "What are we moving?" screen. `scan_home` walks through rooms with the camera/RoomPlan, `have_inventory` means they'll bring an existing list, and `quick_estimate` skips capture for a fast, rough estimate. */
export type CaptureIntent = "scan_home" | "have_inventory" | "quick_estimate";

export const CaptureIntentValues = ["scan_home", "have_inventory", "quick_estimate"] as const;
