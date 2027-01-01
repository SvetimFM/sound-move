// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleOutcome.schema.json

import type { Money } from "./Money";
import type { SeattleOutcomeState } from "./SeattleOutcomeState";

/** User-entered status or remedy for a request or problem. */
export interface SeattleOutcome {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** The disputed observation, charge or delivery report. */
  entryId: string;
  /** State explicitly recorded. */
  state: SeattleOutcomeState;
  /** Desired remedy or recorded resolution. */
  remedy: string | null;
  /** Amount requested by the household. */
  amount: Money | null;
}
