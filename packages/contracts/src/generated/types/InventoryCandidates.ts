// GENERATED FILE - do not edit.
// Source: schemas/ai/InventoryCandidates.schema.json

import type { InventoryCandidateItem } from "./InventoryCandidateItem";

/** The output of the inventory_from_capture task: candidate inventory items identified from a room's photos, with plausibility checks run afterward by code. Count groups of identical items (books, boxes) as one item with a quantity, rather than one entry per item. Never guess a brand or model name you cannot actually read in a photo. */
export interface InventoryCandidates {
  /** The candidate items identified across all of the room's photos. */
  items: (InventoryCandidateItem)[];
  /** A short free-text note about the room overall (for example clutter level, visible damage, or anything that made the photos hard to assess). Null when there is nothing notable to add. */
  roomNotes: string | null;
}
