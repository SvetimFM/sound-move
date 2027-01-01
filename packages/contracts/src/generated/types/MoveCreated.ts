// GENERATED FILE - do not edit.
// Source: schemas/events/MoveCreated.schema.json

import type { CaptureIntent } from "./CaptureIntent";
import type { DateWindow } from "./DateWindow";

/** A new move was started between an origin and a destination home. */
export interface MoveCreated {
  /** Discriminator; always "move.created". */
  type: "move.created";
  /** The id of the move that was created. */
  moveId: string;
  /** The id of the home the household is moving from. */
  originHomeId: string;
  /** The id of the home the household is moving to. */
  destinationHomeId: string;
  /** The move's initial date window. Null when no dates have been set yet. */
  dateWindow: DateWindow | null;
  /** How the household chose to capture what they're moving. Null when not yet chosen. */
  captureIntent: CaptureIntent | null;
}
