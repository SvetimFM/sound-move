// GENERATED FILE - do not edit.
// Source: schemas/events/MoveCostPlanRecorded.schema.json

import type { MoveCostContext } from "./MoveCostContext";
import type { MoveCostSheet } from "./MoveCostSheet";

/** Resident-saved alternative, separate from bookings and the payment ledger. Corrections preserve the previous worksheet and require review of competing versions. */
export interface MoveCostPlanRecorded {
  /** Event discriminator. */
  type: "move.cost_plan_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** First worksheet stream in this option. Null on creation. */
  seriesId: string | null;
  /** All current worksheet versions reviewed by the household for this revision. */
  previousIds: (string)[];
  /** Proposed costs and coverage. */
  sheet: MoveCostSheet;
  /** Move inputs used for this version. */
  reviewed: MoveCostContext;
}
