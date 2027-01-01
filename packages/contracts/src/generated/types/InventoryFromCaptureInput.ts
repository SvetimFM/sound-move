// GENERATED FILE - do not edit.
// Source: schemas/ai/InventoryFromCaptureInput.schema.json

import type { InventoryFromCaptureImage } from "./InventoryFromCaptureImage";
import type { RoomKind } from "./RoomKind";
import type { RoomPlanSummary } from "./RoomPlanSummary";

/** The input to the inventory_from_capture task: photos of a single room, turned into candidate inventory items. */
export interface InventoryFromCaptureInput {
  /** The kind of room these photos show. */
  roomKind: RoomKind;
  /** The room's photos, 1 to 10 of them. Every candidate item's `seenInImageIndex` must refer to one of these images' `index` values. */
  images: (InventoryFromCaptureImage)[];
  /** A structured summary of an on-device RoomPlan scan of this room, when one is available: dimensions, walls/doors/windows/openings and measured objects. RoomPlan has already measured every object it lists here, so identify only what these objects don't cover - never re-report one of them. Null when no scan was taken. */
  roomPlanSummary: RoomPlanSummary | null;
}
