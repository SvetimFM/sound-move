// GENERATED FILE - do not edit.
// Source: schemas/ai/BoxPackingStatus.schema.json

import type { BoxPackingStatusFullness } from "./BoxPackingStatusFullness";
import type { WeightRange } from "./WeightRange";

/** How full the selected carton appears to be and an optional rough weight range. */
export interface BoxPackingStatus {
  /** The household's box number, 1 through 9999. */
  boxNumber: number;
  /** Position of the supporting frame in the current step. */
  frameIndex: number;
  /** Visual fullness category. */
  fullness: BoxPackingStatusFullness;
  /** Rough range for the whole carton, when available. */
  estimatedWeight: WeightRange | null;
}
