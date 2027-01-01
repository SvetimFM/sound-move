// GENERATED FILE - do not edit.
// Source: schemas/gateway/BoxContentsStepResponse.schema.json

import type { BoxContentsReport } from "./BoxContentsReport";
import type { BoxContentsStepOutput } from "./BoxContentsStepOutput";
import type { GatewayAttempt } from "./GatewayAttempt";

/** Response for one box_contents_step request after validation and redaction. */
export interface BoxContentsStepResponse {
  /** Surviving suggestions. */
  output: BoxContentsStepOutput;
  /** Deterministic review results. */
  verification: BoxContentsReport;
  /** Usage metadata. */
  attempts: (GatewayAttempt)[];
}
