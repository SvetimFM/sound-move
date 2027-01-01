// GENERATED FILE - do not edit.
// Source: schemas/events/QuoteScheduleReviewed.schema.json

import type { QuoteStopDecision } from "./QuoteStopDecision";

/** One human review of pickup, delivery or both for a single reading. Both changes are applied together. This never books a mover. */
export interface QuoteScheduleReviewed {
  /** The discriminator for recording or omitting a quoted appointment. */
  type: "quote.schedule_reviewed";
  /** The document containing the printed offer. */
  documentId: string;
  /** The exact quote.extracted event visible to this household member. */
  readingId: string;
  /** Decision about pickup. Null leaves pickup unchanged. */
  pickup: QuoteStopDecision | null;
  /** Decision about delivery. Null leaves delivery unchanged. At least one stop must have a decision. */
  delivery: QuoteStopDecision | null;
}
