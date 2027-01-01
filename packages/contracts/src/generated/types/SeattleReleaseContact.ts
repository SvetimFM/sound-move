// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleReleaseContact.schema.json

import type { ReleaseContact } from "./ReleaseContact";

/** A reported contact on a portable delivery record. */
export interface SeattleReleaseContact {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** The delivery report this contact belongs to. */
  reportId: string;
  /** One follow-up in the resident's words. */
  contact: ReleaseContact;
}
