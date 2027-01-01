// GENERATED FILE - do not edit.
// Source: schemas/gateway/ExtractQuoteResponse.schema.json

import type { GatewayAttempt } from "./GatewayAttempt";
import type { QuoteExtraction } from "./QuoteExtraction";
import type { VerificationReport } from "./VerificationReport";

/** The gateway's response envelope for POST /v1/tasks/extract_quote: the verified output, its verification report, and every router candidate attempt made. */
export interface ExtractQuoteResponse {
  /** The extracted quote terms. */
  output: QuoteExtraction;
  /** The verification checks run on `output`: span, arithmetic and date consistency. */
  verification: VerificationReport;
  /** Every router candidate attempt made while producing this result, in the order they were tried. */
  attempts: (GatewayAttempt)[];
}
