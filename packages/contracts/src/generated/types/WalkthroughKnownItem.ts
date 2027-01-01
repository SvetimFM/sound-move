// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughKnownItem.schema.json

import type { ItemCategory } from "./ItemCategory";
import type { WalkthroughKnownItemStatus } from "./WalkthroughKnownItemStatus";

/** One item already known in this room's session, as context for walkthrough_step: something proposed in an earlier step, confirmed or corrected by the user, or measured by RoomPlan. Sent back on every step so the model does not repeat what it has already found - it never needs to be re-identified, only refined (via WalkthroughProposeItemAction.refines) if a later frame reveals a better count or a correction. */
export interface WalkthroughKnownItem {
  /** The item's stable id within this session, assigned by the model when it first proposed the item (or by the app, for something RoomPlan measured before the walkthrough started). */
  ref: string;
  /** A short, generic description of the item or item group (for example "Blue sofa" or "Moving boxes, medium"). */
  label: string;
  /** The item's broad category. */
  category: ItemCategory;
  /** How many of this item this entry represents. Capped well above any real household quantity, the same bound InventoryCandidateItem.quantity uses. */
  quantity: number;
  /** Where this item stands in the household review flow: "proposed" (not yet reviewed by the user), "confirmed" (the user accepted it), "measured" (RoomPlan measured it directly), or "rejected" (the user declined it - still sent back so the model does not propose it again). */
  status: WalkthroughKnownItemStatus;
}
