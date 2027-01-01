// GENERATED FILE - do not edit.
// Source: schemas/gateway/InventoryFromCaptureResponse.schema.json

import type { GatewayAttempt } from "./GatewayAttempt";
import type { InventoryCandidates } from "./InventoryCandidates";
import type { InventoryVerificationReport } from "./InventoryVerificationReport";

/** The gateway's response envelope for POST /v1/tasks/inventory_from_capture: the candidate items, the verification checks run on them, and every router candidate attempt made. */
export interface InventoryFromCaptureResponse {
  /** The candidate inventory items. */
  output: InventoryCandidates;
  /** The verification checks run on `output`: structural, plausibility and duplicate checks. */
  verification: InventoryVerificationReport;
  /** Every router candidate attempt made while producing this result, in the order they were tried. */
  attempts: (GatewayAttempt)[];
}
