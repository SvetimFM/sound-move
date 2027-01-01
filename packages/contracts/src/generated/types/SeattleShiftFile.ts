// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleShiftFile.schema.json

import type { SeattleBook } from "./SeattleBook";
import type { SeattleChoices } from "./SeattleChoices";
import type { SeattleDeliveryReports } from "./SeattleDeliveryReports";
import type { SeattlePlanning } from "./SeattlePlanning";
import type { SeattleShift } from "./SeattleShift";
import type { SeattleWorksheets } from "./SeattleWorksheets";

/** Portable version 6 carries crew logs alongside any earlier records. */
export interface SeattleShiftFile {
  /** Portable guide version. */
  format: string;
  /** Unchanged version 1 records. */
  move: SeattleBook;
  /** Version 2 worksheets, when present. */
  worksheets: SeattleWorksheets | null;
  /** Version 3 planning, when present. */
  planning: SeattlePlanning | null;
  /** Version 4 method choices, when present. */
  choices: SeattleChoices | null;
  /** Delivery reports from version 5, when present. */
  deliveryReports: SeattleDeliveryReports | null;
  /** Independent logs, each with its own optional amounts. */
  shifts: (SeattleShift)[];
}
