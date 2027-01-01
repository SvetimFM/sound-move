// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingGuidanceInput.schema.json

/** Whether the moving company's crew packs this item, or the household packs it themselves. Guidance differs: a household-packed item gets techniques and materials, a mover-packed item mainly gets hazard and access warnings. ("self" is a reserved Swift keyword and cannot be a generated enum case, so this uses "household" instead.) */
export type PackingGuidanceInputWhoPacks = "mover" | "household";

export const PackingGuidanceInputWhoPacksValues = ["mover", "household"] as const;
