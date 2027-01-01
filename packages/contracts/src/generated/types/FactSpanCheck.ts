// GENERATED FILE - do not edit.
// Source: schemas/gateway/FactSpanCheck.schema.json

/** Whether one extracted fact's source span checked out against the document text, as part of a VerificationReport. One of these exists for every fact-bearing field in the task's output, whether or not that fact carried a span at all. */
export interface FactSpanCheck {
  /** Which field in the task's output this check covers, as a short dotted/bracketed path (for example "vendor.name" or "lineItems[2]"). */
  factPath: string;
  /** The page number the fact's span claimed, if it had one. Null when the fact had no span. */
  page: number | null;
  /** The verbatim quote the fact's span claimed, if it had one. Null when the fact had no span. */
  quote: string | null;
  /** True only when a span was given and `quote` was found, whitespace-normalized, on the stated page of the source document. */
  verified: boolean;
  /** Why `verified` is false (for example "no span provided" or "quote not found on the stated page"). Null when `verified` is true. */
  reason: string | null;
}
