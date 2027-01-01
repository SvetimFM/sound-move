// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleShift.schema.json

import type { CrewShift } from "./CrewShift";

/** Latest state of a single crew log in a portable move. */
export interface SeattleShift {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** Crew record and its own terms. */
  shift: CrewShift;
}
