// GENERATED FILE - do not edit.
// Source: schemas/common/DurationRange.schema.json

/** An estimated duration as a range rather than a bare number, in minutes. Used wherever a task's time (for example how long packing an item is likely to take) is estimated rather than measured. Mirrors VolumeRange's and WeightRange's shape. */
export interface DurationRange {
  /** The low end of the estimated duration, in minutes. */
  lowMin: number;
  /** The high end of the estimated duration, in minutes. Greater than or equal to `lowMin`. Capped well above any single item or small group's packing time - untrusted text must never be able to inflate this into an unreasonable number. */
  highMin: number;
  /** How confident the estimate is, from 0 (no confidence) to 1 (certain). Null when the method does not produce a confidence score. */
  confidence: number | null;
  /** A short label for how the range was produced (for example "model_estimate"). Null when the method is not recorded. */
  method: string | null;
}
