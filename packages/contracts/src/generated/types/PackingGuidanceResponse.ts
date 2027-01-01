// GENERATED FILE - do not edit.
// Source: schemas/gateway/PackingGuidanceResponse.schema.json

import type { GatewayAttempt } from "./GatewayAttempt";
import type { PackingGuidanceOutput } from "./PackingGuidanceOutput";
import type { VerificationReport } from "./VerificationReport";

/** The gateway's response envelope for POST /v1/tasks/packing_guidance: the verified output, its verification report, and every router candidate attempt made. `verification` is always empty - there is no document or photo text to check spans against - but kept for the same envelope shape every other task route returns. */
export interface PackingGuidanceResponse {
  /** The item's packing guidance cards. */
  output: PackingGuidanceOutput;
  /** Always empty for this task (no spans, arithmetic or dates to check). */
  verification: VerificationReport;
  /** Every router candidate attempt made while producing this result, in the order they were tried. */
  attempts: (GatewayAttempt)[];
}
