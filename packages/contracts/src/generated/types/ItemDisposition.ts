// GENERATED FILE - do not edit.
// Source: schemas/common/ItemDisposition.schema.json

/** What will happen to an item for this move (docs/glossary.md Manifest). `undecided` is the default from the moment an item is added, and counts as `move` for every total and fit calculation until the user says otherwise (docs/briefs/phase-2b-make-everything-fit.md). */
export type ItemDisposition = "move" | "sell" | "donate" | "storage" | "discard" | "undecided";

export const ItemDispositionValues = ["move", "sell", "donate", "storage", "discard", "undecided"] as const;
