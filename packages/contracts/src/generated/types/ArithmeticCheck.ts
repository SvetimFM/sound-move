// GENERATED FILE - do not edit.
// Source: schemas/gateway/ArithmeticCheck.schema.json

/** One arithmetic consistency check on a task's output (for example line items summing to the stated total), as part of a VerificationReport. */
export interface ArithmeticCheck {
  /** A short human-readable label for what this check compares (for example "line items vs total"). */
  description: string;
  /** The value computed from the output's parts, in integer cents (for example the sum of the line items). */
  expectedCents: number;
  /** The value stated directly in the output, in integer cents (for example the stated total). */
  actualCents: number;
  /** How many cents `expectedCents` and `actualCents` are allowed to differ by and still pass. */
  toleranceCents: number;
  /** True when `expectedCents` and `actualCents` differ by no more than `toleranceCents`. */
  passed: boolean;
}
