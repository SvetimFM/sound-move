// GENERATED FILE - do not edit.
// Source: schemas/events/ItemAdded.schema.json

import type { DimensionRange } from "./DimensionRange";
import type { ItemCategory } from "./ItemCategory";
import type { VolumeRange } from "./VolumeRange";
import type { WeightRange } from "./WeightRange";

/** A household item was confirmed from an inventory review (docs/briefs/phase-1c-inventory-review.md), or added by hand. Items get their own stream, keyed by itemId, and outlive the move that recorded them (docs/architecture/domain-model.md Streams: "forever, across moves") - this event never carries a moveId. Items proposed from captures are always reviewed by the user before this commits (domain-model.md "Proposals and the commit policy"), so this event's actor is always `user`, never `ai`. */
export interface ItemAdded {
  /** Discriminator; always "item.added". */
  type: "item.added";
  /** The id of the item that was added, and of its own event stream. */
  itemId: string;
  /** A short, human-readable name for the item (for example "Blue sofa" or "Moving boxes, medium"). */
  label: string;
  /** The item's broad category. */
  category: ItemCategory;
  /** How many of this item this entry represents. A counted group (books, boxes) is one entry with a quantity greater than 1, not one entry per item. */
  quantity: number;
  /** True when `quantity` is a visual estimate rather than an exact count. */
  quantityIsEstimate: boolean;
  /** The item's estimated volume, for the whole quantity. */
  volume: VolumeRange;
  /** The item's estimated weight, for the whole quantity. */
  weight: WeightRange;
  /** The item's longest single dimension, when estimable. Null when there is not enough information to estimate it. */
  dimensionRange: DimensionRange | null;
  /** True when the item should be flagged for careful packing (glass, electronics, ceramics, framed art). */
  fragile: boolean;
  /** A short note when the item likely needs disassembly to move. Null when disassembly is not expected. */
  disassemblyNotes: string | null;
  /** The home this item was found in at the time it was added. */
  homeId: string;
  /** The room this item was found in at the time it was added. */
  roomId: string;
}
