// GENERATED FILE - do not edit.
// Source: schemas/gateway/MoverStepResult.schema.json

import type { MoverStepRequest } from "./MoverStepRequest";
import type { MoverStepResultStatus } from "./MoverStepResultStatus";

/** What happened to one step the helper asked for. */
export interface MoverStepResult {
  /** The step as the helper asked for it. */
  request: MoverStepRequest;
  /** `done` means Swytchcode allowed it and it ran. `blocked` means a rule stopped it before anything left. `drafted` means it was allowed but is left for the person to send. `failed` means it was allowed and the other side did not answer. */
  status: MoverStepResultStatus;
  /** The Swytchcode rule that stopped it. Null unless blocked. */
  ruleId: string | null;
  /** The rule's own short sentence. Null unless blocked. */
  ruleSays: string | null;
}
