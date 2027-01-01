// GENERATED FILE - do not edit.
// Source: schemas/common/PieceTally.schema.json

/** Resident's current count on one inventory line. Damage is part of the present count. Missing and unchecked belongings are distinct. */
export interface PieceTally {
  /** Number of pieces in the reviewed group. */
  expected: number;
  /** Pieces physically loaded at pickup or received at delivery, including damaged pieces. */
  present: number;
  /** Of the pieces present at delivery, how many have damage. Always zero at pickup. */
  damaged: number;
  /** Pieces specifically reported missing at delivery. Always zero at pickup. */
  missing: number;
}
