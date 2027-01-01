// GENERATED FILE - do not edit.
// Source: schemas/events/MoveHomeItemRecorded.schema.json

import type { Money } from "./Money";

/** Private details for a delivered item or an item added after move-in. Corrections replace the whole card. */
export interface MoveHomeItemRecorded {
  /** Event discriminator. */
  type: "move.home_item_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** Received inventory line or an independent destination item. */
  itemId: string;
  /** Room in the new home. Otherwise use the room on the original inventory. */
  roomLabel: string | null;
  /** Manufacturer as written on the product. */
  manufacturer: string | null;
  /** Model number or name. */
  model: string | null;
  /** User-supplied serial number. Private unless specifically requested. */
  serial: string | null;
  /** Purchase day as provided by the resident. */
  purchasedOn: string | null;
  /** Purchase price if known. */
  paid: Money | null;
  /** Private receipt reference or location, no account numbers. */
  receipt: string | null;
  /** Last day of warranty as supplied by the user. */
  warrantyEndsOn: string | null;
  /** Date the resident wants to check or service this item. */
  careOn: string | null;
  /** Private maintenance note. */
  careNote: string | null;
  /** First card in this private history. Null on an original or legacy card. */
  seriesId: string | null;
  /** Earlier versions reviewed together. Null on a card written before version tracking. */
  previousIds: (string)[] | null;
  /** Resident-selected months between planned visits, starting from actual work. Requires a next service date. */
  intervalMonths: number | null;
}
