/**
 * Deterministic checks for walkthrough_step (docs/briefs/core-1-guided-walkthrough.md; ADR-0009,
 * "The harness checks structure, not judgment"). Two different kinds, handled very differently:
 *
 *  - **Hard checks** (`filterWalkthroughActions`) reject the *action*, not the step: schema is
 *    already enforced by Ajv before this runs; this covers everything schema cannot express -
 *    `frameIndex` resolving against the frames actually sent, a bounding box's `x + width`/
 *    `y + height` staying inside the frame, `refines` naming a ref the session actually knows
 *    about, an inferred item citing a reason, and (the provenance invariant CLAUDE.md #2 and
 *    ADR-0009's "Commits stay human" both rest on: "provenance for a seen item is the frame
 *    capture it cites") a *seen* item citing the frame it was seen in - `boundingBox` stays
 *    optional even then (fix round 1, correctness finding 1: the schema text and this check used
 *    to disagree on whether a box was required too; it never is, since an amorphous pile has no
 *    box worth drawing). That frame-citation check is not named in the brief's own bullet list
 *    (which lists the symmetric "inferred items have a reason" but not its mirror image) - added
 *    here because the contract's own field descriptions make it exactly as structural as the one
 *    the brief does name, and because without it a "seen" proposal could reach the review UI with
 *    no provenance at all. Two more hard checks, both security review fix round 1: a `ref`, `id`,
 *    `refines` or `aboutRef` that would change under class-E redaction (L1 - it has smuggled a
 *    secret-shaped value, since those identifier fields are never themselves redacted), and an
 *    `ask_user`/`guide` whose text asks for or steers toward a restricted target - an access
 *    code, PIN, password, keypad, mail, a document, an ID or a screen (M2 - the harness's own
 *    "shape and safety" carve-out, not a judgment call). A rejected action is removed from the
 *    step's `actions` entirely (never silently kept, never escalating the whole step) - the model
 *    may simply be wrong about one thing this step while everything else it said is fine.
 *  - **Soft checks** (`checkWalkthroughSoftFlags`) never remove anything - they attach a flag to
 *    a *kept* action for the app to show at review ("seems large for a lamp"): the plausibility
 *    priors (reusing the exact same table and matching logic inventory_from_capture's own
 *    plausibility check uses - `matchPriorRange`/`rangesOverlap`/`scaleRange`), a quantity that
 *    jumps sharply on a `refines`, and a low-confidence `seen` item.
 *
 * Both reuse the exact same per-check building blocks the gateway route also calls directly to
 * build the response's WalkthroughVerificationReport, the same "verify() and the route call the
 * same functions" pattern verifiers/inventory.ts documents for inventory_from_capture.
 */
import type { WalkthroughAction, WalkthroughCheck, WalkthroughStepInput } from "@homer/contracts";
import type { InventoryPriorsTable } from "../inventory-priors";
import {
  containsSecuritySolicitation,
  safeWalkthroughReference,
  walkthroughContext,
} from "../redact-class-e";
import { matchPriorRange, rangesOverlap, scaleRange } from "./inventory";

const UNIT_MIN = 0;
const UNIT_MAX = 1;

function boundingBoxFitsFrame(box: {
  x: number;
  y: number;
  width: number;
  height: number;
}): boolean {
  return (
    box.x >= UNIT_MIN &&
    box.y >= UNIT_MIN &&
    box.width > UNIT_MIN &&
    box.height > UNIT_MIN &&
    box.x + box.width <= UNIT_MAX &&
    box.y + box.height <= UNIT_MAX
  );
}

/** A short, redacted label for a check's `description` - the same defense-in-depth reason
 * verifiers/inventory.ts's own `itemLabel` redacts free text before embedding it in a
 * human-readable string the gateway returns verbatim (this report is built from the *raw*,
 * unredacted output, before `redactWalkthroughActions` runs - services/gateway/src/app.ts). */
function describeAction(action: WalkthroughAction): string {
  switch (action.type) {
    case "propose_item":
      return `'${walkthroughContext(action.label)}' propose_item`;
    case "guide":
      return `'${walkthroughContext(action.target)}' guide`;
    case "ask_user":
      return `'${walkthroughContext(action.question)}' ask_user`;
    case "note":
      return "note";
    case "room_status":
      return "room_status";
  }
}

function frameIndexResolves(frameIndex: number | null, frameCount: number): boolean {
  return (
    frameIndex === null ||
    (Number.isInteger(frameIndex) && frameIndex >= 0 && frameIndex < frameCount)
  );
}

/** Security review L1: `ref`/`refines`/`id`/`aboutRef` are free strings `redactWalkthroughAction`
 * deliberately never redacts (redacting the *value* would merge two distinct refs into one -
 * worse than rejecting). If a value would change under the exact same class-E redaction every
 * other free-text field gets, it has smuggled a secret-shaped value (for example
 * "lockbox-4521") - reject the action instead of letting it round-trip unredacted, forever, as
 * session state. */
function identifierLooksTamperedWith(value: string | null): boolean {
  return value !== null && !safeWalkthroughReference(value);
}

export interface WalkthroughHardCheckResult {
  /** The actions that passed every hard check, in their original order, excluding any that
   * failed one. Indices into this array are what the response's `output.actions` ultimately
   * uses (once redaction also runs on top). */
  readonly survivingActions: readonly WalkthroughAction[];
  /** One entry per hard-check failure, `actionIndices` pointing at the *raw*, unfiltered action
   * list the model returned (diagnostic only - the action itself is not in `survivingActions`). */
  readonly rejectedActions: readonly WalkthroughCheck[];
}

/**
 * Runs every hard structural/safety check and splits `actions` into what survives and what was
 * rejected (and why). A correction may refer to an existing item or to
 * an earlier surviving action. Raw, rejected and future actions cannot
 * establish evidence. A renamed proposal vacates its old reference.
 */
export function filterWalkthroughActions(
  actions: readonly WalkthroughAction[],
  input: Pick<WalkthroughStepInput, "frames" | "knownItems">,
): WalkthroughHardCheckResult {
  const known = new Map(input.knownItems.map((item) => [item.ref, item.status]));
  const survivingActions: WalkthroughAction[] = [];
  const rejectedActions: WalkthroughCheck[] = [];

  actions.forEach((action, index) => {
    const failures: string[] = [];

    if (action.type === "propose_item" || action.type === "guide") {
      if (!frameIndexResolves(action.frameIndex, input.frames.length)) {
        failures.push(
          `frameIndex ${action.frameIndex} is out of range for the ${input.frames.length} frame(s) sent`,
        );
      }
      if (action.boundingBox && action.frameIndex === null)
        failures.push("boundingBox requires a frameIndex");
      if (action.boundingBox && !boundingBoxFitsFrame(action.boundingBox)) {
        failures.push(
          `boundingBox does not fit inside the frame: ${JSON.stringify(action.boundingBox)}`,
        );
      }
    }

    if (action.type === "propose_item") {
      const previous = known.get(action.ref);
      if (action.ref.startsWith("prior-") || (previous !== undefined && previous !== "proposed")) {
        failures.push("ref belongs to an earlier saved item");
      }
      if (previous && action.refines !== null && action.refines !== action.ref) {
        failures.push("ref and refines would replace different items");
      }
      if (action.refines !== null && !known.has(action.refines)) {
        // Security review L1: never echo the raw, untrusted `refines` value back in a reason the
        // response returns.
        failures.push("refines does not name a known ref");
      }
      if (
        action.basis === "inferred" &&
        (action.basisReason === null || action.basisReason.trim().length === 0)
      ) {
        failures.push('basis is "inferred" but basisReason is missing');
      }
      // ADR-0009/"Commits stay human": provenance for a seen item is the frame it was seen in
      // (CLAUDE.md invariant 2) - see this module's own doc comment for why this check is here
      // even though the brief's bullet list only names the symmetric inferred-item check. Fix
      // round 1 (correctness finding 1, the lead's decision): only `frameIndex` is required for
      // "seen" - `boundingBox` stays optional even then, since an amorphous pile (a stack of
      // boxes, a pile of clothes) has no single box worth drawing.
      if (action.basis === "inferred" && action.frameIndex !== null) {
        failures.push("An inference cannot claim a frame as evidence");
      }
      if (
        action.volume.lowCuFt > action.volume.highCuFt ||
        action.weight.lowLb > action.weight.highLb ||
        (action.dimensionRange && action.dimensionRange.lowIn > action.dimensionRange.highIn)
      ) {
        failures.push("Estimate range endpoints are reversed");
      }
      if (!action.label.trim()) failures.push("Item label is empty");
      if (action.basis === "seen" && action.frameIndex === null) {
        failures.push('basis is "seen" but frameIndex is missing');
      }
      if (identifierLooksTamperedWith(action.ref) || identifierLooksTamperedWith(action.refines)) {
        failures.push("ref or refines looks like it carries a secret value (security review L1)");
      }
    }

    if (action.type === "guide") {
      if (identifierLooksTamperedWith(action.id)) {
        failures.push("id looks like it carries a secret value (security review L1)");
      }
      if (
        containsSecuritySolicitation(action.target) ||
        containsSecuritySolicitation(action.reason)
      ) {
        failures.push(
          "target or reason asks for, or steers toward, a restricted target - an access code, " +
            "PIN, password, keypad, mail, a document, an ID or a screen (security review M2)",
        );
      }
    }

    if (action.type === "ask_user") {
      if (identifierLooksTamperedWith(action.id) || identifierLooksTamperedWith(action.aboutRef)) {
        failures.push("id or aboutRef looks like it carries a secret value (security review L1)");
      }
      if (
        containsSecuritySolicitation(action.question) ||
        action.options.some((option) => containsSecuritySolicitation(option))
      ) {
        failures.push(
          "question or options ask for a restricted target - an access code, PIN, password, " +
            "keypad, mail, a document, an ID or a screen (security review M2)",
        );
      }
    }

    if (failures.length > 0) {
      rejectedActions.push({
        description: `action ${index} (${describeAction(action)})`,
        passed: false,
        reason: failures.join("; "),
        actionIndices: [index],
      });
      return;
    }
    if (action.type === "propose_item") {
      if (action.refines && known.get(action.refines) === "proposed") known.delete(action.refines);
      known.set(action.ref, "proposed");
    }
    survivingActions.push(action);
  });

  return { survivingActions, rejectedActions };
}

/** Security review review: a seen propose_item's confidence below this is flagged (never
 * dropped) for the human reviewer - chosen as the midpoint of the 0-1 confidence scale, the same
 * "a guess vs. reasonably sure" split point the model's own confidence field is documented to
 * mean (schemas/ai/WalkthroughProposeItemAction.schema.json: "0 (a guess) to 1 (certain)"). */
const LOW_CONFIDENCE_THRESHOLD = 0.4;

/** A refined quantity at least this many times larger or smaller than the known item's previous
 * quantity is flagged as a sharp jump. 3x in either direction is well outside an ordinary
 * recount correction (for example 2 boxes becoming 3 after a closer look) while still catching a
 * real miscount (for example 2 becoming 20). */
const QUANTITY_JUMP_FACTOR = 3;

function matchesPrior(
  action: Extract<WalkthroughAction, { type: "propose_item" }>,
  priors: InventoryPriorsTable,
): { volumeOk: boolean; weightOk: boolean; source: string; scaled: ReturnType<typeof scaleRange> } {
  const prior = matchPriorRange({ label: action.label, category: action.category }, priors);
  const scaled = scaleRange(prior.range, action.quantity);
  return {
    volumeOk: rangesOverlap([action.volume.lowCuFt, action.volume.highCuFt], scaled.volumeCuFt),
    weightOk: rangesOverlap([action.weight.lowLb, action.weight.highLb], scaled.weightLb),
    source: prior.source,
    scaled,
  };
}

/**
 * Soft plausibility flags for `survivingActions` (already hard-checked): volume/weight far
 * outside the category prior, a sharp quantity jump on a `refines`, and a low-confidence `seen`
 * item. `actionIndices` points at `survivingActions`' own indices - the array the response
 * actually returns - so the app can resolve a flag directly.
 */
export function checkWalkthroughSoftFlags(
  survivingActions: readonly WalkthroughAction[],
  input: Pick<WalkthroughStepInput, "knownItems">,
  priors: InventoryPriorsTable,
): WalkthroughCheck[] {
  const flags: WalkthroughCheck[] = [];
  const quantities = new Map(input.knownItems.map((item) => [item.ref, item.quantity]));

  survivingActions.forEach((action, index) => {
    if (action.type !== "propose_item") return;
    const description = `action ${index} (${describeAction(action)})`;

    const { volumeOk, weightOk, source, scaled } = matchesPrior(action, priors);
    if (!volumeOk || !weightOk) {
      const reasons: string[] = [];
      if (!volumeOk) {
        reasons.push(
          `volume ${action.volume.lowCuFt}-${action.volume.highCuFt} ft^3 does not overlap the typical ${scaled.volumeCuFt[0]}-${scaled.volumeCuFt[1]} ft^3 ('${source}' prior x${action.quantity})`,
        );
      }
      if (!weightOk) {
        reasons.push(
          `weight ${action.weight.lowLb}-${action.weight.highLb} lb does not overlap the typical ${scaled.weightLb[0]}-${scaled.weightLb[1]} lb ('${source}' prior x${action.quantity})`,
        );
      }
      flags.push({
        description: `${description}: plausibility`,
        passed: false,
        reason: reasons.join("; "),
        actionIndices: [index],
      });
    }

    if (action.basis === "seen" && action.confidence < LOW_CONFIDENCE_THRESHOLD) {
      flags.push({
        description: `${description}: low confidence`,
        passed: false,
        reason: `confidence ${action.confidence} is below ${LOW_CONFIDENCE_THRESHOLD} for a "seen" item`,
        actionIndices: [index],
      });
    }

    const previous = quantities.get(action.refines ?? action.ref);
    if (previous !== undefined && previous > 0) {
      const ratio = action.quantity / previous;
      if (ratio >= QUANTITY_JUMP_FACTOR || ratio <= 1 / QUANTITY_JUMP_FACTOR) {
        flags.push({
          description: `${description}: quantity jump on refines`,
          passed: false,
          reason: `quantity ${action.quantity} is a ${ratio.toFixed(1)}x change from the known item's quantity ${previous}`,
          actionIndices: [index],
        });
      }
    }
    quantities.set(action.ref, action.quantity);
  });

  return flags;
}

/** True when `actions` was non-empty but every single one failed a hard check - the degenerate
 * case where "reject the action, not the step" would otherwise return a step with zero actions
 * at all. Used by tasks/walkthrough-step.ts's `verify()` to escalate only in that case, never for
 * an ordinary partial rejection. */
export function allActionsRejected(
  rawActionCount: number,
  result: WalkthroughHardCheckResult,
): boolean {
  return rawActionCount > 0 && result.survivingActions.length === 0;
}
