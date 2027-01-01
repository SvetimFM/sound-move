// GENERATED FILE - do not edit.
// Source: schemas/common/SeattlePlanning.schema.json

import type { SeattleContact } from "./SeattleContact";
import type { SeattleCost } from "./SeattleCost";
import type { SeattleCount } from "./SeattleCount";
import type { SeattleGroup } from "./SeattleGroup";
import type { SeattleLead } from "./SeattleLead";
import type { SeattleStickers } from "./SeattleStickers";

/** Additional household working records. Keep only the current option, group membership and sticker assignment. */
export interface SeattlePlanning {
  /** Current working option. Linked amounts belong to the records that describe them, never to a new payment. */
  costs: (SeattleCost)[];
  /** A loose inventory line with more than one piece. Its recorded volume and weight are totals for the whole group. */
  groups: (SeattleGroup)[];
  /** Exact custody counts for a grouped line at pickup or delivery. */
  counts: (SeattleCount)[];
  /** Canonical printed sticker numbers, separate from contact details and warehouse access credentials. */
  stickers: (SeattleStickers)[];
  /** Business details only. This is a prospective provider and does not carry operating authority or identity verification. */
  leads: (SeattleLead)[];
  /** Manual follow-up log. No sent message, receipt, phone number, request text or authority claim. */
  contacts: (SeattleContact)[];
}
