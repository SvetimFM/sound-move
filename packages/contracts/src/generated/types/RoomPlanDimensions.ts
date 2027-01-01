// GENERATED FILE - do not edit.
// Source: schemas/common/RoomPlanDimensions.schema.json

/** Approximate rectangular bounds of a detected floor section, plus the tallest recorded wall. A bound can include unusable space or cover only part of a room. */
export interface RoomPlanDimensions {
  /** The floor's width, in feet, from RoomPlan's own floor surface dimensions. */
  widthFt: number;
  /** The floor's length, in feet, from RoomPlan's own floor surface dimensions. */
  lengthFt: number;
  /** Height of the tallest recorded wall in feet. Zero means no wall height is available. Ceiling height is unknown. */
  wallHeightFt: number;
}
