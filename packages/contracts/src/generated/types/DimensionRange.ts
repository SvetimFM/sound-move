// GENERATED FILE - do not edit.
// Source: schemas/common/DimensionRange.schema.json

/** An estimated length as a range rather than a bare number, in inches. Used for a single characteristic dimension of an item (for example its longest side), not a full length x width x height box - enough to answer "will this fit through a doorway or in the truck" without the extra precision a full 3D box would claim. Mirrors VolumeRange's and WeightRange's shape. */
export interface DimensionRange {
  /** The low end of the estimated dimension, in inches. Capped well above any real single item (security review fix round 2, item 3) - untrusted text visible in a photo must never be able to inflate this into an unreasonable number. */
  lowIn: number;
  /** The high end of the estimated dimension, in inches. Greater than or equal to `lowIn`. Capped well above any real single item (security review fix round 2, item 3) - untrusted text visible in a photo must never be able to inflate this into an unreasonable number. */
  highIn: number;
  /** How confident the estimate is, from 0 (no confidence) to 1 (certain). Null when the method does not produce a confidence score. */
  confidence: number | null;
  /** A short label for how the range was produced (for example "category_prior" or "roomplan_scan"). Null when the method is not recorded. */
  method: string | null;
}
