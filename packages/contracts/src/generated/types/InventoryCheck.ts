// GENERATED FILE - do not edit.
// Source: schemas/gateway/InventoryCheck.schema.json

/** One deterministic check run on an inventory_from_capture candidate item: a structural check (range ordering, a bounding box or image index), a plausibility check against category priors, or a likely-duplicate flag. `description` names which item and which check; `reason` explains a failure. The same shape as DateCheck, scoped to this task so a client does not have to read an unrelated task's check as this one's. */
export interface InventoryCheck {
  /** What this check covers (for example "item 2 ('Blue sofa'): weight range"). */
  description: string;
  /** Whether the check passed. A likely-duplicate flag is always reported as not passed - being flagged at all is the signal. */
  passed: boolean;
  /** Why the check did not pass. Null when `passed` is true. */
  reason: string | null;
  /** Fix round 1 item 4: the index (or indices, for a duplicate-flag pair) into InventoryCandidates.items this check is actually about, structured rather than embedded only in `description`'s free text. One entry for a structural or plausibility check; exactly two (in the order they appear in `description`) for a duplicate flag. A client resolves a check back to the item(s) it concerns by reading this field, not by parsing `description` - a model-derived item label can itself contain text that looks like another check's description (for example the literal substring " and item 7"), which made free-text parsing unreliable. */
  itemIndices: (number)[];
}
