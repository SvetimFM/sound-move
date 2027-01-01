// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleSize.schema.json

/** Household ranges for a single loose inventory line, in cubic feet, pounds and inches. */
export interface SeattleSize {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** Loose piece in the enclosed move. */
  itemId: string;
  /** Low volume in cubic feet. */
  lowCuFt: number | null;
  /** High volume in cubic feet. */
  highCuFt: number | null;
  /** Low weight in pounds. */
  lowLb: number | null;
  /** High weight in pounds. */
  highLb: number | null;
  /** Longest side in inches. */
  longestIn: number | null;
}
