// GENERATED FILE - do not edit.
// Source: schemas/gateway/GatewayAttemptOutcome.schema.json

/** How one router candidate's attempt at a task ended (docs/architecture/ai-layer.md, "Cost and latency accounting"). `valid` means the first call produced schema-valid, verified output; `repaired` means it took the one repair call to get there; `escalated` means the candidate never produced valid output and the router moved to the next candidate; `failed` means it never produced valid output and was the last candidate. `inconsistent` means the last schema-valid response failed verification and requires review. */
export type GatewayAttemptOutcome = "valid" | "repaired" | "escalated" | "failed" | "inconsistent";

export const GatewayAttemptOutcomeValues = ["valid", "repaired", "escalated", "failed", "inconsistent"] as const;
