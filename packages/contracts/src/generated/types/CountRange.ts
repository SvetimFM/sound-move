// GENERATED FILE - do not edit.
// Source: schemas/common/CountRange.schema.json

/** An estimated count as a range rather than a bare number, since a quantity inferred from volume or typical use (for example how many medium boxes a move will need) is never exact. Mirrors VolumeRange/WeightRange's shape. */
export interface CountRange {
  /** The low end of the estimated count. */
  low: number;
  /** The high end of the estimated count. Greater than or equal to `low`. Capped well above any real household's needs - untrusted text must never be able to inflate this into an unreasonable number. */
  high: number;
  /** How confident the estimate is, from 0 (no confidence) to 1 (certain). Null when the method does not produce a confidence score. */
  confidence: number | null;
  /** A short label for how the range was produced (for example "volume_estimate" or "model_estimate"). Null when the method is not recorded. */
  method: string | null;
}
