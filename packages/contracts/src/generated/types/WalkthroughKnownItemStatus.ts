// GENERATED FILE - do not edit.
// Source: schemas/ai/WalkthroughKnownItem.schema.json

/** Where this item stands in the household review flow: "proposed" (not yet reviewed by the user), "confirmed" (the user accepted it), "measured" (RoomPlan measured it directly), or "rejected" (the user declined it - still sent back so the model does not propose it again). */
export type WalkthroughKnownItemStatus = "proposed" | "confirmed" | "measured" | "rejected";

export const WalkthroughKnownItemStatusValues = ["proposed", "confirmed", "measured", "rejected"] as const;
