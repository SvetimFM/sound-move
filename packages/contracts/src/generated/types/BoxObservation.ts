// GENERATED FILE - do not edit.
// Source: schemas/ai/BoxObservation.schema.json

/** One thing visibly going into the open carton. Only a person can accept it. */
export interface BoxObservation {
  /** The household's box number, 1 through 9999. */
  boxNumber: number;
  /** Position of the supporting frame in the current step. */
  frameIndex: number;
  /** Matching reference in the plan, or null for loose contents. */
  itemRef: number | null;
  /** Simple visual description without identifying text. */
  label: string;
  /** How many are visible. */
  quantity: number;
  /** Confidence in the observation from 0 to 1. */
  confidence: number;
}
