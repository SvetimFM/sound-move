// GENERATED FILE - do not edit.
// Source: schemas/events/MoveErased.schema.json

/** Content-free removal of one move and its exclusive home records. The move stream retains only identifiers to reject late events. See docs/architecture/move-removal.md. */
export interface MoveErased {
  /** Event discriminator. */
  type: "move.erased";
  /** The move this record belongs to. */
  moveId: string;
  /** Private home identity used as the origin of this move. */
  originHomeId: string;
  /** Separate private home identity used as the destination of this move. */
  destinationHomeId: string;
}
