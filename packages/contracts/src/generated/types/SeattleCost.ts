// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleCost.schema.json

import type { MoveCostSheet } from "./MoveCostSheet";
import type { SeattleCostChanged } from "./SeattleCostChanged";

/** Current working option. Linked amounts belong to the records that describe them, never to a new payment. */
export interface SeattleCost {
  /** Unique identity within this portable file. */
  id: string;
  /** Household-reported time to millisecond precision. */
  occurredAt: string;
  /** The most recent version of this worksheet. */
  sheet: MoveCostSheet;
  /** Move changes since the last review. A new session always requires a fresh review before comparing. */
  changed: (SeattleCostChanged)[];
}
