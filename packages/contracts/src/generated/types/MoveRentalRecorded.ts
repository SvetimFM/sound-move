// GENERATED FILE - do not edit.
// Source: schemas/events/MoveRentalRecorded.schema.json

import type { RentalWalk } from "./RentalWalk";

/** One immutable personal walkthrough in a move. A second visit is a new record. */
export interface MoveRentalRecorded {
  /** Event discriminator. */
  type: "move.rental_recorded";
  /** The move that owns this observation. */
  moveId: string;
  /** The resident’s reviewed record for one room. */
  walk: RentalWalk;
}
