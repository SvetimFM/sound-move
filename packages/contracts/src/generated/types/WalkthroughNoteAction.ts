// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughNoteAction.schema.json

/** A short note the model wants back verbatim next step, as its own memory (for example "user said the blue armchair is not coming"). Never shown to the user directly - use `ask_user` or `guide` for anything that needs to reach them. */
export interface WalkthroughNoteAction {
  /** Discriminator; always "note". */
  type: "note";
  /** The note's text. */
  text: string;
}
