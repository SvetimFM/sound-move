// GENERATED FILE - do not edit.
// Source: schemas/common/CustodyPoint.schema.json

/** Where in a move a capture or observation was taken: before the move while surveying, as items are picked up, while in transit, at delivery, sometime after the move, or another point. */
export type CustodyPoint = "survey" | "pickup" | "in_transit" | "delivery" | "post_move" | "other";

export const CustodyPointValues = ["survey", "pickup", "in_transit", "delivery", "post_move", "other"] as const;
