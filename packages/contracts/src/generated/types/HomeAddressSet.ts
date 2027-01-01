// GENERATED FILE - do not edit.
// Source: schemas/events/HomeAddressSet.schema.json

import type { Address } from "./Address";

/** A resident supplied or corrected a home location without changing its identity, rooms, size or linked moves. */
export interface HomeAddressSet {
  /** Event discriminator. */
  type: "home.address_set";
  /** The existing home whose address is being set. */
  homeId: string;
  /** Current household address. City and state can be the only known details. ZZ means the country is still unknown. */
  address: Address;
}
