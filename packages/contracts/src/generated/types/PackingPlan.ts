// GENERATED FILE - do not edit.
// Source: schemas/ai/PackingPlan.schema.json

import type { PackingAskUserAction } from "./PackingAskUserAction";
import type { PackingMaterialsAction } from "./PackingMaterialsAction";
import type { PackingNoteAction } from "./PackingNoteAction";
import type { PlanBoxAction } from "./PlanBoxAction";

/** A tentative plan for the supplied inventory, grouped into boxes, materials, questions and notes. The user can review and edit before creating any boxes. Omitted items remain visible outside the proposed boxes. */
export interface PackingPlan {
  /** The boxes this plan proposes. */
  boxes: (PlanBoxAction)[];
  /** Packing materials this plan recommends, beyond the boxes themselves. */
  materials: (PackingMaterialsAction)[];
  /** Questions for the user, with tap options. */
  questions: (PackingAskUserAction)[];
  /** Free-text notes about the plan overall. */
  notes: (PackingNoteAction)[];
}
