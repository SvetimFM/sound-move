// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughGuidanceRecord.schema.json

/** "pending" (shown to the user, no response yet), "done" (the user followed it - new frames responding to it are coming or have arrived), or "skipped" (the user declined, or nothing more was offered). */
export type WalkthroughGuidanceRecordOutcome = "pending" | "done" | "skipped";

export const WalkthroughGuidanceRecordOutcomeValues = ["pending", "done", "skipped"] as const;
