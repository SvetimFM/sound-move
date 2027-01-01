// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughAnswer.schema.json

/** The user's answer to an earlier `ask_user` action in this session, sent back so the model has it as context (for example "Is this cabinet coming with you?" -> "No"). */
export interface WalkthroughAnswer {
  /** The id of the WalkthroughAskUserAction this answers. */
  questionId: string;
  /** The question as originally asked, so the model does not need to look it up elsewhere. */
  question: string;
  /** What the user answered - the tapped option's text, or a short free-form reply. */
  answer: string;
}
