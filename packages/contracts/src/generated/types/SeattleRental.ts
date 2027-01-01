// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleRental.schema.json

import type { RentalWalk } from "./RentalWalk";

/** An independent room inspection inside a portable file. */
export interface SeattleRental {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** One reported rental room observation. */
  walk: RentalWalk;
}
