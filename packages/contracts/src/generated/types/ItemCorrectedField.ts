// GENERATED FILE - do not edit.
// Source: schemas/events/ItemCorrected.schema.json

/** Which field was corrected. Fix round 1 item 1 adds disassemblyNotes: the review screen's edit sheet lets the user edit or clear an already-confirmed item's notes, same as any other field. */
export type ItemCorrectedField = "label" | "category" | "quantity" | "disassembly_notes";

export const ItemCorrectedFieldValues = ["label", "category", "quantity", "disassembly_notes"] as const;
