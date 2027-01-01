// GENERATED FILE - do not edit.
// Source: schemas/common/StreamType.schema.json

/** Which kind of event-sourced aggregate an EventEnvelope belongs to. See docs/architecture/domain-model.md for what each stream holds and how long it lives. */
export type StreamType = "household" | "move" | "item" | "document" | "claim" | "capture" | "box" | "move_entry";

export const StreamTypeValues = ["household", "move", "item", "document", "claim", "capture", "box", "move_entry"] as const;
