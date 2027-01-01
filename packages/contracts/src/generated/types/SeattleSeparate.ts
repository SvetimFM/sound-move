// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleSeparate.schema.json

import type { SeparateChoice } from "./SeparateChoice";

/** One household decision for a kept line. The references exist only in this file. Entries are in review order for each pickup. */
export interface SeattleSeparate {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** The item or carton the household kept off the load. */
  subjectId: string;
  /** The particular pickup observation that kept this line off the load. */
  pickupId: string;
  /** The complete number of pieces checked against the original line. */
  expected: number;
  /** What the household confirmed after reviewing this record. */
  choice: SeparateChoice;
}
