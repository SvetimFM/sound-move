// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleWorksheets.schema.json

import type { SeattleCall } from "./SeattleCall";
import type { SeattleMeasurement } from "./SeattleMeasurement";
import type { SeattleNeeds } from "./SeattleNeeds";
import type { SeattlePlacement } from "./SeattlePlacement";
import type { SeattlePriorDate } from "./SeattlePriorDate";
import type { SeattleReservation } from "./SeattleReservation";
import type { SeattleScope } from "./SeattleScope";
import type { SeattleSize } from "./SeattleSize";
import type { SeattleValue } from "./SeattleValue";

/** Additional reviewed facts in portable guide version 2. No payment credentials, photos or provider permissions. */
export interface SeattleWorksheets {
  /** Recorded results of independent company inquiries. No phone numbers. */
  calls: (SeattleCall)[];
  /** Shipment figures reported with an offer or an extra request. */
  measurements: (SeattleMeasurement)[];
  /** Household ranges for a single loose inventory line, in cubic feet, pounds and inches. */
  sizes: (SeattleSize)[];
  /** Current household access and service needs for this route. */
  needs: (SeattleNeeds)[];
  /** Reviewed inventory and charge treatment, one worksheet per offer. */
  scopes: (SeattleScope)[];
  /** Equipment, storage or labor bookings and revisions. */
  reservations: (SeattleReservation)[];
  /** Earlier dates that the household replaced. Latest values live on the profile. */
  earlierDates: (SeattlePriorDate)[];
  /** Loss values and repair estimates, separate from a requested remedy. */
  losses: (SeattleValue)[];
  /** New room and optional care date for a received loose piece. */
  placements: (SeattlePlacement)[];
}
