// GENERATED FILE - do not edit.
// Source: schemas/events/MoveMoneyRecorded.schema.json

import type { Money } from "./Money";
import type { MoveMoneyRecordedKind } from "./MoveMoneyRecordedKind";

/** A requested charge, an actual transfer or a separate expense. Amounts are positive. */
export interface MoveMoneyRecorded {
  /** Event discriminator. */
  type: "move.money_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** Effect on the ledger. */
  kind: MoveMoneyRecordedKind;
  /** Amount in cents. */
  amount: Money;
  /** What the request or transfer was for. */
  reason: string;
  /** Applicable agreement or estimate at the time. */
  offerId: string | null;
}
