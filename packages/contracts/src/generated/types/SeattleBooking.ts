// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleBooking.schema.json

import type { SeattleBookingKind } from "./SeattleBookingKind";

/** A reservation or reminder, keeping previous versions. */
export interface SeattleBooking {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** Kind of reservation or deadline. */
  kind: SeattleBookingKind;
  /** Short user-facing label. */
  label: string;
  /** First calendar day. */
  startOn: string;
  /** Last calendar day. */
  endOn: string;
  /** An earlier reservation of this kind being replaced. Its history remains available. */
  supersedesId: string | null;
}
