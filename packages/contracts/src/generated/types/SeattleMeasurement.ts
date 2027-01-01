// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleMeasurement.schema.json

/** Shipment figures reported with an offer or an extra request. */
export interface SeattleMeasurement {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** Offer or extra request whose stated measurements these are. */
  entryId: string;
  /** Reported shipment volume in cubic feet. */
  volumeCuFt: number | null;
  /** Reported shipment weight in pounds. */
  weightLb: number | null;
}
