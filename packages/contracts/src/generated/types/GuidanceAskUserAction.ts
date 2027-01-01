// GENERATED FILE - do not edit.
// Source: schemas/ai/GuidanceAskUserAction.schema.json

/** A question only the user can answer about this item (for example "Pack the good china separately from everyday dishes?"), shown as tap options rather than a text box (invariant 6: UI, not chat). Ask only when the answer actually changes the guidance - not idle chatter. */
export interface GuidanceAskUserAction {
  /** Discriminator; always "ask_user". */
  type: "ask_user";
  /** This question's id, assigned by the model. */
  id: string;
  /** The question, in plain words. */
  question: string;
  /** Tap options for the user to choose from, 0 to 5 of them. Empty when the question is better answered freely than from a short list. */
  options: (string)[];
}
