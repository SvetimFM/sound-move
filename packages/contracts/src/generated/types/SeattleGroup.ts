// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleGroup.schema.json

/** A loose inventory line with more than one piece. Its recorded volume and weight are totals for the whole group. */
export interface SeattleGroup {
  /** Loose line, never a carton. */
  itemId: string;
  /** Exact number of pieces sharing this label. */
  quantity: number;
}
