// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughAction.schema.json

import type { WalkthroughAskUserAction } from "./WalkthroughAskUserAction";
import type { WalkthroughGuideAction } from "./WalkthroughGuideAction";
import type { WalkthroughNoteAction } from "./WalkthroughNoteAction";
import type { WalkthroughProposeItemAction } from "./WalkthroughProposeItemAction";
import type { WalkthroughRoomStatusAction } from "./WalkthroughRoomStatusAction";

/** The discriminated union of everything a walkthrough_step response can do this step, keyed on `type`: propose an item, guide the user to look somewhere, ask a question, leave a note for itself, or report room coverage. New action types may be added later; an older app ignores a type it does not recognize. */
export type WalkthroughAction = WalkthroughProposeItemAction | WalkthroughGuideAction | WalkthroughAskUserAction | WalkthroughNoteAction | WalkthroughRoomStatusAction;
