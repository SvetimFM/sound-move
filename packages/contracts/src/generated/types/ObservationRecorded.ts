// GENERATED FILE - do not edit.
// Source: schemas/events/ObservationRecorded.schema.json

import type { CustodyPoint } from "./CustodyPoint";

/** One or more items were seen in one capture, at a custody point in the move (docs/architecture/domain-model.md Observation; docs/briefs/phase-1c-inventory-review.md). Recorded on the capture's own stream - the capture is what was observed - with `itemIds` as the cross-reference, the same way `CaptureAdded.roomId` references the household stream's room by id. Grouping every item confirmed from the same photo into one event (rather than one per item) avoids repeating "this photo was taken at this time" once per item. */
export interface ObservationRecorded {
  /** Discriminator; always "observation.recorded". */
  type: "observation.recorded";
  /** The items seen in this capture, confirmed together in one review action. */
  itemIds: (string)[];
  /** The capture (photo) these items were seen in - and this event's own stream id. */
  captureId: string;
  /** Where in the move this observation was made. Always "survey" for an inventory-review observation in this phase; the same event shape is reused at later custody points (pickup, delivery, ...) in later phases. */
  custodyPoint: CustodyPoint;
  /** When the underlying photo was taken, from the device's own clock - the same value as the capture's own `CaptureAdded.takenAt`. */
  takenAt: string;
}
