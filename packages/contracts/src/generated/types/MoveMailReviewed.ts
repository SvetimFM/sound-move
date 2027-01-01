// GENERATED FILE - do not edit.
// Source: schemas/events/MoveMailReviewed.schema.json

import type { MailReviewStep } from "./MailReviewStep";

/** An explicit snapshot of general mail review progress. No sensitive details, recipient choices or charges. */
export interface MoveMailReviewed {
  /** Event discriminator. */
  type: "move.mail_reviewed";
  /** The move this record belongs to. */
  moveId: string;
  /** Local binding to this household, both homes and the reviewed journey dates. */
  contextKey: string;
  /** One manual whole-reminder check without separate steps. Independent of filing or delivery. */
  whole: boolean;
  /** General steps this household marked reviewed, in fixed display order. Empty for a manual check or when clearing all steps. */
  steps: (MailReviewStep)[];
  /** Visible mail review versions for this same trip that this decision replaces. */
  previousIds: (string)[];
}
