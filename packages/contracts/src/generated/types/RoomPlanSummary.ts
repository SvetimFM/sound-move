// GENERATED FILE - do not edit.
// Source: schemas/common/RoomPlanSummary.schema.json

import type { RoomPlanDimensions } from "./RoomPlanDimensions";
import type { RoomPlanObject } from "./RoomPlanObject";
import type { RoomPlanSurface } from "./RoomPlanSurface";

/** A selection from a single on-device RoomPlan scan. Floor bounds and surfaces are optional in the review. Objects can omit fixtures, items left behind and missed detections. A summary can reveal details of a home. Sharing needs a separate decision. */
export interface RoomPlanSummary {
  /** Bounds of a floor section and the tallest recorded wall, or null when unavailable or omitted. */
  dimensions: RoomPlanDimensions | null;
  /** Recorded surfaces. The list can be incomplete or withheld. */
  surfaces: (RoomPlanSurface)[];
  /** Objects retained from the scan, with approximate dimensions and category confidence. */
  objects: (RoomPlanObject)[];
}
