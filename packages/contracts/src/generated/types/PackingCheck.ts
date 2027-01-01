// GENERATED FILE - do not edit.
// Source: schemas/gateway/PackingCheck.schema.json

/** One deterministic check run on a plan_packing output's boxes: a structural check (a room or item reference that doesn't resolve) or a soft flag (over a weight limit, fragile mixed with heavy, an item too large for any box type - ADR-0009: soft flags, never rejections). The same shape as InventoryCheck, scoped to this task. */
export interface PackingCheck {
  /** What this check covers (for example "box 'box-1' (medium): weight limit"). */
  description: string;
  /** Whether the check passed. A soft flag is always reported as not passed - being flagged at all is the signal; it is shown at review, never a rejection. */
  passed: boolean;
  /** Why the check did not pass. Null when `passed` is true. */
  reason: string | null;
  /** The `ref` (or refs, for a cross-box flag) of the PlanBoxAction(s) in PackingPlan.boxes this check is about, so a client resolves it without parsing `description`'s free text. */
  boxRefs: (string)[];
}
