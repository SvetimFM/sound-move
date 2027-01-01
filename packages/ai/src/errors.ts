import type { PrivacyClass } from "./privacy";
import type { Attempt } from "./types";

/** Tokens, cost and latency already billed by an earlier call within the same attempt, before an
 * AdapterError was raised (security review N5: "when a timeout or retryable error hits a repair
 * call, record the first call's billed tokens and cost in the attempt"). Usually zero for an error
 * raised by an adapter's own `generate()`, except when the provider billed the failed call too (an
 * answer cut off at the output cap); run-task.ts's `attemptCandidate` adds the cost of a first call
 * that already succeeded before a *second* (repair) call to the same candidate failed. */
export interface PartialAttemptCost {
  readonly inputTokens: number;
  readonly outputTokens: number;
  readonly costMicroUsd: number;
  readonly latencyMs: number;
}

export const ZERO_PARTIAL_COST: PartialAttemptCost = {
  inputTokens: 0,
  outputTokens: 0,
  costMicroUsd: 0,
  latencyMs: 0,
};

/** Thrown by runTask when every router candidate for a task failed. Carries the full attempt
 * log so the caller (and evals) can see exactly what each candidate returned. */
export class AllCandidatesFailedError extends Error {
  readonly task: string;
  readonly attempts: readonly Attempt[];

  constructor(task: string, attempts: readonly Attempt[]) {
    super(`All router candidates for task "${task}" failed (${attempts.length} attempt(s))`);
    this.name = "AllCandidatesFailedError";
    this.task = task;
    this.attempts = attempts;
  }
}

/** Thrown by validateRouterConfig when the router config has an entry for a task name that
 * isn't in the registered task list (docs/architecture/ai-layer.md, "Router"). Usually a typo or
 * a stale entry left behind after a task was renamed or removed. */
export class UnknownRouterTaskError extends Error {
  readonly taskName: string;

  constructor(taskName: string) {
    super(`Router config has an entry for "${taskName}", which is not a registered task`);
    this.name = "UnknownRouterTaskError";
    this.taskName = taskName;
  }
}

/** Thrown by validateRouterConfig when a registered task has no router candidates at all
 * (either no entry, or an empty list) - it could never actually run. */
export class TaskWithoutCandidatesError extends Error {
  readonly task: string;

  constructor(task: string) {
    super(`Task "${task}" has no router candidates configured`);
    this.name = "TaskWithoutCandidatesError";
    this.task = task;
  }
}

/**
 * Thrown by runTask when a task's own AbortSignal (its per-task time budget - docs/architecture/
 * ai-layer.md, "Cancellation and budgets") fires, whether checked proactively before a call or
 * surfaced through an aborted in-flight provider call. Distinct from AllCandidatesFailedError:
 * the task ran out of its OWN time budget, not out of candidates to try, so trying another
 * candidate would not help - the caller (the gateway) maps this to a timeout response.
 */
export class TaskTimeoutError extends Error {
  readonly task: string;
  readonly attempts: readonly Attempt[];

  constructor(task: string, attempts: readonly Attempt[]) {
    super(`Task "${task}" exceeded its time budget (${attempts.length} attempt(s) made)`);
    this.name = "TaskTimeoutError";
    this.task = task;
    this.attempts = attempts;
  }
}

/** Thrown by validateRouterConfig when a candidate names an adapter id that isn't registered. */
export class UnknownAdapterError extends Error {
  readonly task: string;
  readonly adapter: string;

  constructor(task: string, adapter: string) {
    super(`Task "${task}" routes to adapter "${adapter}", which is not registered`);
    this.name = "UnknownAdapterError";
    this.task = task;
    this.adapter = adapter;
  }
}

/** Thrown by validateRouterConfig when a registered adapter declares "E" (ephemeral secrets) in
 * `allowedPrivacy`. Class E is never sent to a model at all (docs/architecture/ai-layer.md, "Data
 * handling with providers"), so no adapter may even claim to accept it. */
export class AdapterAllowsClassEError extends Error {
  readonly adapter: string;

  constructor(adapter: string) {
    super(
      `Adapter "${adapter}" declares "E" (ephemeral secrets) in allowedPrivacy; class E must never be sent to a model`,
    );
    this.name = "AdapterAllowsClassEError";
    this.adapter = adapter;
  }
}

/** Thrown by validateRouterConfig when a task's own `privacy` is class E: a task's input may
 * never be allowed to contain ephemeral secrets in the first place. */
export class TaskPrivacyClassEError extends Error {
  readonly task: string;

  constructor(task: string) {
    super(`Task "${task}" has privacy class "E"; a task's input may never be class E`);
    this.name = "TaskPrivacyClassEError";
    this.task = task;
  }
}

/**
 * Thrown by a ModelAdapter's generate() when the call to the provider itself did not succeed
 * (as opposed to the model producing output that fails schema validation or verification, which
 * is reported through runTask's normal escalation path, not an exception). Provider-agnostic on
 * purpose: callers (runTask, services/gateway) branch on `retryable`, never on which provider
 * threw. An adapter should catch the provider SDK's own typed errors and rethrow one of these
 * with `retryable` set from the claude-api skill's error guidance (429 and >=500 and network
 * failures are retryable; 4xx request/auth/not-found errors are not).
 */
export class AdapterError extends Error {
  readonly adapter: string;
  readonly retryable: boolean;
  /** Security review N5 - see `PartialAttemptCost`. Defaults to all-zero, which is correct for a
   * call the provider didn't bill. */
  readonly partialCost: PartialAttemptCost;

  constructor(
    adapter: string,
    message: string,
    retryable: boolean,
    partialCost: PartialAttemptCost = ZERO_PARTIAL_COST,
  ) {
    super(`adapter "${adapter}": ${message}`);
    this.name = "AdapterError";
    this.adapter = adapter;
    this.retryable = retryable;
    this.partialCost = partialCost;
  }

  /** A copy of this error carrying additional already-billed cost from an earlier call in the
   * same attempt (run-task.ts's `attemptCandidate`, security review N5). Preserves the original
   * `message` exactly, rather than reconstructing it through the constructor (which would prepend
   * `adapter "...": ` a second time). */
  withPartialCost(partialCost: PartialAttemptCost): AdapterError {
    const copy = new AdapterError(this.adapter, "", this.retryable, partialCost);
    copy.message = this.message;
    return copy;
  }
}

/** Thrown by validateRouterConfig when a router config routes a task to an adapter not allowed
 * its privacy class. */
export class PrivacyGateError extends Error {
  readonly task: string;
  readonly adapter: string;
  readonly privacy: PrivacyClass;

  constructor(task: string, adapter: string, privacy: PrivacyClass) {
    super(
      `Task "${task}" has privacy class "${privacy}", which adapter "${adapter}" is not allowed to receive`,
    );
    this.name = "PrivacyGateError";
    this.task = task;
    this.adapter = adapter;
    this.privacy = privacy;
  }
}
