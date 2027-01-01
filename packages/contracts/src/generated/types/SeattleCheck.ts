// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleCheck.schema.json

import type { SeattleCheckResult } from "./SeattleCheckResult";
import type { SeattleCheckSource } from "./SeattleCheckSource";
import type { SeattleCheckSubject } from "./SeattleCheckSubject";

/** A person's observation about one party to one offer. No registry response or endorsement. */
export interface SeattleCheck {
  /** Reference valid only inside this file. Never use as an event, stream, or household ID. */
  id: string;
  /** Time reported in the file, without server verification. */
  occurredAt: string;
  /** Offer reviewed. */
  offerId: string;
  /** Registry chosen for this route. */
  source: SeattleCheckSource;
  /** Company on the offer, or the named company that takes custody. */
  subject: SeattleCheckSubject;
  /** What the user found. */
  result: SeattleCheckResult;
  /** Legal name as seen in the registry. */
  registeredName: string | null;
  /** Identifier seen in the registry. */
  registration: string | null;
}
