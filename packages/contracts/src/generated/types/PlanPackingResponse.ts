// GENERATED FILE - do not edit.
// Source: schemas/gateway/PlanPackingResponse.schema.json

import type { GatewayAttempt } from "./GatewayAttempt";
import type { PackingPlan } from "./PackingPlan";
import type { PackingVerificationReport } from "./PackingVerificationReport";

/** The gateway's response envelope for POST /v1/tasks/plan_packing: the planned actions, the verification checks run on them, and every router candidate attempt made. */
export interface PlanPackingResponse {
  /** The planned actions. */
  output: PackingPlan;
  /** The verification checks run on `output`: structural checks and soft flags. */
  verification: PackingVerificationReport;
  /** Every router candidate attempt made while producing this result, in the order they were tried. */
  attempts: (GatewayAttempt)[];
}
