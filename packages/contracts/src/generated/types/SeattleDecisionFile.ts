// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleDecisionFile.schema.json

import type { SeattleBook } from "./SeattleBook";
import type { SeattleChoices } from "./SeattleChoices";
import type { SeattlePlanning } from "./SeattlePlanning";
import type { SeattleWorksheets } from "./SeattleWorksheets";

/** Portable version 4, adding reviewed method preferences. Earlier file formats remain readable. */
export interface SeattleDecisionFile {
  /** Portable guide version. */
  format: string;
  /** Unchanged version 1 move. */
  move: SeattleBook;
  /** Version 2 worksheets. */
  worksheets: SeattleWorksheets;
  /** Options, group counts and follow-up. */
  planning: SeattlePlanning;
  /** Answers confirmed on the method comparison. */
  choices: SeattleChoices;
}
