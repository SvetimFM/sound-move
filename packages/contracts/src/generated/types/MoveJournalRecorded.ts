// GENERATED FILE - do not edit.
// Source: schemas/events/MoveJournalRecorded.schema.json

import type { MoveJournalRecordedKind } from "./MoveJournalRecordedKind";

/** A timestamped fact or note reported by the user. */
export interface MoveJournalRecorded {
  /** Event discriminator. */
  type: "move.journal_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** Type of milestone. */
  kind: MoveJournalRecordedKind;
  /** Brief record without access credentials. */
  detail: string;
  /** Optional related photograph. */
  captureId: string | null;
}
