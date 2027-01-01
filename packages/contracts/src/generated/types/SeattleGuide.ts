// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleGuide.schema.json

import type { SeattleBook } from "./SeattleBook";
import type { SeattleWorksheets } from "./SeattleWorksheets";

/** Portable guide version 2 encloses a complete, unchanged version 1 move. File identifiers never name household records. */
export interface SeattleGuide {
  /** Open file version. */
  format: string;
  /** Core itinerary and ledger. */
  move: SeattleBook;
  /** Supplementary records. */
  worksheets: SeattleWorksheets;
}
