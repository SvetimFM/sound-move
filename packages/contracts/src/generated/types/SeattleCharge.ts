// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleCharge.schema.json

import type { Money } from "./Money";
import type { SeattleChargeKind } from "./SeattleChargeKind";

/** An actual payment, refund, expense or request for money. */
export interface SeattleCharge {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** Effect on the ledger. */
  kind: SeattleChargeKind;
  /** Amount in cents. */
  amount: Money;
  /** What the request or transfer was for. */
  reason: string;
  /** Applicable agreement or estimate at the time. */
  offerId: string | null;
}
