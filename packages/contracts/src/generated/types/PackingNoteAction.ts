// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingNoteAction.schema.json

/** A short free-text note about the plan overall (ADR-0009's note action) - for example a caveat about a room the model had little information on. Shown to the user, never committed as a fact. One of PackingPlan's four parallel action lists (see PlanBoxAction's doc comment for why there is no discriminated union). */
export interface PackingNoteAction {
  /** The note's text. */
  text: string;
}
