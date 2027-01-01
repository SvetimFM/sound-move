// GENERATED FILE - do not edit.
// Source: schemas/gateway/PackingVerificationReport.schema.json

import type { PackingCheck } from "./PackingCheck";

/** The deterministic checks run on a plan_packing output after schema validation: structural checks (room/item references resolve) and soft flags (weight over a box type's typical limit, fragile mixed with heavy in one box, an item too large for any box type). This task has no document spans, arithmetic or dates to check, so it uses its own report shape rather than the shared VerificationReport. */
export interface PackingVerificationReport {
  /** Room-index and item-ref reference checks - one or more per box in PackingPlan.boxes. */
  structuralChecks: (PackingCheck)[];
  /** Weight-limit, fragile-mixed-with-heavy and item-too-large flags. Informational only - shown at review, never a rejection (ADR-0009). */
  softFlags: (PackingCheck)[];
}
