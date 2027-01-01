// GENERATED FILE - do not edit.
// Source: schemas/common/AreaRange.schema.json

/** An estimated floor area as a range rather than a bare number, since a home's size is rarely known exactly when it's first entered. Follows the same shape as VolumeRange/WeightRange. */
export interface AreaRange {
  /** The low end of the estimated floor area, in square feet. */
  lowSqFt: number;
  /** The high end of the estimated floor area, in square feet. Greater than or equal to `lowSqFt`. Capped well above any real home - untrusted input must never be able to inflate this into an unreasonable number. */
  highSqFt: number;
  /** How confident the estimate is, from 0 (no confidence) to 1 (certain). Null when the method does not produce a confidence score. */
  confidence: number | null;
  /** A short label for how the range was produced (for example "size_band" when picked from a tappable band, or "user_entered"). Null when the method is not recorded. */
  method: string | null;
}
