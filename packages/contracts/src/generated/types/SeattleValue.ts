// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleValue.schema.json

import type { Money } from "./Money";

/** Loss values and repair estimates, separate from a requested remedy. */
export interface SeattleValue {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** ID of the first incident report for this loss. */
  entryId: string;
  /** Value the resident reports declaring for this item or group. */
  declaredValue: Money | null;
  /** What the resident estimates a replacement would cost. */
  replacementCost: Money | null;
  /** Cost of repair according to the resident. */
  repairEstimate: Money | null;
}
