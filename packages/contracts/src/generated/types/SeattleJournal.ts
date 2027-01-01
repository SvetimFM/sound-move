// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleJournal.schema.json

import type { SeattleJournalKind } from "./SeattleJournalKind";

/** Timed note from the day of a move. */
export interface SeattleJournal {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** Type of milestone. */
  kind: SeattleJournalKind;
  /** Brief record without access credentials. */
  detail: string;
}
