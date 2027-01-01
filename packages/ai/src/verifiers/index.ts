import type {
  DocumentText,
  InventoryCandidates,
  InventoryFromCaptureInput,
  InventoryVerificationReport,
  PackingPlan,
  PackingVerificationReport,
  PlanPackingInput,
  QuoteExtraction,
  VerificationReport,
  WalkthroughAction,
  WalkthroughStepInput,
  WalkthroughVerificationReport,
} from "@homer/contracts";
import type { BoxTypeHintsTable } from "../box-type-hints";
import { inventoryPriors } from "../inventory-priors";
import { checkArithmetic } from "./arithmetic";
import { checkDates } from "./dates";
import {
  checkDuplicates,
  checkImageReferences,
  checkPlausibility,
  checkQuantities,
  checkRangesOrdered,
} from "./inventory";
import { buildPackingVerificationReport as buildPackingVerificationReportImpl } from "./packing";
import { checkSpans } from "./spans";
import { checkWalkthroughSoftFlags, filterWalkthroughActions } from "./walkthrough";

export { ARITHMETIC_TOLERANCE_CENTS, checkArithmetic } from "./arithmetic";
export { checkDates } from "./dates";
export {
  checkDuplicates,
  checkImageReferences,
  checkPlausibility,
  checkQuantities,
  checkRangesOrdered,
  fuzzyLabelMatch,
  matchPriorRange,
  normalizeLabel,
  rangesOverlap,
  scaleRange,
} from "./inventory";
export {
  buildMoverCheckReport,
  checkMoverLookups,
  reviewedMoverPlan,
  verifiedMoverPlan,
} from "./mover-check";
export {
  checkFragileMixedWithHeavy,
  checkItemReferences,
  checkOversizedItems,
  checkRoomReferences,
  checkWeightLimits,
  indexItemsById,
} from "./packing";
export { checkPassages, checkSpans } from "./spans";
export {
  quoteContainsAmountCents,
  quoteContainsDate,
  quoteContainsExactDigits,
  quoteContainsNumber,
  quoteContainsText,
} from "./value-match";
export type { WalkthroughHardCheckResult } from "./walkthrough";
export {
  allActionsRejected,
  checkWalkthroughSoftFlags,
  filterWalkthroughActions,
} from "./walkthrough";

/** An empty VerificationReport, for tasks with nothing to check (classify_document's output has
 * no spans, arithmetic or dates at all). */
export const emptyVerificationReport: VerificationReport = { spans: [], arithmetic: [], dates: [] };

/**
 * Every deterministic check extract_quote's output gets, bundled into the VerificationReport
 * shape the gateway returns (docs/architecture/ai-layer.md, "Structured outputs and
 * verification"). Pure: no IO, no model calls - safe to call both from the task's own `verify`
 * (to decide whether to escalate to the next router candidate) and again by the gateway (to
 * build the response envelope for a result that already succeeded).
 */
export function buildQuoteVerificationReport(
  output: QuoteExtraction,
  input: DocumentText,
): VerificationReport {
  return {
    spans: checkSpans(output, input.text),
    arithmetic: checkArithmetic(output),
    dates: checkDates(output),
  };
}

/**
 * Every deterministic check inventory_from_capture's output gets, bundled into the
 * InventoryVerificationReport shape the gateway returns. Unlike `buildQuoteVerificationReport`,
 * this is not wired into `TaskDefinition.buildReport` (that slot is typed to the shared
 * spans/arithmetic/dates-shaped VerificationReport, which this task's checks don't fit - see
 * packages/ai/src/tasks/inventory-from-capture.ts's module note); the gateway route calls this
 * directly instead. Pure: no IO, no model calls, and (like the per-check functions it combines)
 * cheap enough to also be called a second time from `inventoryFromCapture.verify()` without a
 * performance concern (there is no document to re-scan, unlike extract_quote's spans).
 */
export function buildInventoryVerificationReport(
  output: InventoryCandidates,
  input: InventoryFromCaptureInput,
): InventoryVerificationReport {
  return {
    structuralChecks: [
      ...checkRangesOrdered(output.items),
      ...checkImageReferences(output.items, input.images.length),
      ...checkQuantities(output.items),
    ],
    plausibilityChecks: checkPlausibility(output.items, inventoryPriors),
    duplicateFlags: checkDuplicates(output.items),
  };
}

export interface WalkthroughStepFiltered {
  /** The actions that survived every hard check, in their original order - what the response's
   * `output.actions` is built from (after redaction also runs on top). */
  readonly survivingActions: readonly WalkthroughAction[];
  readonly report: WalkthroughVerificationReport;
}

/**
 * Runs every walkthrough_step check - hard (reject the action) then soft (flag a kept action) -
 * and returns both the surviving actions and the full WalkthroughVerificationReport in one call,
 * so a caller (the gateway route, or this task's own `verify()`) never has to run the hard-check
 * filter twice to get both. Pure: no IO, no model calls, like `buildInventoryVerificationReport`.
 */
export function buildWalkthroughVerificationReport(
  actions: readonly WalkthroughAction[],
  input: WalkthroughStepInput,
): WalkthroughStepFiltered {
  const { survivingActions, rejectedActions } = filterWalkthroughActions(actions, input);
  const flags = checkWalkthroughSoftFlags(survivingActions, input, inventoryPriors);
  return { survivingActions, report: { rejectedActions: [...rejectedActions], flags } };
}

/**
 * Every deterministic check plan_packing's output gets, bundled into the
 * PackingVerificationReport shape the gateway returns (docs/briefs/core-2-3-packing.md). Not
 * wired into `TaskDefinition.buildReport` for the same reason `buildInventoryVerificationReport`
 * isn't: that slot is typed to the shared spans/arithmetic/dates-shaped VerificationReport, which
 * this task's reference/limit checks don't fit (packages/ai/src/tasks/plan-packing.ts's module
 * note) - the gateway route calls this directly instead. Thin wrapper over
 * `packing.ts`'s own `buildPackingVerificationReport`, kept here only so every task's "build the
 * full report" function lives at the same import path, matching `buildQuoteVerificationReport`/
 * `buildInventoryVerificationReport` above.
 */
export function buildPackingVerificationReport(
  output: PackingPlan,
  input: PlanPackingInput,
  hints: BoxTypeHintsTable,
): PackingVerificationReport {
  return buildPackingVerificationReportImpl(output, input, hints);
}
