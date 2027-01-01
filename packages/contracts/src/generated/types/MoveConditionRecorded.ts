// GENERATED FILE - do not edit.
// Source: schemas/events/MoveConditionRecorded.schema.json

import type { MoveConditionRecordedStatus } from "./MoveConditionRecordedStatus";
import type { MoveConditionRecordedSubject } from "./MoveConditionRecordedSubject";
import type { PieceTally } from "./PieceTally";

/** A user observation of an inventory line or box, optionally backed by an independent capture. */
export interface MoveConditionRecorded {
  /** Event discriminator. */
  type: "move.condition_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** Item or box id. */
  subjectId: string;
  /** Kind of subject. */
  subject: MoveConditionRecordedSubject;
  /** State observed by the user. */
  status: MoveConditionRecordedStatus;
  /** Evidence capture, if recorded. */
  captureId: string | null;
  /** What was observed. */
  detail: string | null;
  /** Active terms when the report was saved. Null for moves with no selected offer. */
  offerId: string | null;
  /** For a counted inventory group only. Each update gives a complete count at that stage. */
  tally: PieceTally | null;
}
