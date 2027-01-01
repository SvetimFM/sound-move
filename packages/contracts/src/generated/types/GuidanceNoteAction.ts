// GENERATED FILE - do not edit.
// Source: schemas/ai/GuidanceNoteAction.schema.json

/** A short aside about this item that doesn't fit the other card types (for example "this set has pieces already wrapped") - never legal or insurance advice, and never a substitute for a warning the user needs to see prominently. */
export interface GuidanceNoteAction {
  /** Discriminator; always "note". */
  type: "note";
  /** The note's text. */
  text: string;
}
