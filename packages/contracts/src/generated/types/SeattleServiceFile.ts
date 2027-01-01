// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleServiceFile.schema.json

import type { SeattleBook } from "./SeattleBook";
import type { SeattleChoices } from "./SeattleChoices";
import type { SeattleDeliveryReports } from "./SeattleDeliveryReports";
import type { SeattlePlanning } from "./SeattlePlanning";
import type { SeattleShift } from "./SeattleShift";
import type { SeattleWorksheets } from "./SeattleWorksheets";

/** Portable version 7 adds old and new utility date kinds and checks. Use only for copies with those records. */
export interface SeattleServiceFile {
  /** Portable guide version. */
  format: string;
  /** Version 1 itinerary with side-specific utility date kinds and task keys. */
  move: SeattleBook;
  /** Version 2 worksheets, when present. */
  worksheets: SeattleWorksheets | null;
  /** Version 3 planning, when present. */
  planning: SeattlePlanning | null;
  /** Version 4 method choices, when present. */
  choices: SeattleChoices | null;
  /** Delivery reports from version 5, when present. */
  deliveryReports: SeattleDeliveryReports | null;
  /** Version 6 crew logs, if any. */
  shifts: (SeattleShift)[];
}
