// GENERATED FILE - do not edit.
// Source: schemas/gateway/WalkthroughCheck.schema.json

/** One deterministic check run on a walkthrough_step action: either a hard structural check that caused the action to be rejected (removed from the response's `output.actions`), or a soft plausibility flag attached to an action that was kept. The same generic shape InventoryCheck and DateCheck already use, scoped to this task. */
export interface WalkthroughCheck {
  /** What this check covers (for example "action 2 ('Blue sofa' propose_item): plausibility"). */
  description: string;
  /** Whether the check passed. Always false for an entry in `rejectedActions` (failing is why the action was removed) and for a likely-duplicate-style flag - being flagged at all is the signal. */
  passed: boolean;
  /** Why the check did not pass. Null when `passed` is true. */
  reason: string | null;
  /** The index (or indices) into the model's own action list this check is about. For `rejectedActions`, this indexes the model's raw, unfiltered action list (the action itself is no longer in the response's `output.actions`, since it was removed) - diagnostic only. For `flags`, this indexes the *returned* `output.actions`, so the app can resolve it directly. */
  actionIndices: (number)[];
}
