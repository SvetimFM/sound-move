// GENERATED FILE - do not edit.
// Source: schemas/events/BoxCorrected.schema.json

import type { BoxCorrectedField } from "./BoxCorrectedField";

/** The user edited one field of a box already committed by `box.added` (docs/briefs/phase-2d-diy-and-container-moves.md part 2d-2). Field-level, like `item.corrected`: one event per changed field, on the box's own stream. */
export interface BoxCorrected {
  /** Discriminator; always "box.corrected". */
  type: "box.corrected";
  /** The id of the box being corrected. */
  boxId: string;
  /** Which field was corrected. `room_id`'s value is the new room's id, as text. */
  field: BoxCorrectedField;
  /** The corrected value, as display text (for example "14" for a number, or "true" for fragile). Empty only for contents_summary, meaning the user cleared it to no summary. */
  value: string;
  /** The value this replaces, as display text. Null if, for some reason, the prior value was not known at correction time. */
  previousValue: string | null;
}
