// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughGuidanceRecord.schema.json

import type { WalkthroughGuidanceKind } from "./WalkthroughGuidanceKind";
import type { WalkthroughGuidanceRecordOutcome } from "./WalkthroughGuidanceRecordOutcome";

/** One guidance prompt already given earlier in this session, and what happened to it - sent back on every step so the model never repeats a prompt for the same target once it has been shown. Never nag: if an entry's `outcome` is "done" or "skipped", do not emit another `guide` action with the same `kind` and `target`. */
export interface WalkthroughGuidanceRecord {
  /** This prompt's id, matching the `id` the original `guide` action was given. */
  id: string;
  /** What kind of look or adjustment this prompt asked for. */
  kind: WalkthroughGuidanceKind;
  /** What the prompt pointed at, in words (for example "the bookshelf"). */
  target: string;
  /** "pending" (shown to the user, no response yet), "done" (the user followed it - new frames responding to it are coming or have arrived), or "skipped" (the user declined, or nothing more was offered). */
  outcome: WalkthroughGuidanceRecordOutcome;
}
