/**
 * Daily spend cap (security review M2 remainder): a per-gateway-*instance* running total of
 * recorded attempt cost - every attempt's `costMicroUsd`, partials included (security review N5:
 * a timeout or retryable error on a repair call still bills whatever the first call cost) - that
 * resets at the next UTC midnight. Once today's total reaches `capUsd`, task routes return 503
 * instead of starting another model call. This is a single instance's ceiling, not a global one:
 * a stateless gateway (ADR-0007) may run as more than one instance, and company-wide spend still
 * comes from the metadata logs (docs/architecture/ai-layer.md, "Cost and latency accounting") -
 * this is a backstop against one runaway instance, not a substitute for that visibility.
 */

/**
 * Security review L2: the most a single task invocation could plausibly cost, reserved against
 * the cap at admission (`DailySpendTracker.record`) before the task actually runs, then settled
 * back to its real cost once it finishes (`DailySpendTracker.settle`). Without a reservation,
 * `isExhausted()` only ever reflects *already-completed* attempts' recorded cost - a burst of
 * concurrent requests admitted together (the per-token concurrency limit in rate-limit.ts allows
 * several at once, and more than one caller token can run concurrently too) would all read the
 * cap as not-yet-exhausted and all proceed, cumulatively spending well past it before the first
 * one's actual cost is ever recorded. Reserving a pessimistic ceiling up front closes that
 * window; applies to every task route (`services/gateway/src/app.ts`'s `handleTask`, shared by
 * all three). Deliberately generous (two full candidate attempts, each with one repair call, at a
 * premium model) rather than tuned tightly - overshooting briefly blocks a little more traffic
 * right at the cap, which is the safe direction to be wrong in; undershooting would reopen the
 * same race this exists to close.
 */
const WORST_CASE_COST_MICRO_USD: Readonly<Record<string, number>> = {
  classify_document: 50_000, // $0.05 - Haiku/Sonnet, short text, no images
  extract_rental_reservation: 1_000_000, // capped document with up to two routes and one repair each
  extract_quote: 1_000_000, // $1.00 - up to Opus 5.5, long documents
  mover_check: 1_000_000, // the same documents, with a shorter answer
  inventory_from_capture: 2_000_000, // $2.00 - up to Opus 5.5, up to 10 images
  // $0.20 - low-effort candidates (packages/ai/src/router.ts), short text plus at most one
  // photo, up to two candidates each with one repair call (docs/briefs/core-2-3-packing.md).
  packing_guidance: 200_000,
  box_contents_step: 800_000, // up to four prepared images, with repair and fallback
  mover_check_try: 400_000, // the same for the 2,000 characters a visitor may type
  plan_packing: 5_000_000, // up to 200 inventory lines, two candidates with one repair each
};
/** Used for any task name with no entry above (a new or ad hoc/test task) - a generous generic
 * ceiling rather than zero, so a task that forgot to register its own figure still gets *some*
 * protection instead of silently reserving nothing. */
const GENERIC_WORST_CASE_COST_MICRO_USD = 1_000_000;

/** The per-task worst-case reservation, in micro-USD (security review L2). Exported so
 * `services/gateway/src/app.ts` can reserve it at admission and `DailySpendTracker.settle` can
 * net it back out once the task's actual cost is known. */
export function worstCaseCostMicroUsd(taskName: string): number {
  return WORST_CASE_COST_MICRO_USD[taskName] ?? GENERIC_WORST_CASE_COST_MICRO_USD;
}

export interface DailySpendTrackerOptions {
  readonly capUsd: number;
  /** Injectable clock, for deterministic tests. Defaults to `Date.now`. */
  readonly now?: () => number;
}

function utcMidnightAfter(nowMs: number): number {
  const date = new Date(nowMs);
  return Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate() + 1, 0, 0, 0, 0);
}

export class DailySpendTracker {
  private readonly capMicroUsd: number;
  private readonly now: () => number;
  private spentMicroUsd = 0;
  private resetAt: number;

  constructor(options: DailySpendTrackerOptions) {
    this.capMicroUsd = options.capUsd * 1_000_000;
    this.now = options.now ?? Date.now;
    this.resetAt = utcMidnightAfter(this.now());
  }

  private rollIfNeeded(): void {
    const nowMs = this.now();
    if (nowMs >= this.resetAt) {
      this.spentMicroUsd = 0;
      this.resetAt = utcMidnightAfter(nowMs);
    }
  }

  /** Atomically check and reserve the full estimate. A positive balance smaller
   * than this task's reservation may still be usable for a cheaper task. */
  tryReserve(costMicroUsd: number): number | null {
    this.rollIfNeeded();
    if (
      !Number.isSafeInteger(costMicroUsd) ||
      costMicroUsd <= 0 ||
      !Number.isFinite(this.capMicroUsd) ||
      this.spentMicroUsd + costMicroUsd > this.capMicroUsd
    )
      return null;
    this.spentMicroUsd += costMicroUsd;
    return this.resetAt;
  }

  /** True when today's recorded spend is already at or above the cap. Callers check this
   * *before* starting a new task, so an exhausted cap routes to 503 instead of starting another
   * model call. */
  isExhausted(): boolean {
    this.rollIfNeeded();
    return this.spentMicroUsd >= this.capMicroUsd;
  }

  /** Adds `costMicroUsd` (one attempt's recorded cost, partials included) to today's running
   * total. Also how a reservation (security review L2) is actually charged - call this with
   * `worstCaseCostMicroUsd(task.name)` at admission, before the task runs. Returns a key
   * identifying *which* day (which UTC-midnight-to-UTC-midnight window) the cost just landed in
   * (security review fix round 2, item 6) - callers that reserve now and settle later
   * (`services/gateway/src/app.ts`) must hold onto it and pass it back to `settle`, so the
   * reservation nets out against the day it was actually made in even if a UTC rollover happens
   * before the task finishes. */
  record(costMicroUsd: number): number {
    this.rollIfNeeded();
    this.spentMicroUsd += costMicroUsd;
    return this.resetAt;
  }

  /** Nets an earlier reservation back out against the task's real recorded cost (security
   * review L2) - call exactly once, after the task that reservation was made for finishes
   * (success or any error), with whatever `record` would otherwise have been called with as
   * `actualMicroUsd`, and the day key that same `record` call returned at admission.
   *
   * Security review fix round 2, item 6 ("midnight"): if today's window has already rolled over
   * since the reservation was made (`dayKey` no longer matches the current one), that earlier
   * day's total is already gone - netting the correction out against the *new* day's fresh total
   * would wrongly move it (for example a near-zero actual cost settled against a multi-dollar
   * reservation would show up as a large negative "spend" on the new day, effectively lifting
   * its cap). The correction is a no-op in that case; the reservation's effect on the day it was
   * actually made in is unchanged (that day already closed out at whatever it closed out at). */
  settle(reservedMicroUsd: number, actualMicroUsd: number, dayKey: number): void {
    this.rollIfNeeded();
    if (dayKey !== this.resetAt) return;
    this.spentMicroUsd += actualMicroUsd - reservedMicroUsd;
  }

  /** Today's recorded spend so far, in USD - for the 503's log line. */
  get spentUsd(): number {
    return this.spentMicroUsd / 1_000_000;
  }
}
