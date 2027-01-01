// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughProposeItemAction.schema.json

import type { BoundingBox } from "./BoundingBox";
import type { DimensionRange } from "./DimensionRange";
import type { ItemCategory } from "./ItemCategory";
import type { VolumeRange } from "./VolumeRange";
import type { WalkthroughProposeItemActionBasis } from "./WalkthroughProposeItemActionBasis";
import type { WeightRange } from "./WeightRange";

/** A candidate inventory item the model is proposing this step - something it actually saw in a frame (`basis: "seen"`, citing the frame and box it saw it in), or something it is inferring probably exists without having seen it directly (`basis: "inferred"`, for example "a closed dresser in a bedroom probably holds folded clothes" - always with a `basisReason` explaining the inference). Count a group of identical items as one entry with a quantity greater than 1. Set `refines` when this replaces an earlier proposal in `knownItems` (for example a better count after zooming in) rather than proposing a new item. */
export interface WalkthroughProposeItemAction {
  /** Discriminator; always "propose_item". */
  type: "propose_item";
  /** This item's stable id, assigned by the model. Reuse the same ref across steps for the same physical item (via `refines`) rather than minting a new one. */
  ref: string;
  /** A short, generic description of the item or item group (for example "Blue sofa" or "Moving boxes, medium"). Never a guessed brand or model name. */
  label: string;
  /** The item's broad category. */
  category: ItemCategory;
  /** How many of this item this entry represents. Capped well above any real household quantity - untrusted text visible in a frame must never be able to inflate this into an unreasonable number. */
  quantity: number;
  /** True when `quantity` is a visual estimate rather than an exact count. */
  quantityIsEstimate: boolean;
  /** The item's estimated volume (for the whole quantity, not per unit). */
  volume: VolumeRange;
  /** The item's estimated weight (for the whole quantity, not per unit). */
  weight: WeightRange;
  /** The item's longest single dimension, when reasonably estimable. Null when there is not enough information. */
  dimensionRange: DimensionRange | null;
  /** True when the item looks fragile and should be flagged for careful packing. */
  fragile: boolean;
  /** A short note when the item likely needs disassembly to move. Null when disassembly is not expected. */
  disassemblyNotes: string | null;
  /** How confident this identification is, from 0 (a guess) to 1 (certain). */
  confidence: number;
  /** "seen": actually visible in a frame this step or an earlier one - cite `frameIndex` (its evidence), and `boundingBox` too when you can give one. "inferred": not directly seen, inferred from context (cite `basisReason`). */
  basis: WalkthroughProposeItemActionBasis;
  /** Why this item is being inferred rather than seen (for example "closed dresser in a bedroom typically holds folded clothes"). Required (non-null, non-empty) when `basis` is "inferred"; null when `basis` is "seen". */
  basisReason: string | null;
  /** The `index` of the frame (from this step's `frames`) this item was seen in - its evidence. Required (non-null) when `basis` is "seen"; null when `basis` is "inferred". */
  frameIndex: number | null;
  /** Where in that frame the item appears. Optional even when `basis` is "seen" - give one when you can, but an amorphous pile or a stack of boxes has no single box worth drawing. Null when `basis` is "inferred", or when no specific box applies. */
  boundingBox: BoundingBox | null;
  /** The `ref` of an earlier proposal (from `knownItems`, or from another `propose_item` action earlier in this same step) that this replaces - for example a better count after a zoom-in, or a correction. Null when this is a new item. */
  refines: string | null;
}
