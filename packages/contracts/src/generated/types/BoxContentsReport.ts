// GENERATED FILE - do not edit.
// Source: schemas/gateway/BoxContentsReport.schema.json

/** Counts rejected actions without returning their text. Warnings require user review. */
export interface BoxContentsReport {
  /** Number of omitted actions. */
  rejectedCount: number;
  /** Concise review hints. */
  warnings: (string)[];
}
