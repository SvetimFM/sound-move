// GENERATED FILE - do not edit.
// Source: schemas/events/MoveOfferRecorded.schema.json

import type { MoveOfferRecordedKind } from "./MoveOfferRecordedKind";
import type { MoveTerms } from "./MoveTerms";

/** An independent human record of an offer or proposed or accepted revision. */
export interface MoveOfferRecorded {
  /** Event discriminator. */
  type: "move.offer_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** Whether this is an initial quote, draft change or accepted terms. */
  kind: MoveOfferRecordedKind;
  /** Original move entry used for comparison. */
  baselineId: string | null;
  /** Optional source PDF retained separately. */
  documentId: string | null;
  /** Terms confirmed on device. */
  terms: MoveTerms;
}
