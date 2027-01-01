// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingRoomGroup.schema.json

import type { PackingInventoryItem } from "./PackingInventoryItem";
import type { RoomKind } from "./RoomKind";

/** One room's moving inventory, as sent to plan_packing. A PlanBoxAction's `roomIndex` refers to this group's 0-based position in PlanPackingInput.rooms, the same way InventoryCandidateItem.seenInImageIndex refers to a position in InventoryFromCaptureInput.images. */
export interface PackingRoomGroup {
  /** What kind of room this is. */
  roomKind: RoomKind;
  /** The room's own name in the household (for example "Guest bedroom"), so a box's packing notes can refer to it naturally. */
  roomName: string;
  /** This room's moving inventory - items with disposition `move` or `undecided` only (docs/glossary.md Manifest). May be empty for a room with nothing left to pack. */
  items: (PackingInventoryItem)[];
}
