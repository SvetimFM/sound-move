// GENERATED FILE - do not edit.
// Source: schemas/events/MoveScopeRecorded.schema.json

import type { MoveScopeRecordedBoxBasis } from "./MoveScopeRecordedBoxBasis";
import type { OfferPieceCount } from "./OfferPieceCount";
import type { OfferServiceTerm } from "./OfferServiceTerm";

/** The household’s check of items, cartons and service terms for one estimate or agreement version. */
export interface MoveScopeRecorded {
  /** Event discriminator. */
  type: "move.scope_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** Offer reviewed. An update requires a new review, even at the same price. */
  offerId: string;
  /** Confirmed loose line counts. Omitted rows have no answer. */
  counts: (OfferPieceCount)[];
  /** Number of boxes written on the offer. */
  quotedBoxes: number | null;
  /** Current source for the household box count when several are available. */
  boxBasis: MoveScopeRecordedBoxBasis;
  /** An explicit estimate of total cartons if entered by the household. */
  plannedBoxes: number | null;
  /** Treatment of services in this offer. */
  terms: (OfferServiceTerm)[];
}
