// GENERATED FILE - do not edit.
// Source: schemas/events/BoxContentsRecorded.schema.json

/** Records the exact inventory lines and an optional photo on an existing box after human review. Summary and fragility edits use the existing box.corrected events in the same transaction. */
export interface BoxContentsRecorded {
  /** Event discriminator. */
  type: "box.contents_recorded";
  /** The existing box. */
  boxId: string;
  /** Complete, distinct list of inventory lines the user confirmed. */
  itemIds: (string)[];
  /** A separately retained photo of the contents, if any. */
  captureId: string | null;
}
