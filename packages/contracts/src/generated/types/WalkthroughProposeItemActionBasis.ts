// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughProposeItemAction.schema.json

/** "seen": actually visible in a frame this step or an earlier one - cite `frameIndex` (its evidence), and `boundingBox` too when you can give one. "inferred": not directly seen, inferred from context (cite `basisReason`). */
export type WalkthroughProposeItemActionBasis = "seen" | "inferred";

export const WalkthroughProposeItemActionBasisValues = ["seen", "inferred"] as const;
