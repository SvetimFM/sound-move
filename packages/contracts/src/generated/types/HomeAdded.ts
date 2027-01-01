// GENERATED FILE - do not edit.
// Source: schemas/events/HomeAdded.schema.json

import type { Address } from "./Address";
import type { HomeKind } from "./HomeKind";

/** A home was added to the household: a place the household lives, is moving from, or is moving to. */
export interface HomeAdded {
  /** Discriminator; always "home.added". */
  type: "home.added";
  /** The id of the home that was added. */
  homeId: string;
  /** The home's postal address. */
  address: Address;
  /** The kind of dwelling. Null when not yet known. */
  kind: HomeKind | null;
}
