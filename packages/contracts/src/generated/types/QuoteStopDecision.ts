// GENERATED FILE - do not edit.
// Source: schemas/common/QuoteStopDecision.schema.json

import type { DateWindow } from "./DateWindow";
import type { QuoteStopDecisionOperation } from "./QuoteStopDecisionOperation";

/** A household member's decision for one stop on a written quote. An explicit omission is distinct from leaving the existing decision untouched. */
export interface QuoteStopDecision {
  /** Only an explicit omit removes a stop. A missing or malformed window cannot be interpreted as an omission. */
  operation: QuoteStopDecisionOperation;
  /** The exact calendar day or full ordered range checked by a person. Null explicitly leaves this stop out of new drafts. */
  window: DateWindow | null;
  /** A page of the original the person chose to attach to this answer. Null if no page was selected or this is an omission. */
  page: number | null;
  /** IDs of prior decisions visible to this person for this stop on this document, sorted and without duplicates. */
  basisIds: (string)[];
}
