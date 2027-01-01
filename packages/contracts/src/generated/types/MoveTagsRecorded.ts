// GENERATED FILE - do not edit.
// Source: schemas/events/MoveTagsRecorded.schema.json

import type { MoveTagsRecordedSubject } from "./MoveTagsRecordedSubject";

/** A resident's transcription of carrier inventory stickers on one line. These tags never change the app's box identity or indicate custody. */
export interface MoveTagsRecorded {
  /** Event discriminator. */
  type: "move.tags_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** The item group or numbered carton reviewed by the resident. */
  subjectId: string;
  /** Kind of inventory line. */
  subject: MoveTagsRecordedSubject;
  /** How many pieces were on this inventory line during review. */
  expected: number;
  /** Exactly the current tag versions for this one subject, as shown to the resident. */
  previousIds: (string)[];
  /** One unique canonical sticker per tagged piece, empty to clear the assignment. No addresses, account data, passcodes or free text. */
  codes: (string)[];
}
