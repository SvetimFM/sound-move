// GENERATED FILE - do not edit.
// Source: schemas/common/SeattlePriorDate.schema.json

import type { SeattlePriorDateKind } from "./SeattlePriorDateKind";

/** Earlier dates that the household replaced. Latest values live on the profile. */
export interface SeattlePriorDate {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** Which date changed. */
  kind: SeattlePriorDateKind;
  /** Former day. */
  previousOn: string;
}
