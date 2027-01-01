// GENERATED FILE - do not edit.
// Source: schemas/events/MoveReleaseContactRecorded.schema.json

import type { ReleaseContact } from "./ReleaseContact";

/** A dated follow-up to a release report. */
export interface MoveReleaseContactRecorded {
  /** Event discriminator. */
  type: "move.release_contact_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** The delivery report this contact belongs to. */
  reportId: string;
  /** One follow-up in the resident's words. */
  contact: ReleaseContact;
}
