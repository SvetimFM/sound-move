// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughAskUserAction.schema.json

/** A question only the user can answer (for example "Is this cabinet coming with you?"), shown as tap options rather than a text box (invariant 6: UI, not chat). Ask only when the answer actually changes what happens next - not idle chatter. */
export interface WalkthroughAskUserAction {
  /** Discriminator; always "ask_user". */
  type: "ask_user";
  /** This question's id, assigned by the model. The app echoes it back in a WalkthroughAnswer's `questionId` once answered. */
  id: string;
  /** The question, in plain words. */
  question: string;
  /** Tap options for the user to choose from, 0 to 5 of them. Empty when the question is better answered freely than from a short list. */
  options: (string)[];
  /** The `ref` of the item (from `knownItems`, or proposed earlier this step) this question is about, when there is one. Null when the question is about the room generally. */
  aboutRef: string | null;
}
