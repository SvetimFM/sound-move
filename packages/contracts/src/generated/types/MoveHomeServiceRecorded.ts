// GENERATED FILE - do not edit.
// Source: schemas/events/MoveHomeServiceRecorded.schema.json

import type { Money } from "./Money";
import type { MoveHomeServiceRecordedKind } from "./MoveHomeServiceRecordedKind";

/** A resident-reported service or repair of an item at home. Distinct from moving expenses, warranty coverage and future appointments. */
export interface MoveHomeServiceRecorded {
  /** Event discriminator. */
  type: "move.home_service_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** Inventory item at the destination. */
  itemId: string;
  /** Home card that existed when the household recorded the work. */
  cardId: string;
  /** Logical work record. Independent corrections of the same job retain this ID. */
  jobId: string;
  /** All versions of this job the resident reviewed and replaced. */
  previousIds: (string)[];
  /** What the household reports as completed work. */
  kind: MoveHomeServiceRecordedKind;
  /** Day the work took place, as reported by the household. */
  performedOn: string;
  /** Business that performed the work, if known. Keep personal contacts out. */
  provider: string | null;
  /** Amount paid for the completed work in USD. A zero reports no charge. Null preserves an unknown cost. */
  paid: Money | null;
  /** Private reference for the service paperwork. */
  receipt: string | null;
  /** A private description of the completed work, without access or account details. */
  note: string | null;
}
