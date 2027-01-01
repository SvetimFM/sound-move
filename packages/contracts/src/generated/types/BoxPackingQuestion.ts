// GENERATED FILE - do not edit.
// Source: schemas/ai/BoxPackingQuestion.schema.json

/** A short question to resolve uncertainty about the selected box. */
export interface BoxPackingQuestion {
  /** Ask about packing or the visible contents. */
  question: string;
  /** Short choices. */
  options: (string)[];
}
