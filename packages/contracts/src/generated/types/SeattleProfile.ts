// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleProfile.schema.json

import type { SeattleProfileMethod } from "./SeattleProfileMethod";

/** City-level itinerary in the standalone Seattle guide. No street address, coordinates or contact data. */
export interface SeattleProfile {
  /** Origin city, or empty if undecided. */
  fromCity: string;
  /** Two-letter US state or DC, or empty if unknown. */
  fromState: string;
  /** Destination city, or empty if undecided. */
  toCity: string;
  /** Two-letter US state or DC, or empty if unknown. */
  toState: string;
  /** Resident's intended pickup day. */
  pickupOn: string | null;
  /** Resident's intended delivery day. */
  deliveryOn: string | null;
  /** Transport method. */
  method: SeattleProfileMethod;
}
