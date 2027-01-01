// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleRentalFile.schema.json

import type { SeattleBook } from "./SeattleBook";
import type { SeattleChoices } from "./SeattleChoices";
import type { SeattleDeliveryReports } from "./SeattleDeliveryReports";
import type { SeattlePlanning } from "./SeattlePlanning";
import type { SeattleRental } from "./SeattleRental";
import type { SeattleShift } from "./SeattleShift";
import type { SeattleWorksheets } from "./SeattleWorksheets";

/** Portable version 8 adds private rental room reports to a guide of any prior version. */
export interface SeattleRentalFile {
  /** Portable guide version. */
  format: string;
  /** Version 1 itinerary, optionally including the utility dates and checks introduced in version 7. */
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
  /** Room checks for either home. Each has an independent identity. */
  walks: (SeattleRental)[];
}
