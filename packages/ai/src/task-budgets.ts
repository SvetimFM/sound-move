/**
 * Per-task time budgets (docs/architecture/ai-layer.md, "Cancellation and budgets"). `runTask`
 * creates one `AbortSignal.timeout` per task invocation from this budget and threads it through
 * every candidate and repair attempt it makes for that call, so the whole call is bounded
 * regardless of how many candidates it escalates through.
 */

const DEFAULT_TASK_BUDGET_MS: Readonly<Record<string, number>> = {
  classify_document: 30_000,
  extract_quote: 120_000,
  extract_rental_reservation: 60_000,
  inventory_from_capture: 120_000,
  // Core 1 W1: steps must be fast (docs/briefs/core-1-guided-walkthrough.md) - a much tighter
  // ceiling than inventory_from_capture's one-shot 120s, sized for a 1-4 frame, low-effort-or-
  // less call plus one repair attempt.
  walkthrough_step: 20_000,
  box_contents_step: 20_000,
  // Core 3 (docs/briefs/core-2-3-packing.md): a small, single-item text-plus-optional-photo
  // call - budgeted like classify_document's own small, fast-tier call rather than the much
  // larger extract_quote/inventory_from_capture budgets.
  packing_guidance: 30_000,
  plan_packing: 120_000,
  // One document, a short answer, and a person waiting on it.
  mover_check: 60_000,
};

/** Used for any task name with no entry above and no env override - a generic safety net (not
 * "no budget at all") rather than a hard failure, so a new or ad hoc/test task still gets a real
 * ceiling instead of needing to pre-register one before it can run at all. */
const GENERIC_TASK_BUDGET_MS = 60_000;

function envKeyFor(taskName: string): string {
  return `TASK_BUDGET_MS_${taskName.toUpperCase()}`;
}

/**
 * The time budget for `taskName`, in milliseconds: an env override (`TASK_BUDGET_MS_<TASK_NAME>`,
 * e.g. `TASK_BUDGET_MS_EXTRACT_QUOTE`) when set to a positive finite number, else the task's
 * configured default, else a generic fallback.
 */
export function taskBudgetMs(
  taskName: string,
  env: Record<string, string | undefined> = process.env,
): number {
  const override = env[envKeyFor(taskName)];
  if (override !== undefined) {
    const parsed = Number(override);
    if (Number.isFinite(parsed) && parsed > 0) return parsed;
  }
  return DEFAULT_TASK_BUDGET_MS[taskName] ?? GENERIC_TASK_BUDGET_MS;
}
