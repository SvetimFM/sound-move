// GENERATED FILE - do not edit.
// Source: schemas/ai/PlanBoxAction.schema.json

import type { PlanBoxActionBoxType } from "./PlanBoxActionBoxType";
import type { WeightRange } from "./WeightRange";

/** One box the model proposes packing - a planned box, not yet created. Nothing commits from this: the app holds it as an editable draft until the user taps "Create these boxes", which maps it to a real box.added event (ADR-0009: the model leads, the harness equips). One of PackingPlan's four parallel action lists, not a discriminated union member - packages/ai's structured-output bundler rejects `oneOf` for any model-facing schema, so the plan's actions are split by kind into separate arrays instead of one interleaved, type-tagged list. */
export interface PlanBoxAction {
  /** A short id this plan uses to refer to this box from an ask_user or note action (for example "box-1"). Scoped to this response only - never a real box id. */
  ref: string;
  /** The 0-based position, in PlanPackingInput.rooms, of the room this box is packed from. */
  roomIndex: number;
  /** The kind of box to use, from the reference hints given in context. */
  boxType: PlanBoxActionBoxType;
  /** Ids of already-committed items (from this room's PackingInventoryItem list) going in this box. */
  itemRefs: (string)[];
  /** Short descriptions of contents that are not a tracked item (for example "kitchen utensils" or "loose cables"). */
  looseDescriptions: (string)[];
  /** This box's estimated packed weight. */
  estimatedWeight: WeightRange;
  /** True when this box holds fragile contents and should be flagged for careful handling. */
  fragile: boolean;
  /** A short packing note for this box (for example "wrap glasses individually"). Null when there is nothing notable to add. */
  packingNotes: string | null;
}
