// GENERATED FILE - do not edit.
// Source: schemas/events/MoveIssueUpdated.schema.json

import type { Money } from "./Money";
import type { MoveIssueUpdatedState } from "./MoveIssueUpdatedState";

/** Tracks a dispute without treating sharing a draft as submission. */
export interface MoveIssueUpdated {
  /** Event discriminator. */
  type: "move.issue_updated";
  /** The move this record belongs to. */
  moveId: string;
  /** The disputed observation, charge or delivery report. */
  entryId: string;
  /** State explicitly recorded. */
  state: MoveIssueUpdatedState;
  /** Desired remedy or recorded resolution. */
  remedy: string | null;
  /** Amount requested by the household. */
  amount: Money | null;
}
