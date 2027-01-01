// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughStepOutput.schema.json

import type { WalkthroughAction } from "./WalkthroughAction";

/** The output of one step of the walkthrough_step task: the actions the model chooses to take this step, in no particular order. The harness checks structure and safety only (schema, that frame/box references resolve, that an inferred item gives a reason, class E redaction) and never judgment - plausibility outliers become soft flags shown at review, not drops (ADR-0009). */
export interface WalkthroughStepOutput {
  /** The actions this step is taking, up to 40 of them. */
  actions: (WalkthroughAction)[];
}
