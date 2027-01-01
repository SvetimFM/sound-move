// GENERATED FILE - do not edit.
// Source: schemas/events/CaptureDeleted.schema.json

/** A capture was deleted. Physical deletion (ADR-0007): this event, and every other event in the capture's own stream, is removed locally and in CloudKit, along with its projection row and its blob; a subject.deleted tombstone is appended afterward as the only remaining trace. */
export interface CaptureDeleted {
  /** Discriminator; always "capture.deleted". */
  type: "capture.deleted";
  /** The id of the capture that was deleted. */
  captureId: string;
}
