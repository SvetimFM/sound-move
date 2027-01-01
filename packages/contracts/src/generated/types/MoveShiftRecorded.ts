// GENERATED FILE - do not edit.
// Source: schemas/events/MoveShiftRecorded.schema.json

import type { CrewShift } from "./CrewShift";

/** A reviewed snapshot of one crew log. Each correction or resolution has its own stream. */
export interface MoveShiftRecorded {
  /** Event discriminator. */
  type: "move.shift_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** First stream of this log, null for the first version. */
  seriesId: string | null;
  /** All current versions the household reviewed for this edit. */
  previousIds: (string)[];
  /** Current state of this log. */
  shift: CrewShift;
}
