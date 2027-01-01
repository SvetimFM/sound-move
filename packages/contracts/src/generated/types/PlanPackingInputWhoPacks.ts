// GENERATED FILE - do not edit.
// Source: schemas/ai/PlanPackingInput.schema.json

/** Who is doing the packing for this move - changes how cautious the plan's notes should be (a mover crew needs less hand-holding than someone packing for the first time). */
export type PlanPackingInputWhoPacks = "mover" | "household" | "mixed";

export const PlanPackingInputWhoPacksValues = ["mover", "household", "mixed"] as const;
