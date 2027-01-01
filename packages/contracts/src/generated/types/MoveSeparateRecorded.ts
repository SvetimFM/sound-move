// GENERATED FILE - do not edit.
// Source: schemas/events/MoveSeparateRecorded.schema.json

import type { MoveSeparateRecordedSubject } from "./MoveSeparateRecordedSubject";
import type { SeparateChoice } from "./SeparateChoice";

/** A reviewed household check tied to one off-load decision. A personal arrival leaves the carrier handoff unchanged. */
export interface MoveSeparateRecorded {
  /** Event discriminator. */
  type: "move.separate_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** Kind of inventory line. */
  subject: MoveSeparateRecordedSubject;
  /** The item or carton the household kept off the load. */
  subjectId: string;
  /** The particular pickup observation that kept this line off the load. */
  pickupId: string;
  /** The complete number of pieces checked against the original line. */
  expected: number;
  /** What the household confirmed after reviewing this record. */
  choice: SeparateChoice;
  /** All current separate check versions reviewed for this pickup and this subject. */
  previousIds: (string)[];
}
