// GENERATED FILE - do not edit.
// Source: schemas/common/CompanyInquiry.schema.json

import type { CompanyInquiryAuthority } from "./CompanyInquiryAuthority";
import type { CompanyInquiryCallback } from "./CompanyInquiryCallback";
import type { CompanyInquiryPhone } from "./CompanyInquiryPhone";

/** A household member’s independent company check. Records observations only. It does not authenticate a mover. */
export interface CompanyInquiry {
  /** Role and status the person saw for the relevant household goods service, on the detail page. */
  authority: CompanyInquiryAuthority;
  /** Local comparison of the offered number and the independently sourced number. The digits are never part of this record. */
  phone: CompanyInquiryPhone;
  /** Whether a call to a number obtained independently confirmed this offer and who should receive payment. */
  callback: CompanyInquiryCallback;
}
