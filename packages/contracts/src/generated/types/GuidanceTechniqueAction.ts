// GENERATED FILE - do not edit.
// Source: schemas/ai/GuidanceTechniqueAction.schema.json

/** Ordered, concrete packing steps for this item - for example how to box a mirror or wrap a lamp shade - grounded in the item's own facts (its material, size and fragility), not a generic packing tip. */
export interface GuidanceTechniqueAction {
  /** Discriminator; always "technique". */
  type: "technique";
  /** The packing steps, in the order to do them. At most 8 steps, each a short, actionable instruction. */
  steps: (string)[];
}
