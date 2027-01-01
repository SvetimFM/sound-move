// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughRoomStatusAction.schema.json

import type { WalkthroughRoomStatusActionCoverage } from "./WalkthroughRoomStatusActionCoverage";

/** The model's own read of how covered this room is, shown to the user as a coverage line (for example "Mostly covered - still to check: closet, under the bed"). At most one per step is meaningful; emit it whenever the picture has changed enough to be worth updating. */
export interface WalkthroughRoomStatusAction {
  /** Discriminator; always "room_status". */
  type: "room_status";
  /** How covered this room looks so far, from "just_started" to "complete". */
  coverage: WalkthroughRoomStatusActionCoverage;
  /** Areas that likely still need a look, in plain words (for example "closet", "under the bed"). Empty when coverage is "complete" or nothing specific remains. */
  remainingAreas: (string)[];
  /** A one-line summary of where things stand, in plain words the user will see. */
  summary: string;
}
