// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingInventoryItem.schema.json

import type { DimensionRange } from "./DimensionRange";
import type { ItemCategory } from "./ItemCategory";
import type { VolumeRange } from "./VolumeRange";
import type { WeightRange } from "./WeightRange";

/** One already-committed household item, sent to plan_packing as part of its room's inventory. Mirrors the household's own item facts (ItemAdded) - this task never invents an item, only plans which box its id goes in. */
export interface PackingInventoryItem {
  /** A fresh ID for this inventory line, valid only for this request. Echo the same ID in itemRefs for a proposed box. */
  itemId: string;
  /** A short, human-readable name for the item (for example "Blue sofa" or "Moving boxes, medium"). */
  label: string;
  /** The item's broad category. */
  category: ItemCategory;
  /** How many of this item this entry represents. */
  quantity: number;
  /** True when the count is approximate. Volume and weight cover the whole group, even for an estimated count. */
  quantityIsEstimate: boolean;
  /** Longest single dimension in inches, when available. This may be estimated and cannot establish fit. */
  dimensionRange: DimensionRange | null;
  /** The item's estimated volume, for the whole quantity. */
  volume: VolumeRange;
  /** The item's estimated weight, for the whole quantity. */
  weight: WeightRange;
  /** True when the item should be packed carefully (glass, electronics, ceramics, framed art). */
  fragile: boolean;
  /** Reserved for older clients. Current requests send null and packing services omit these notes from prompts. */
  disassemblyNotes: string | null;
}
