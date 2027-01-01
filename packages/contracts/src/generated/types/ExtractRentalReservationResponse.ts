// GENERATED FILE - do not edit.
// Source: schemas/gateway/ExtractRentalReservationResponse.schema.json

import type { GatewayAttempt } from "./GatewayAttempt";
import type { RentalReservationExtraction } from "./RentalReservationExtraction";
import type { VerificationReport } from "./VerificationReport";

/** Routed booking proposals, their checks and run metadata. */
export interface ExtractRentalReservationResponse {
  /** Only grounded review candidates. */
  output: RentalReservationExtraction;
  /** One source check per proposed fact and any date checks. */
  verification: VerificationReport;
  /** Attempts in execution order. */
  attempts: (GatewayAttempt)[];
}
