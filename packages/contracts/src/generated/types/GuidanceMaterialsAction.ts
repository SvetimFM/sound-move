// GENERATED FILE - do not edit.
// Source: schemas/ai/GuidanceMaterialsAction.schema.json

import type { QuantityRange } from "./QuantityRange";

/** A packing material this item needs, with how much and why. Quantities are always a range (CLAUDE.md invariant 7) - an exact count is never known until packing is underway. */
export interface GuidanceMaterialsAction {
  /** Discriminator; always "materials". */
  type: "materials";
  /** The material's name (for example "Medium boxes", "Bubble wrap", "Packing paper", "Furniture blankets"). */
  name: string;
  /** How much of this material this item is likely to need. */
  quantity: QuantityRange;
  /** Why this item needs this material, in plain words. */
  reason: string;
}
