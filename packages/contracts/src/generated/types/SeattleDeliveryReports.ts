// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleDeliveryReports.schema.json

import type { SeattleOutcome } from "./SeattleOutcome";
import type { SeattleRelease } from "./SeattleRelease";
import type { SeattleReleaseContact } from "./SeattleReleaseContact";

/** Release records in a later portable format. */
export interface SeattleDeliveryReports {
  /** Resident's delivery reports, in entry order. */
  reports: (SeattleRelease)[];
  /** Follow-ups for the delivery reports only. */
  contacts: (SeattleReleaseContact)[];
  /** Status and requested remedies for the delivery reports only. */
  outcomes: (SeattleOutcome)[];
}
