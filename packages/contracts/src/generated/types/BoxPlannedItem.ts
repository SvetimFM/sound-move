// GENERATED FILE - do not edit.
// Source: schemas/ai/BoxPlannedItem.schema.json

import type { WeightRange } from "./WeightRange";

/** One planned line in the selected box. References have meaning only during this session. */
export interface BoxPlannedItem {
  /** Session-local reference. */
  ref: number;
  /** Reviewed item label. */
  label: string;
  /** Planned quantity. */
  quantity: number;
  /** User or inventory marks this as fragile. */
  fragile: boolean;
  /** Estimated total for this line. */
  weight: WeightRange;
}
