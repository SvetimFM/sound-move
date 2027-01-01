// GENERATED FILE - do not edit.
// Source: schemas/events/MoveTaskChanged.schema.json

/** A reversible checklist action for a stable task key. */
export interface MoveTaskChanged {
  /** Event discriminator. */
  type: "move.task_changed";
  /** The move this record belongs to. */
  moveId: string;
  /** Stable task key independent of display order or wording. */
  key: string;
  /** Whether the task is checked. */
  done: boolean;
}
