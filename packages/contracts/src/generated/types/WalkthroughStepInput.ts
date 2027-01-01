// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughStepInput.schema.json

import type { RoomKind } from "./RoomKind";
import type { RoomPlanSummary } from "./RoomPlanSummary";
import type { WalkthroughAnswer } from "./WalkthroughAnswer";
import type { WalkthroughFrame } from "./WalkthroughFrame";
import type { WalkthroughGuidanceRecord } from "./WalkthroughGuidanceRecord";
import type { WalkthroughKnownItem } from "./WalkthroughKnownItem";

/** The input to one step of the walkthrough_step task (ADR-0009, "guided capture: the model leads, the harness equips"): the newest keyframes from walking one room, plus the compact session context the app carries between steps (what's known, guidance already given, answers, the model's own notes) and RoomPlan as a hint. Each step is stateless on the gateway - the app sends everything the model needs to pick up where the last step left off. */
export interface WalkthroughStepInput {
  /** The kind of room this walkthrough is covering. */
  roomKind: RoomKind;
  /** This room's own label (for example "Primary bedroom"), so guidance and questions can refer to it naturally. */
  roomLabel: string;
  /** This step's 0-based position in the session, for logging and pacing only - the model does not need to count steps itself. */
  stepIndex: number;
  /** The newest keyframes, 1 to 4 of them, in capture order. */
  frames: (WalkthroughFrame)[];
  /** Everything already known in this room's session so far - do not repeat identifying these; propose a `refines` update instead when a new frame changes one. */
  knownItems: (WalkthroughKnownItem)[];
  /** Every guidance prompt already given in this session and its outcome. Never repeat a prompt for the same kind and target once it is "done" or "skipped" here. */
  guidanceHistory: (WalkthroughGuidanceRecord)[];
  /** The user's answers to earlier questions in this session. */
  answers: (WalkthroughAnswer)[];
  /** The model's own notes from earlier steps in this session (from `note` actions), returned verbatim as memory - nothing else writes to this list. */
  notes: (string)[];
  /** A structured summary of an on-device RoomPlan scan of this room, when one is available, as a hint only - never re-report an object RoomPlan already measured. Null when no scan was taken. */
  roomPlanSummary: RoomPlanSummary | null;
}
