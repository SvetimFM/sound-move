// GENERATED FILE - do not edit.
// Source: schemas/events/MoverCheckRecorded.schema.json

import type { CompanyInquiry } from "./CompanyInquiry";
import type { MoverCheckRecordedResult } from "./MoverCheckRecordedResult";
import type { MoverCheckRecordedSource } from "./MoverCheckRecordedSource";
import type { MoverCheckRecordedSubject } from "./MoverCheckRecordedSubject";

/** A personal record of checking an official source, never an endorsement. */
export interface MoverCheckRecorded {
  /** Event discriminator. */
  type: "mover.check_recorded";
  /** The move this record belongs to. */
  moveId: string;
  /** Offer reviewed. */
  offerId: string;
  /** Registry chosen for this route. */
  source: MoverCheckRecordedSource;
  /** What the user found. */
  result: MoverCheckRecordedResult;
  /** Legal name as seen in the registry. */
  registeredName: string | null;
  /** Identifier seen in the registry. */
  registration: string | null;
  /** Company on the offer, or the named company that takes custody. */
  subject: MoverCheckRecordedSubject;
  /** Independent checks for this party. Null in earlier or imported notes. */
  inquiry: CompanyInquiry | null;
  /** Discrepancies for this offer and party reviewed and explicitly resolved in this check. Null for older, imported or non-resolving checks. */
  resolvedCheckIds: (string)[] | null;
  /** Comparison of a separate carrier’s written number with its own independent listing. True for equal, false for a recorded difference, null for no comparison including earlier and imported records. The extra transcription is discarded. */
  carrierNumberMatched: boolean | null;
}
