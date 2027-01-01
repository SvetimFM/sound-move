// GENERATED FILE - do not edit.
// Source: schemas/common/SeattlePlanner.schema.json

import type { SeattleBook } from "./SeattleBook";
import type { SeattlePlanning } from "./SeattlePlanning";
import type { SeattleWorksheets } from "./SeattleWorksheets";

/** Portable version 3. Open as one complete file, with fresh identifiers and an explicit review of all imported checks. */
export interface SeattlePlanner {
  /** Portable guide version. */
  format: string;
  /** Unchanged version 1 move. */
  move: SeattleBook;
  /** Version 2 worksheets. */
  worksheets: SeattleWorksheets;
  /** Options, group counts and follow-up. */
  planning: SeattlePlanning;
}
