// GENERATED FILE - do not edit.
// Source: schemas/ai/InventoryCandidateItem.schema.json

import type { BoundingBox } from "./BoundingBox";
import type { DimensionRange } from "./DimensionRange";
import type { ItemCategory } from "./ItemCategory";
import type { VolumeRange } from "./VolumeRange";
import type { WeightRange } from "./WeightRange";

/** One candidate inventory item identified from a room's photos. Count a group of identical or near-identical items (a stack of books, a run of moving boxes) as a single item with a `quantity` greater than 1, rather than listing each one separately. Never state a brand or model name you cannot actually read in the photo - describe the item generically instead (for example "blue sofa", not a guessed brand). */
export interface InventoryCandidateItem {
  /** A short, generic description of the item or item group (for example "Blue sofa" or "Moving boxes, medium"). Never a guessed brand or model name you cannot actually read in the photo. */
  label: string;
  /** The item's broad category. */
  category: ItemCategory;
  /** How many of this item this entry represents. A counted group (books, boxes) is one entry with a quantity greater than 1, not one entry per item. Capped well above any real household quantity (security review L3) - untrusted text visible in a photo must never be able to inflate this into an unreasonable number. */
  quantity: number;
  /** True when `quantity` is a visual estimate (for example a stack of books you could not count exactly) rather than an exact count. */
  quantityIsEstimate: boolean;
  /** The item's estimated volume (for the whole quantity, not per unit). */
  volume: VolumeRange;
  /** The item's estimated weight (for the whole quantity, not per unit). */
  weight: WeightRange;
  /** The item's longest single dimension, when it is reasonably estimable from the photo (for example to judge whether it fits through a doorway). Null when there is not enough visual information to estimate it. */
  dimensionRange: DimensionRange | null;
  /** The `index` of the image (from InventoryFromCaptureInput.images) this item was identified in. */
  seenInImageIndex: number;
  /** Where in that image the item appears. Null when a specific box cannot be given. */
  boundingBox: BoundingBox | null;
  /** True when the item looks fragile (glass, electronics, ceramics, framed art) and should be flagged for careful packing. */
  fragile: boolean;
  /** A short note when the item likely needs disassembly to move (for example "legs detach" on a table). Null when disassembly is not expected. */
  disassemblyNotes: string | null;
  /** How confident this identification is, from 0 (a guess) to 1 (certain). */
  confidence: number;
}
