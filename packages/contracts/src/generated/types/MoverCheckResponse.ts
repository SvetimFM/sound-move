// GENERATED FILE - do not edit.
// Source: schemas/gateway/MoverCheckResponse.schema.json

import type { GatewayAttempt } from "./GatewayAttempt";
import type { MoverCheckResponseRecordStatus } from "./MoverCheckResponseRecordStatus";
import type { MoverFlag } from "./MoverFlag";
import type { MoverRecord } from "./MoverRecord";
import type { MoverStepResult } from "./MoverStepResult";

/** The receipt of one mover check. The app shows it and may keep it in the household's record. */
export interface MoverCheckResponse {
  /** Identifies this check. */
  checkId: string;
  /** Whether this was the made-up mover. */
  practice: boolean;
  /** The federal record. Null when none was looked up or found. */
  record: MoverRecord | null;
  /** `found`, `not_found` when FMCSA has no such number, `not_checked` when there was no number to look up, `unavailable` when FMCSA did not answer. */
  recordStatus: MoverCheckResponseRecordStatus;
  /** Flags whose passage was verified to be in the paperwork. */
  flags: (MoverFlag)[];
  /** Every step the helper asked for, in order, allowed or not. */
  steps: (MoverStepResult)[];
  /** The model that read the paperwork, for the receipt. */
  readBy: string;
  /** Whether a blocked step was serious enough that Homer's operator was alerted. */
  alerted: boolean;
  /** When the check ran. */
  checkedAt: string;
  /** Every model attempt made for this check. */
  attempts: (GatewayAttempt)[];
}
