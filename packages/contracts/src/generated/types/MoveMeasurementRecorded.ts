// GENERATED FILE - do not edit.
// Source: schemas/events/MoveMeasurementRecorded.schema.json

/** The volume or weight the mover stated for one offer or additional charge. A reported value is distinct from an estimated household range. */
export interface MoveMeasurementRecorded {
  /** Event discriminator. */
  type: "move.measurement_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** Offer or extra request whose stated measurements these are. */
  entryId: string;
  /** Reported shipment volume in cubic feet. */
  volumeCuFt: number | null;
  /** Reported shipment weight in pounds. */
  weightLb: number | null;
}
