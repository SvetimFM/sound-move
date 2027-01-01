// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleBook.schema.json

import type { SeattleBooking } from "./SeattleBooking";
import type { SeattleBookStage } from "./SeattleBookStage";
import type { SeattleCharge } from "./SeattleCharge";
import type { SeattleCheck } from "./SeattleCheck";
import type { SeattleJournal } from "./SeattleJournal";
import type { SeattleObservation } from "./SeattleObservation";
import type { SeattleOffer } from "./SeattleOffer";
import type { SeattleOutcome } from "./SeattleOutcome";
import type { SeattlePiece } from "./SeattlePiece";
import type { SeattleProfile } from "./SeattleProfile";

/** User-carried offline Seattle guide copy. Check all references and review with a person before importing into a new move. */
export interface SeattleBook {
  /** Version for this open file format. */
  format: string;
  /** Fictional demonstration, excluded from household import. */
  demo: boolean;
  /** City and date choices. */
  profile: SeattleProfile;
  /** Current phase. */
  stage: SeattleBookStage;
  /** Chosen reference offer within the file. */
  selected: string | null;
  /** Offers and revisions in entry order. */
  offers: (SeattleOffer)[];
  /** Personal checks in entry order. */
  checks: (SeattleCheck)[];
  /** Reservations and reminders in entry order. */
  bookings: (SeattleBooking)[];
  /** Checked tasks. References are local to the file. */
  done: (string)[];
  /** Tagged pieces, including excluded ones. */
  items: (SeattlePiece)[];
  /** Timed notes from pickup and delivery. */
  journal: (SeattleJournal)[];
  /** All ledger entries in entry order. */
  entries: (SeattleCharge)[];
  /** Custody observations in entry order. */
  conditions: (SeattleObservation)[];
  /** Reported outcomes in entry order. */
  updates: (SeattleOutcome)[];
}
