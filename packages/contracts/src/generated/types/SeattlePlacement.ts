// GENERATED FILE - do not edit.
// Source: schemas/common/SeattlePlacement.schema.json

/** New room and optional care date for a received loose piece. */
export interface SeattlePlacement {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** Loose piece in the enclosed move. */
  itemId: string;
  /** Room in the new home. */
  room: string;
  /** Optional home care date. */
  careOn: string | null;
}
