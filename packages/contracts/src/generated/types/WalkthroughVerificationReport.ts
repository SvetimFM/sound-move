// GENERATED FILE - do not edit.
// Source: schemas/gateway/WalkthroughVerificationReport.schema.json

import type { WalkthroughCheck } from "./WalkthroughCheck";

/** The deterministic checks run on a walkthrough_step response: which of the model's own raw actions were rejected for a hard structural or safety reason (and why - diagnostic, since the action itself is gone from `output.actions`), and which soft plausibility flags are attached to the actions that were kept, for the app to show at review (ADR-0009: "the harness checks structure, not judgment"). */
export interface WalkthroughVerificationReport {
  /** Hard checks that failed, each naming the model's own raw action index it removed: a bad frame or box reference, an unresolvable `refines`, an inferred item with no reason, (ADR-0009's provenance invariant) a "seen" item with no frame, a `ref`/`id`/`refines`/`aboutRef` that looks like it carries a secret value, or an `ask_user`/`guide` that asks for or steers toward a restricted target (an access code, PIN, password, keypad, mail, a document, an ID or a screen). */
  rejectedActions: (WalkthroughCheck)[];
  /** Soft plausibility flags attached to a kept action: volume or weight far outside the category prior, a quantity that jumps sharply on a `refines`, or a low-confidence "seen" item. Never a reason to drop the action. */
  flags: (WalkthroughCheck)[];
}
