// GENERATED FILE - do not edit.
// Source: schemas/ai/BoxContentsStepOutput.schema.json

import type { BoxObservation } from "./BoxObservation";
import type { BoxPackingQuestion } from "./BoxPackingQuestion";
import type { BoxPackingStatus } from "./BoxPackingStatus";

/** Suggested observations, packing advice, questions, notes and a box status for human review. */
export interface BoxContentsStepOutput {
  /** Only newly visible contents. */
  recordContents: (BoxObservation)[];
  /** Short packing instructions. */
  guides: (string)[];
  /** Questions with tap options. */
  questions: (BoxPackingQuestion)[];
  /** Short memory for the next step. */
  notes: (string)[];
  /** Latest visual status for this box. */
  boxStatus: BoxPackingStatus | null;
}
