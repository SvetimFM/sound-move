// GENERATED FILE - do not edit.
// Source: schemas/events/MoverLeadUpdate.schema.json

import type { MoverLeadUpdateIncluded } from "./MoverLeadUpdateIncluded";
import type { MoverLeadUpdateKind } from "./MoverLeadUpdateKind";
import type { MoverLeadUpdateRoute } from "./MoverLeadUpdateRoute";

/** A confirmed contact, survey, follow-up or decision. Opening a draft or the share sheet cannot create this event. */
export interface MoverLeadUpdate {
  /** Event discriminator. */
  type: "mover.lead_update";
  /** The move this record belongs to. */
  moveId: string;
  /** Original prospect entry. */
  leadId: string;
  /** Exact company details reviewed. */
  profileId: string;
  /** The current versions shown for this choice. Concurrent changes remain separate until reviewed together. */
  previousIds: (string)[];
  /** Route in effect during this review. */
  route: MoverLeadUpdateRoute;
  /** What the resident says happened. */
  kind: MoverLeadUpdateKind;
  /** Confirmed survey date, only for a survey. */
  surveyOn: string | null;
  /** Optional reminder chosen by the resident. */
  followUpOn: string | null;
  /** On a confirmed request, a local fingerprint of the inquiry's shared scope for comparing later changes. */
  scopeMark: string | null;
  /** Optional groups confirmed in a request, recorded without their contents. */
  included: (MoverLeadUpdateIncluded)[];
}
