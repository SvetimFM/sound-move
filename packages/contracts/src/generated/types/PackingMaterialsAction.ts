// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingMaterialsAction.schema.json

import type { CountRange } from "./CountRange";

/** A packing material the plan recommends buying or gathering (for example packing paper or bubble wrap), beyond the boxes themselves. One of PackingPlan's four parallel action lists (see PlanBoxAction's doc comment for why there is no discriminated union). */
export interface PackingMaterialsAction {
  /** The material's name (for example "Packing paper" or "Bubble wrap"). */
  name: string;
  /** How much of it to get, as a range. */
  quantity: CountRange;
  /** A short reason this material is recommended (for example "for the dish pack's glassware"). */
  why: string;
}
