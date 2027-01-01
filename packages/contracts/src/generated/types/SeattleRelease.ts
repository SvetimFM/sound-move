// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleRelease.schema.json

import type { ReleaseReport } from "./ReleaseReport";

/** One delivery problem in the portable guide. */
export interface SeattleRelease {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** The reviewed, non-proposed offer version, when chosen. */
  offerId: string | null;
  /** Initial account of the delivery problem. */
  report: ReleaseReport;
}
