// GENERATED FILE - do not edit.
// Source: schemas/events/MoveLossValueRecorded.schema.json

import type { Money } from "./Money";

/** Amounts entered by the resident for a specific missing or damaged item or box. These are separate from the requested remedy and do not imply payment or coverage. */
export interface MoveLossValueRecorded {
  /** Event discriminator. */
  type: "move.loss_value_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** ID of the first incident report for this loss. */
  entryId: string;
  /** Value the resident reports declaring for this item or group. */
  declaredValue: Money | null;
  /** What the resident estimates a replacement would cost. */
  replacementCost: Money | null;
  /** Cost of repair according to the resident. */
  repairEstimate: Money | null;
}
