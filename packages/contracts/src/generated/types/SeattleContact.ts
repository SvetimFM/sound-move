// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleContact.schema.json

import type { SeattleContactKind } from "./SeattleContactKind";
import type { SeattleContactRoute } from "./SeattleContactRoute";

/** Manual follow-up log. No sent message, receipt, phone number, request text or authority claim. */
export interface SeattleContact {
  /** Unique identity within this portable file. */
  id: string;
  /** Household-reported time to millisecond precision. */
  occurredAt: string;
  /** Prospective business. */
  leadId: string;
  /** Activity the resident recorded. */
  kind: SeattleContactKind;
  /** Route at the time of contact. */
  route: SeattleContactRoute;
  /** Day chosen for a survey. */
  surveyOn: string | null;
  /** Optional reminder to follow up. */
  followUpOn: string | null;
}
