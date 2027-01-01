// GENERATED FILE - do not edit.
// Source: schemas/ai/BoxContentsStepInput.schema.json

import type { BoxPlannedItem } from "./BoxPlannedItem";
import type { RoomKind } from "./RoomKind";
import type { WalkthroughAnswer } from "./WalkthroughAnswer";
import type { WalkthroughFrame } from "./WalkthroughFrame";

/** Newest prepared images of a single open carton plus bounded, device-held context. No stable household identifiers. */
export interface BoxContentsStepInput {
  /** The household's box number, 1 through 9999. */
  boxNumber: number;
  /** Type of room being packed. */
  roomKind: RoomKind;
  /** Zero-based position in this session. */
  stepIndex: number;
  /** Downsampled images in capture order. */
  frames: (WalkthroughFrame)[];
  /** Planned contents. */
  planned: (BoxPlannedItem)[];
  /** Planned lines already seen this session. */
  seenRefs: (number)[];
  /** Unplanned observations so far. */
  looseDescriptions: (string)[];
  /** Previous packing tips and their outcomes. */
  guidanceHistory: (string)[];
  /** Responses selected in this session. */
  answers: (WalkthroughAnswer)[];
  /** Prior short notes. */
  notes: (string)[];
}
