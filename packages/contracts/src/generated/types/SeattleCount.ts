// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleCount.schema.json

import type { PieceTally } from "./PieceTally";
import type { SeattleCountPoint } from "./SeattleCountPoint";

/** Exact custody counts for a grouped line at pickup or delivery. */
export interface SeattleCount {
  /** Observation in this file. */
  conditionId: string;
  /** Which end of the move was observed. */
  point: SeattleCountPoint;
  /** Numbers for that observation only. */
  tally: PieceTally;
}
