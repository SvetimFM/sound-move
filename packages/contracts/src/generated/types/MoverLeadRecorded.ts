// GENERATED FILE - do not edit.
// Source: schemas/events/MoverLeadRecorded.schema.json

import type { MoverProfile } from "./MoverProfile";

/** An initial shortlist entry or a reviewed update to the company's public information. No offer, verification or contact is implied. */
export interface MoverLeadRecorded {
  /** Event discriminator. */
  type: "mover.lead_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** Null for a new prospect, otherwise the original lead's entry id. */
  leadId: string | null;
  /** The current versions shown for this choice. Concurrent changes remain separate until reviewed together. */
  previousIds: (string)[];
  /** Public details confirmed by the resident. */
  profile: MoverProfile;
}
