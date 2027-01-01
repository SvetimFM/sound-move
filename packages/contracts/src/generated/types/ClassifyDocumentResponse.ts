// GENERATED FILE - do not edit.
// Source: schemas/gateway/ClassifyDocumentResponse.schema.json

import type { ClassifyDocumentOutput } from "./ClassifyDocumentOutput";
import type { GatewayAttempt } from "./GatewayAttempt";
import type { VerificationReport } from "./VerificationReport";

/** The gateway's response envelope for POST /v1/tasks/classify_document: the verified output, its verification report, and every router candidate attempt made. */
export interface ClassifyDocumentResponse {
  /** The classification result. */
  output: ClassifyDocumentOutput;
  /** The verification checks run on `output`. Always empty arrays for this task - classification has no spans, arithmetic or dates to check. */
  verification: VerificationReport;
  /** Every router candidate attempt made while producing this result, in the order they were tried. */
  attempts: (GatewayAttempt)[];
}
