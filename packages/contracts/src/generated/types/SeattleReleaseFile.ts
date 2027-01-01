// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleReleaseFile.schema.json

import type { SeattleBook } from "./SeattleBook";
import type { SeattleChoices } from "./SeattleChoices";
import type { SeattleOutcome } from "./SeattleOutcome";
import type { SeattlePlanning } from "./SeattlePlanning";
import type { SeattleRelease } from "./SeattleRelease";
import type { SeattleReleaseContact } from "./SeattleReleaseContact";
import type { SeattleWorksheets } from "./SeattleWorksheets";

/** Portable version 5 adds release reports and their own contacts and outcomes. Only the sections previously used are carried over. */
export interface SeattleReleaseFile {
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
  /** Resident's delivery reports, in entry order. */
  reports: (SeattleRelease)[];
  /** Follow-ups for the delivery reports only. */
  contacts: (SeattleReleaseContact)[];
  /** Status and requested remedies for the delivery reports only. */
  outcomes: (SeattleOutcome)[];
}
