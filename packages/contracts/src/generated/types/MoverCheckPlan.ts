// GENERATED FILE - do not edit.
// Source: schemas/ai/MoverCheckPlan.schema.json

import type { MoverFlag } from "./MoverFlag";
import type { MoverStepRequest } from "./MoverStepRequest";

/** What the model returns after reading a mover's paperwork: passages to stop at, and steps it would like taken. A proposal only. */
export interface MoverCheckPlan {
  /** Flagged passages, most serious first. Empty when nothing stands out. */
  flags: (MoverFlag)[];
  /** Steps to ask for, in order. Look up the registration first whenever the paperwork shows a USDOT number. */
  requests: (MoverStepRequest)[];
}
