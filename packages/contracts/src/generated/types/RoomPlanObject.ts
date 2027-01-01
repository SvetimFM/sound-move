// GENERATED FILE - do not edit.
// Source: schemas/common/RoomPlanObject.schema.json

import type { RoomPlanObjectCategory } from "./RoomPlanObjectCategory";
import type { RoomPlanObjectConfidence } from "./RoomPlanObjectConfidence";

/** One piece of furniture or a fixed appliance RoomPlan recognized and measured while scanning a room. Becomes an inventory candidate with a measured (not estimated) volume. */
export interface RoomPlanObject {
  /** The kind of object RoomPlan recognized. "other" covers any category this app version does not know by name, including a future RoomPlan category - never fails the scan over an unrecognized value. */
  category: RoomPlanObjectCategory;
  /** The object's width, in feet, from RoomPlan's own measurement. */
  widthFt: number;
  /** The object's length (depth), in feet, from RoomPlan's own measurement. */
  lengthFt: number;
  /** The object's height, in feet, from RoomPlan's own measurement. */
  heightFt: number;
  /** RoomPlan's own confidence that it identified this object's category correctly. */
  confidence: RoomPlanObjectConfidence;
}
