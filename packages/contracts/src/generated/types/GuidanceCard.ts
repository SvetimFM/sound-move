// GENERATED FILE - do not edit.
// Source: schemas/ai/GuidanceCard.schema.json

import type { GuidanceAskUserAction } from "./GuidanceAskUserAction";
import type { GuidanceMaterialsAction } from "./GuidanceMaterialsAction";
import type { GuidanceNoteAction } from "./GuidanceNoteAction";
import type { GuidanceTechniqueAction } from "./GuidanceTechniqueAction";
import type { GuidanceTimeEstimateAction } from "./GuidanceTimeEstimateAction";
import type { GuidanceWarningAction } from "./GuidanceWarningAction";

/** The discriminated union of every card the packing_guidance task's response can be made of, keyed on `type`: ordered technique steps, a material to buy, a time estimate, a warning, a question for the user, or a note. New card types may be added later; an older app ignores a type it does not recognize. Delivered as cards and checklists, never chat (CLAUDE.md invariant 6). */
export type GuidanceCard = GuidanceTechniqueAction | GuidanceMaterialsAction | GuidanceTimeEstimateAction | GuidanceWarningAction | GuidanceAskUserAction | GuidanceNoteAction;
