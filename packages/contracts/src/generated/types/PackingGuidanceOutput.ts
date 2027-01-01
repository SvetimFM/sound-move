// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingGuidanceOutput.schema.json

import type { GuidanceCard } from "./GuidanceCard";

/** The packing_guidance task's output: the cards this item's guidance is made of. At least one card - even an item with nothing special about it gets a short note saying so, rather than an empty response. */
export interface PackingGuidanceOutput {
  /** The guidance cards, in the order they should be shown. */
  actions: (GuidanceCard)[];
}
