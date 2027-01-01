// GENERATED FILE - do not edit.
// Source: schemas/events/MoveStageChanged.schema.json

import type { MoveStageChangedStage } from "./MoveStageChangedStage";

/** User changes the active stage. The pickup manifest stays independent of later inventory edits. */
export interface MoveStageChanged {
  /** Event discriminator. */
  type: "move.stage_changed";
  /** The move this record belongs to. */
  moveId: string;
  /** Current phase. */
  stage: MoveStageChangedStage;
  /** Inventory expected at pickup, empty on other transitions. */
  itemIds: (string)[];
  /** Box IDs expected at pickup, empty on other transitions. */
  boxIds: (string)[];
}
