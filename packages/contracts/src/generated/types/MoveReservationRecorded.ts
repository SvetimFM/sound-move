// GENERATED FILE - do not edit.
// Source: schemas/events/MoveReservationRecorded.schema.json

import type { ReservationTerms } from "./ReservationTerms";

/** A reviewed equipment, storage or labor reservation. A new revision replaces the active commitment and leaves prior terms in history. */
export interface MoveReservationRecorded {
  /** Event discriminator. */
  type: "move.reservation_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** Earlier reservation in this same move. */
  supersedesId: string | null;
  /** The local source document if it is on file. */
  documentId: string | null;
  /** User-reviewed reservation. */
  terms: ReservationTerms;
}
