// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingAskUserAction.schema.json

/** A question the model wants the user to answer before or while reviewing the plan, with tap options (ADR-0009's ask_user vocabulary - a voice without a text box, never a free-text chat). One of PackingPlan's four parallel action lists (see PlanBoxAction's doc comment for why there is no discriminated union). */
export interface PackingAskUserAction {
  /** The question, in plain words (for example "Should the patio plants travel with you or stay?"). */
  question: string;
  /** Tap options for the user to choose from. */
  options: (string)[];
  /** The `ref` of the PlanBoxAction this question is about, when it's about one specific planned box. Null when the question is general. */
  relatedBoxRef: string | null;
}
