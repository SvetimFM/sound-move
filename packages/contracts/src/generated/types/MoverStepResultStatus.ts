// GENERATED FILE - do not edit.
// Source: schemas/gateway/MoverStepResult.schema.json

/** `done` means Swytchcode allowed it and it ran. `blocked` means a rule stopped it before anything left. `drafted` means it was allowed but is left for the person to send. `failed` means it was allowed and the other side did not answer. */
export type MoverStepResultStatus = "done" | "blocked" | "drafted" | "failed";

export const MoverStepResultStatusValues = ["done", "blocked", "drafted", "failed"] as const;
