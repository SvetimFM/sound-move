// GENERATED FILE - do not edit.
// Source: schemas/ai/GuidanceTimeEstimateAction.schema.json

import type { DurationRange } from "./DurationRange";

/** How long packing this item is likely to take, as a range (CLAUDE.md invariant 7) - never a bare number. */
export interface GuidanceTimeEstimateAction {
  /** Discriminator; always "time_estimate". */
  type: "time_estimate";
  /** What the estimate covers, in a few words (for example "Wrapping and boxing" or "Disassembly"). */
  label: string;
  /** The estimated time, in minutes. */
  minutes: DurationRange;
}
