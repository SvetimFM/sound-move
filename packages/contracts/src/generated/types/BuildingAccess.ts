// GENERATED FILE - do not edit.
// Source: schemas/common/BuildingAccess.schema.json

import type { BuildingAccessTruck } from "./BuildingAccessTruck";

/** Physical access requirements for one end of the move. No addresses, building names or codes. */
export interface BuildingAccess {
  /** Flights of stairs carrying items, excluding trips by elevator. */
  stairs: number | null;
  /** Whether an elevator is needed for the move. */
  elevator: boolean | null;
  /** Approximate feet from curb to door, if known. */
  carryFeet: number | null;
  /** Whether a large moving truck can get close enough. */
  truck: BuildingAccessTruck;
}
