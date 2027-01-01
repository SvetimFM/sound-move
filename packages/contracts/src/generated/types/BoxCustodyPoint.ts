// GENERATED FILE - do not edit.
// Source: schemas/common/BoxCustodyPoint.schema.json

/** Where a labeled box is in the move's physical custody chain: packed and sealed, loaded onto the truck or into the container, unloaded at the destination, delivered to its final room, or opened by the household. Distinct from CustodyPoint (a capture's or observation's place in the move's timeline - survey, pickup, in_transit, delivery, post_move): this is a scan-driven, per-box record, recorded one tap at a time as a box moves through custody (docs/briefs/phase-2d-diy-and-container-moves.md). The hash-chained custody log itself arrives in Phase 4 (the flight recorder); box.custody_recorded is designed to feed it. */
export type BoxCustodyPoint = "packed" | "loaded" | "unloaded" | "delivered" | "opened";

export const BoxCustodyPointValues = ["packed", "loaded", "unloaded", "delivered", "opened"] as const;
