// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingGuidanceItem.schema.json

import type { DimensionRange } from "./DimensionRange";
import type { ItemCategory } from "./ItemCategory";
import type { PackingGuidanceImage } from "./PackingGuidanceImage";
import type { VolumeRange } from "./VolumeRange";
import type { WeightRange } from "./WeightRange";

/** One item, or a small group of identical items (quantity greater than 1), the self-packing guidance task is about. Every field here is the user's own already-recorded inventory fact, never invented by the model - the task's job is to give guidance grounded in these facts, not generic tips. */
export interface PackingGuidanceItem {
  /** A short, generic description of the item or item group (for example "Blue sofa" or "Dishes, everyday set"). */
  label: string;
  /** The item's broad category. */
  category: ItemCategory;
  /** How many of this item this entry represents. A counted group (dishes, books) is one entry with a quantity greater than 1, not one entry per item. */
  quantity: number;
  /** True when the count is approximate. Volume and weight cover the whole group, even for an estimated count. */
  quantityIsEstimate: boolean;
  /** True when the household has flagged this item as fragile (glass, electronics, ceramics, framed art) and it should be packed with extra care. */
  fragile: boolean;
  /** Reserved for older clients. Current requests send null and packing services omit these notes from prompts. */
  disassemblyNotes: string | null;
  /** The item's recorded longest single dimension, when one has been measured or estimated. Null when not recorded. */
  dimensionRange: DimensionRange | null;
  /** The item's recorded estimated volume (for the whole quantity, not per unit). Null when not recorded. */
  volume: VolumeRange | null;
  /** The item's recorded estimated weight (for the whole quantity, not per unit). Null when not recorded. */
  weight: WeightRange | null;
  /** Legacy optional image. The reviewed iPhone packing request sends null. */
  photo: PackingGuidanceImage | null;
}
