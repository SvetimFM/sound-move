// GENERATED FILE - do not edit.
// Source: schemas/events/MoveDateWindowChanged.schema.json

import type { DateWindow } from "./DateWindow";

/** A move's date window was changed after the move was created, for example when a vendor confirms firm dates or a member narrows their flexibility. */
export interface MoveDateWindowChanged {
  /** Discriminator; always "move.date_window_changed". */
  type: "move.date_window_changed";
  /** The id of the move whose date window changed. */
  moveId: string;
  /** The move's new date window. */
  dateWindow: DateWindow;
  /** A short human-readable explanation of why the window changed (for example "vendor confirmed pickup date"). Null when no reason was recorded. */
  reason: string | null;
}
