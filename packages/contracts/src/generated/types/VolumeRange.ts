// GENERATED FILE - do not edit.
// Source: schemas/common/VolumeRange.schema.json

/** An estimated volume as a range rather than a bare number, since estimates (an item's size, a move's total cubic footage) are never exact. Follows the same shape later ranges (weight, distance) should use. */
export interface VolumeRange {
  /** The low end of the estimated volume, in cubic feet. */
  lowCuFt: number;
  /** The high end of the estimated volume, in cubic feet. Greater than or equal to `lowCuFt`. Capped well above any real single item or room (security review L3) - untrusted text visible in a photo must never be able to inflate this into an unreasonable number. */
  highCuFt: number;
  /** How confident the estimate is, from 0 (no confidence) to 1 (certain). Null when the method does not produce a confidence score. */
  confidence: number | null;
  /** A short label for how the range was produced (for example "category_prior" or "roomplan_scan"). Null when the method is not recorded. */
  method: string | null;
}
