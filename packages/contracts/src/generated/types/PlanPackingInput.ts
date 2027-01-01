// GENERATED FILE - do not edit.
// Source: schemas/ai/PlanPackingInput.schema.json

import type { DateWindow } from "./DateWindow";
import type { PackingRoomGroup } from "./PackingRoomGroup";
import type { PlanPackingInputWhoPacks } from "./PlanPackingInputWhoPacks";

/** The input to the plan_packing task: a household's moving inventory grouped by room, who is doing the packing, and the move's date window. Box types (typical sizes and weight limits, with sources) are not part of this input - they go to the model as reference hints the harness equips, the same way inventory_from_capture's category priors do (ADR-0009). */
export interface PlanPackingInput {
  /** The moving inventory, grouped by room. A PlanBoxAction's `roomIndex` refers to a position in this array. */
  rooms: (PackingRoomGroup)[];
  /** Who is doing the packing for this move - changes how cautious the plan's notes should be (a mover crew needs less hand-holding than someone packing for the first time). */
  whoPacks: PlanPackingInputWhoPacks;
  /** The move's date window, when known. Null when the move has no date window set yet. */
  dateWindow: DateWindow | null;
}
