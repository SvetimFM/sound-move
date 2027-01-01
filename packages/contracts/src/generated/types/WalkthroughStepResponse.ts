// GENERATED FILE - do not edit.
// Source: schemas/gateway/WalkthroughStepResponse.schema.json

import type { GatewayAttempt } from "./GatewayAttempt";
import type { WalkthroughStepOutput } from "./WalkthroughStepOutput";
import type { WalkthroughVerificationReport } from "./WalkthroughVerificationReport";

/** The gateway's response envelope for POST /v1/tasks/walkthrough_step: the step's actions (hard-checked and redacted), the verification report, and every router candidate attempt made. */
export interface WalkthroughStepResponse {
  /** The step's actions, after hard structural checks have removed any that failed and class E redaction has run over every free-text field. */
  output: WalkthroughStepOutput;
  /** The checks run on the model's raw output: which actions were rejected and why, and which soft flags are attached to the actions that were kept. */
  verification: WalkthroughVerificationReport;
  /** Every router candidate attempt made while producing this result, in the order they were tried. */
  attempts: (GatewayAttempt)[];
}
