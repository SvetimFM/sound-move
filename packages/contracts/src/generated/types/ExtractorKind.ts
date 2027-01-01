// GENERATED FILE - do not edit.
// Source: schemas/common/Extractor.schema.json

/** The category of extractor. `model` is an AI task run through packages/ai, `rule` is deterministic code, and `human` is a household member's direct input or decision. */
export type ExtractorKind = "model" | "rule" | "human";

export const ExtractorKindValues = ["model", "rule", "human"] as const;
