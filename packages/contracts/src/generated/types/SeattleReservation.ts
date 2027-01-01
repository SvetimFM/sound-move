// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleReservation.schema.json

import type { ReservationTerms } from "./ReservationTerms";

/** Equipment, storage or labor bookings and revisions. */
export interface SeattleReservation {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** Earlier reservation in this same move. */
  supersedesId: string | null;
  /** User-reviewed reservation. */
  terms: ReservationTerms;
}
