// GENERATED FILE - do not edit.
// Source: schemas/events/MovePlanSelected.schema.json

import type { MovePlanSelectedMethod } from "./MovePlanSelectedMethod";
import type { MovePlanSelectedPacking } from "./MovePlanSelectedPacking";
import type { MovePlanSelectedPriority } from "./MovePlanSelectedPriority";
import type { MovePreferences } from "./MovePreferences";

/** How the user intends to move and which tradeoffs matter. */
export interface MovePlanSelected {
  /** Event discriminator. */
  type: "move.plan_selected";
  /** The move this record belongs to. */
  moveId: string;
  /** Transport method. */
  method: MovePlanSelectedMethod;
  /** Who packs the belongings. */
  packing: MovePlanSelectedPacking;
  /** Most important constraint. */
  priority: MovePlanSelectedPriority;
  /** Selected estimate or agreed revision. */
  offerId: string | null;
  /** Practical limits confirmed with this plan. Older records have no answers. */
  preferences: MovePreferences | null;
}
