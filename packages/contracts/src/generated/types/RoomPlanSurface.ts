// GENERATED FILE - do not edit.
// Source: schemas/common/RoomPlanSurface.schema.json

import type { RoomPlanSurfaceKind } from "./RoomPlanSurfaceKind";

/** One wall, door, window or opening RoomPlan found while scanning a room, with its size. Walls bound the room; doors, windows and openings are gaps RoomPlan found within a wall. */
export interface RoomPlanSurface {
  /** What kind of surface this is. */
  kind: RoomPlanSurfaceKind;
  /** The surface's width, in feet. */
  widthFt: number;
  /** The surface's height, in feet. */
  heightFt: number;
}
