// GENERATED FILE - do not edit.
// Source: schemas/common/SeattleCall.schema.json

import type { CompanyInquiry } from "./CompanyInquiry";

/** Recorded results of independent company inquiries. No phone numbers. */
export interface SeattleCall {
  /** Check in the enclosed move. */
  checkId: string;
  /** Resident observations for the checked company. */
  inquiry: CompanyInquiry;
}
