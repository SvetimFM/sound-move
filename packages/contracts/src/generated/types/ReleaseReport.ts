// GENERATED FILE - do not edit.
// Source: schemas/common/ReleaseReport.schema.json

import type { Money } from "./Money";
import type { ReleaseReportBasis } from "./ReleaseReportBasis";
import type { ReleaseReportKind } from "./ReleaseReportKind";

/** A resident's account of a delivery problem. All amounts are recollections at this point in time and are excluded from the ledger. */
export interface ReleaseReport {
  /** What the resident observed. A delay or no reply is distinct from an explicit refusal. */
  kind: ReleaseReportKind;
  /** Optional public company name as reported. */
  company: string | null;
  /** What the mover said the demand represents. Leave unknown if unclear or no amount is known. */
  basis: ReleaseReportBasis;
  /** Amount requested by the company, when known. */
  demanded: Money | null;
  /** Amount the resident offered, possibly overlapping with payments. */
  offered: Money | null;
  /** Amount the resident reports paying. Never added to payments. */
  paid: Money | null;
  /** Private note. Leave out account details and access information. */
  note: string | null;
}
