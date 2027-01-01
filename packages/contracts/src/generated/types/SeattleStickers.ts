// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleStickers.schema.json

/** Canonical printed sticker numbers, separate from contact details and warehouse access credentials. */
export interface SeattleStickers {
  /** Unique identity within this portable file. */
  id: string;
  /** Household-reported time to millisecond precision. */
  occurredAt: string;
  /** Moving item or carton. */
  subjectId: string;
  /** Short printed numbers, preserving leading zeros. */
  codes: (string)[];
}
