// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleScope.schema.json

import type { OfferPieceCount } from "./OfferPieceCount";
import type { OfferServiceTerm } from "./OfferServiceTerm";
import type { SeattleScopeBoxBasis } from "./SeattleScopeBoxBasis";

/** Reviewed inventory and charge treatment, one worksheet per offer. */
export interface SeattleScope {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** Offer reviewed. An update requires a new review, even at the same price. */
  offerId: string;
  /** Confirmed loose line counts. Omitted rows have no answer. */
  counts: (OfferPieceCount)[];
  /** Number of boxes written on the offer. */
  quotedBoxes: number | null;
  /** Current source for the household box count when several are available. */
  boxBasis: SeattleScopeBoxBasis;
  /** An explicit estimate of total cartons if entered by the household. */
  plannedBoxes: number | null;
  /** Treatment of services in this offer. */
  terms: (OfferServiceTerm)[];
}
