// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughGuideAction.schema.json

import type { BoundingBox } from "./BoundingBox";
import type { WalkthroughGuidanceKind } from "./WalkthroughGuidanceKind";
import type { WalkthroughGuideActionPriority } from "./WalkthroughGuideActionPriority";

/** A prompt telling the user where and why to look next (for example "Zoom in on the bookshelf: I can see books but can't count them"). Check `guidanceHistory` first - never repeat the same `kind` and `target` once an earlier record shows it as "done" or "skipped". */
export interface WalkthroughGuideAction {
  /** Discriminator; always "guide". */
  type: "guide";
  /** This prompt's id, assigned by the model. The app echoes it back in guidanceHistory and in any frame's `respondingToGuidanceId`. */
  id: string;
  /** What kind of look or adjustment this prompt is asking for. */
  kind: WalkthroughGuidanceKind;
  /** What to look at, in plain words (for example "the bookshelf"). */
  target: string;
  /** Why, in plain words the user will see (for example "I can see books but can't count them"). */
  reason: string;
  /** The `index` of the frame (from this step's `frames`) this prompt is pointing at, when there is one. Null when the prompt is not tied to a specific frame. */
  frameIndex: number | null;
  /** Where in that frame the prompt is pointing. Null when no specific box applies. */
  boundingBox: BoundingBox | null;
  /** How urgent this prompt is relative to any others this step - "high" for something likely to matter a lot (a large closet, a probable high-value item), "low" for a minor nicety. */
  priority: WalkthroughGuideActionPriority;
}
