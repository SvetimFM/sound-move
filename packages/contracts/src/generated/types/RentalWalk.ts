// GENERATED FILE - do not edit.
// Source: schemas/common/RentalWalk.schema.json

import type { RentalArea } from "./RentalArea";
import type { RentalWalkChecklist } from "./RentalWalkChecklist";
import type { RentalWalkDeposit } from "./RentalWalkDeposit";
import type { RentalWalkHome } from "./RentalWalkHome";
import type { RentalWalkKeys } from "./RentalWalkKeys";
import type { RentalWalkRegion } from "./RentalWalkRegion";
import type { RentalWalkRoom } from "./RentalWalkRoom";

/** One personal room inspection at one home. No signature, deposit decision, or finding about a mover. */
export interface RentalWalk {
  /** The departing or receiving home in this move. */
  home: RentalWalkHome;
  /** The resident’s location category for this home only. */
  region: RentalWalkRegion;
  /** Whether the resident reports a security deposit. */
  deposit: RentalWalkDeposit;
  /** State of the original move-in condition checklist, as reported. */
  checklist: RentalWalkChecklist;
  /** Key exchange and receipt status as reported during the check. */
  keys: RentalWalkKeys;
  /** Type of space recorded. */
  room: RentalWalkRoom;
  /** Ordinal of this room among rooms of that type. Never the unit number. */
  number: number;
  /** Optional civil date when the resident saw this space. */
  observedOn: string | null;
  /** Only areas with an explicit response, once per area. */
  areas: (RentalArea)[];
}
