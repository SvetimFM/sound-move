// GENERATED FILE - do not edit.
// Source: schemas/events/ItemPackingSet.schema.json

import type { DimensionRange } from "./DimensionRange";
import type { VolumeRange } from "./VolumeRange";
import type { WeightRange } from "./WeightRange";

/** A person confirmed the total size and weight of an item line for this quantity, any long dimension, fragile handling and whether to check a valuable. No price or assurance of coverage. */
export interface ItemPackingSet {
  /** Event discriminator. */
  type: "item.packing_set";
  /** Item that was reviewed. */
  itemId: string;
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
  /** Household marked the line as valuable for a private coverage review. Do not print on external labels. */
  highValue: boolean;
}
