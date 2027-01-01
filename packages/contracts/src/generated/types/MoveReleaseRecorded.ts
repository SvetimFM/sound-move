// GENERATED FILE - do not edit.
// Source: schemas/events/MoveReleaseRecorded.schema.json

import type { ReleaseReport } from "./ReleaseReport";

/** Resident's report about release of a shipment. */
export interface MoveReleaseRecorded {
  /** Event discriminator. */
  type: "move.release_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** The reviewed, non-proposed offer version, when chosen. */
  offerId: string | null;
  /** Initial account of the delivery problem. */
  report: ReleaseReport;
}
