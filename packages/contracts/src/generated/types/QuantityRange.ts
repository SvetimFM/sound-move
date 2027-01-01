// GENERATED FILE - do not edit.
// Source: schemas/common/QuantityRange.schema.json

/** An estimated count as a range rather than a bare number, used for things counted rather than measured (for example how many medium boxes to buy). Mirrors VolumeRange's and WeightRange's shape, with counts instead of a physical unit. */
export interface QuantityRange {
  /** The low end of the estimated count. */
  lowCount: number;
  /** The high end of the estimated count. Greater than or equal to `lowCount`. Capped well above any real single-item or single-move need - untrusted text must never be able to inflate this into an unreasonable number. */
  highCount: number;
  /** How confident the estimate is, from 0 (no confidence) to 1 (certain). Null when the method does not produce a confidence score. */
  confidence: number | null;
  /** A short label for how the range was produced (for example "model_estimate" or "volume_heuristic"). Null when the method is not recorded. */
  method: string | null;
}
