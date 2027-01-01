// GENERATED FILE - do not edit.
// Source: schemas/gateway/DateCheck.schema.json

/** One date consistency check on a task's output (for example a window's earliest date not being after its latest, or pickup not being after delivery), as part of a VerificationReport. */
export interface DateCheck {
  /** A short human-readable label for what this check compares (for example "pickup window is ordered"). */
  description: string;
  /** True when the dates involved are consistent. */
  passed: boolean;
  /** Why `passed` is false, naming the dates involved. Null when `passed` is true. */
  reason: string | null;
}
