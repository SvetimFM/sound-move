// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingGuidanceInput.schema.json

import type { DateWindow } from "./DateWindow";
import type { PackingGuidanceInputWhoPacks } from "./PackingGuidanceInputWhoPacks";
import type { PackingGuidanceItem } from "./PackingGuidanceItem";
import type { RoomKind } from "./RoomKind";

/** The input to the packing_guidance task: one item (or small group) from the household's own inventory, the room it's in, who is packing it, and the move's date window, so the guidance is specific to this item rather than generic tips. */
export interface PackingGuidanceInput {
  /** The item (or small group of identical items) to give packing guidance for. */
  item: PackingGuidanceItem;
  /** The kind of room this item is in. */
  roomKind: RoomKind;
  /** Whether the moving company's crew packs this item, or the household packs it themselves. Guidance differs: a household-packed item gets techniques and materials, a mover-packed item mainly gets hazard and access warnings. ("self" is a reserved Swift keyword and cannot be a generated enum case, so this uses "household" instead.) */
  whoPacks: PackingGuidanceInputWhoPacks;
  /** The move's own date window, when one has been set. Null before a move date is chosen. */
  moveDateWindow: DateWindow | null;
}
