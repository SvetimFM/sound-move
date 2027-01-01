// GENERATED FILE - do not edit.
// Source: schemas/events/SubjectDeleted.schema.json

/** What kind of subject was deleted. Captures, documents, boxes, inventory items and individual move entries can be erased. */
export type SubjectDeletedSubjectType = "capture" | "document" | "box" | "move_entry" | "item";

export const SubjectDeletedSubjectTypeValues = ["capture", "document", "box", "move_entry", "item"] as const;
