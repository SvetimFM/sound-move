// GENERATED FILE - do not edit.
// Source: schemas/common/WeightRange.schema.json

/** An estimated weight as a range rather than a bare number, since estimates (an item's weight, a move's total shipment weight) are never exact. Mirrors VolumeRange's shape. */
export interface WeightRange {
  /** The low end of the estimated weight, in pounds. */
  lowLb: number;
  /** The high end of the estimated weight, in pounds. Greater than or equal to `lowLb`. Capped well above any real single item or room (security review L3) - untrusted text visible in a photo must never be able to inflate this into an unreasonable number. */
  highLb: number;
  /** How confident the estimate is, from 0 (no confidence) to 1 (certain). Null when the method does not produce a confidence score. */
  confidence: number | null;
  /** A short label for how the range was produced (for example "category_prior" or "roomplan_scan"). Null when the method is not recorded. */
  method: string | null;
}
