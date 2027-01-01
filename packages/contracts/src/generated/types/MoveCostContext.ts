// GENERATED FILE - do not edit.
// Source: schemas/common/MoveCostContext.schema.json

/** Change detection for the reviewed move. Opaque digests keep names, addresses and possessions out of the cost record. */
export interface MoveCostContext {
  /** Dates, route and access reviewed. */
  trip: string;
  /** Inventory reviewed. */
  load: string;
  /** Versions of selected offers, scope, prices and reservations reviewed. */
  sources: string;
}
