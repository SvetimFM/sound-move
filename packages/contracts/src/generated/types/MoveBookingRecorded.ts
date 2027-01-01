// GENERATED FILE - do not edit.
// Source: schemas/events/MoveBookingRecorded.schema.json

import type { MoveBookingRecordedKind } from "./MoveBookingRecordedKind";

/** A user-confirmed date commitment or reminder. */
export interface MoveBookingRecorded {
  /** Event discriminator. */
  type: "move.booking_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** Kind of reservation or deadline. */
  kind: MoveBookingRecordedKind;
  /** Short user-facing label. */
  label: string;
  /** First calendar day. */
  startOn: string;
  /** Last calendar day. */
  endOn: string;
  /** An earlier reservation of this kind being replaced. Its history remains available. */
  supersedesId: string | null;
}
