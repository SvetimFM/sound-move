// GENERATED FILE - do not edit.
// Source: schemas/gateway/InventoryVerificationReport.schema.json

import type { InventoryCheck } from "./InventoryCheck";

/** The deterministic checks run on an inventory_from_capture output after schema validation: structural checks (range ordering, bounding boxes, image indexes and quantities), plausibility checks against per-category priors, and likely-duplicate flags across images. This task has no document spans, arithmetic or dates to check (its input is photos, not text), so it uses its own report shape rather than the shared VerificationReport. */
export interface InventoryVerificationReport {
  /** Range ordering, bounding box and image index, and quantity checks - one or more per item. */
  structuralChecks: (InventoryCheck)[];
  /** Per-item checks against the category priors table (typical volume and weight ranges). */
  plausibilityChecks: (InventoryCheck)[];
  /** Pairs of items, seen in different images, that look like the same physical object counted twice. */
  duplicateFlags: (InventoryCheck)[];
}
