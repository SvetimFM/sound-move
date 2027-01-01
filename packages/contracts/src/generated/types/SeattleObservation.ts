// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleObservation.schema.json

import type { SeattleObservationStatus } from "./SeattleObservationStatus";

/** Pickup or delivery observation for one numbered piece. */
export interface SeattleObservation {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** Item or box id. */
  subjectId: string;
  /** State observed by the user. */
  status: SeattleObservationStatus;
  /** What was observed. */
  detail: string | null;
  /** Active terms when the report was saved. Null for moves with no selected offer. */
  offerId: string | null;
}
