import type { VerificationReport } from "@homer/contracts";
import { validate } from "@homer/contracts";
import {
  AdapterError,
  AllCandidatesFailedError,
  PrivacyGateError,
  TaskTimeoutError,
  TaskWithoutCandidatesError,
  UnknownAdapterError,
} from "./errors";
import { taskBudgetMs } from "./task-budgets";
import type {
  Attempt,
  AttemptOutcome,
  Candidate,
  ModelAdapter,
  ModelRequest,
  ModelResponse,
  RunDeps,
  TaskDefinition,
  TaskResult,
  VerificationIssue,
} from "./types";

type Evaluation<O> =
  | { readonly ok: true; readonly value: O; readonly report: VerificationReport | undefined }
  | { readonly ok: false; readonly stage: "schema"; readonly issues: string[] }
  | {
      readonly ok: false;
      readonly stage: "verify";
      readonly issues: string[];
      readonly value: O;
      readonly report: VerificationReport | undefined;
    };

/** Escalate when the verified-span ratio (verified / given, facts with no span at all excluded
 * from both sides - matching packages/evals/src/extract-quote-eval.ts's own metric) falls below
 * the task's floor. `report` is the one `buildReport` already computed this attempt - no new
 * document scan happens here (performance M3). */
function ratioFloorIssue<I, O>(
  task: TaskDefinition<I, O>,
  report: VerificationReport | undefined,
): VerificationIssue | null {
  if (task.verifiedSpanRatioFloor === undefined || !report) return null;
  const given = report.spans.filter((check) => check.quote !== null);
  if (given.length === 0) return null;
  const verified = given.filter((check) => check.verified).length;
  const ratio = verified / given.length;
  if (ratio >= task.verifiedSpanRatioFloor) return null;
  return {
    code: "low_span_verification_ratio",
    message:
      "Recheck each cited field against the complete line on its original page. Omit values without clear support.",
  };
}

/**
 * Parses, schema-validates and (for a schema-valid result) runs `task.verify` plus the
 * span-ratio floor against one candidate's raw output text. `task.buildReport` runs at most once
 * here per call (performance M3: "the report is built once per request") and its result is
 * carried on the return value so neither `attemptCandidate` nor the caller need to rebuild it.
 */
function evaluateOutput<I, O>(
  task: TaskDefinition<I, O>,
  input: I,
  outputText: string,
): Evaluation<O> {
  let parsed: unknown;
  try {
    parsed = JSON.parse(outputText);
  } catch {
    // Parser errors can quote fragments of the failed answer. Only
    // authored guidance can go into the next request.
    return {
      ok: false,
      stage: "schema",
      issues: ["Return valid JSON only. Do not include commentary or formatting marks."],
    };
  }

  const validation = validate<O>(task.outputSchema, parsed);
  if (!validation.valid) {
    // A schema diagnostic can include a value or a key from the model.
    // Keep shape feedback bounded and independent of the answer.
    return {
      ok: false,
      stage: "schema",
      issues: [
        "Match the supplied schema. Check required fields, types and allowed choices. Leave out extra fields.",
      ],
    };
  }

  const report = task.buildReport ? task.buildReport(validation.data, input) : undefined;
  const verifyIssues = task.verify ? task.verify(validation.data, input) : [];
  const ratioIssue = ratioFloorIssue(task, report);
  const issues = ratioIssue ? [...verifyIssues, ratioIssue] : verifyIssues;

  if (issues.length > 0) {
    return {
      ok: false,
      stage: "verify",
      issues: [...new Set(issues.map((issue) => `${issue.code}: ${issue.message}`))],
      value: validation.data,
      report,
    };
  }

  return { ok: true, value: validation.data, report };
}

function buildRepairRequest(base: ModelRequest, issues: readonly string[]): ModelRequest {
  return {
    ...base,
    prompt: `${base.prompt}\n\nYour previous response failed validation. Fix these issues and return corrected output only:\n- ${issues.join("\n- ")}`,
  };
}

interface CandidateAttemptResult<O> {
  readonly output: O | undefined;
  readonly report: VerificationReport | undefined;
  readonly outcome: "valid" | "repaired" | "invalid";
  /** True when `output` is defined but came from a schema-valid attempt whose verify/ratio
   * checks didn't pass (an arithmetic/date/span-ratio issue) - as opposed to a schema or JSON
   * failure, which never has a usable `output` at all. */
  readonly inconsistent: boolean;
  readonly inputTokens: number;
  readonly outputTokens: number;
  readonly costMicroUsd: number;
  readonly latencyMs: number;
}

/**
 * generate -> parse -> validate -> (one repair attempt) -> verify, for one router candidate.
 * Cancellation (M1): `signal` is checked before every provider call (proactively, and again
 * after a caught exception, since the call may have aborted mid-flight); once it has fired this
 * throws TaskTimeoutError rather than returning a normal result, so `runTask`'s loop stops
 * entirely instead of spending the (nonexistent) remaining budget on further candidates.
 *
 * A provider-call failure (any AdapterError, from either the first or the repair call) is not
 * caught here at all - it propagates to `runTask`'s loop, which is the one place that knows
 * whether another candidate remains to decide between escalating and failing fast (escalation
 * policy: retryable - 429, 5xx, 529, a timed-out connection - escalates only when a next
 * candidate exists; anything else, or a retryable error with nothing left to try, fails fast).
 */
async function attemptCandidate<I, O>(
  task: TaskDefinition<I, O>,
  input: I,
  baseRequest: ModelRequest,
  adapter: ModelAdapter,
  candidate: Candidate,
  signal: AbortSignal,
): Promise<CandidateAttemptResult<O>> {
  let inputTokens = 0;
  let outputTokens = 0;
  let costMicroUsd = 0;
  let latencyMs = 0;
  const record = (response: ModelResponse): void => {
    inputTokens += response.inputTokens;
    outputTokens += response.outputTokens;
    costMicroUsd += response.costMicroUsd;
    latencyMs += response.latencyMs;
  };

  // Security review N5: "when a timeout or retryable error hits a repair call, record the first
  // call's billed tokens and cost in the attempt." `inputTokens`/`outputTokens`/`costMicroUsd`/
  // `latencyMs` above already hold whatever an earlier call *in this same attempt* billed (via
  // `record()`) by the time a later call in the same attempt fails - zero for the first call's
  // own proactive/abort check (nothing has been billed yet), correctly non-zero for the repair
  // call's checks once the first call already succeeded. One synthesized Attempt (outcome
  // "failed" - this candidate never produced usable output) carries that partial cost forward on
  // a TaskTimeoutError; an AdapterError carries it via `withPartialCost`.
  const partialAttempts = (): Attempt[] =>
    inputTokens > 0 || outputTokens > 0 || costMicroUsd > 0
      ? [
          {
            task: task.name,
            taskVersion: task.version,
            adapter: adapter.id,
            model: candidate.model,
            inputTokens,
            outputTokens,
            costMicroUsd,
            latencyMs,
            outcome: "failed",
          },
        ]
      : [];

  const call = async (request: ModelRequest): Promise<ModelResponse> => {
    if (signal.aborted) throw new TaskTimeoutError(task.name, partialAttempts());
    try {
      return await adapter.generate({
        ...request,
        model: candidate.model,
        ...(candidate.effort !== undefined ? { effort: candidate.effort } : {}),
        signal,
      });
    } catch (error) {
      if (signal.aborted) throw new TaskTimeoutError(task.name, partialAttempts());
      if (error instanceof AdapterError) {
        // An adapter can also know what the failed call itself cost: an answer cut off at the
        // output cap is billed in full. Added to the earlier calls, never replaced by them.
        throw error.withPartialCost({
          inputTokens: inputTokens + error.partialCost.inputTokens,
          outputTokens: outputTokens + error.partialCost.outputTokens,
          costMicroUsd: costMicroUsd + error.partialCost.costMicroUsd,
          latencyMs: latencyMs + error.partialCost.latencyMs,
        });
      }
      throw error;
    }
  };

  const first = await call(baseRequest);
  record(first);
  const firstResult = evaluateOutput(task, input, first.outputText);
  if (firstResult.ok) {
    return {
      output: firstResult.value,
      report: firstResult.report,
      outcome: "valid",
      inconsistent: false,
      inputTokens,
      outputTokens,
      costMicroUsd,
      latencyMs,
    };
  }

  const second = await call(buildRepairRequest(baseRequest, firstResult.issues));
  record(second);
  const secondResult = evaluateOutput(task, input, second.outputText);
  if (secondResult.ok) {
    return {
      output: secondResult.value,
      report: secondResult.report,
      outcome: "repaired",
      inconsistent: false,
      inputTokens,
      outputTokens,
      costMicroUsd,
      latencyMs,
    };
  }

  return {
    output: secondResult.stage === "verify" ? secondResult.value : undefined,
    report: secondResult.stage === "verify" ? secondResult.report : undefined,
    outcome: "invalid",
    inconsistent: secondResult.stage === "verify",
    inputTokens,
    outputTokens,
    costMicroUsd,
    latencyMs,
  };
}

/**
 * Tries a task's router candidates in order. Per candidate: generate -> parse -> validate
 * (against `task.outputSchema` via @homer/contracts) -> on failure, one repair attempt that
 * sends the validation (or verifier) issues back -> verify. The first candidate to produce
 * schema-valid, verified output wins and its output is returned. Every candidate tried is
 * recorded in the returned attempt log - adapter, model, tokens, cost in micro-USD, latency and
 * outcome - whether it succeeded or not (docs/architecture/ai-layer.md, "Router" and "Cost and
 * latency accounting"). A candidate that never produces valid output is "escalated" if another
 * candidate remains, or "failed" if it was the last one and the failure was schema/JSON-level
 * (unusable output); when the last candidate fails but did produce schema-valid output whose
 * arithmetic/date/span-ratio checks didn't pass, that output is returned anyway with outcome
 * "inconsistent" rather than being discarded (security review, "Escalation policy": "the output
 * with the mismatch in the report, as a document inconsistency"). The same holds for an earlier
 * candidate's schema-valid answer when every candidate after it is rate limited, runs out of time
 * or answers with something unusable: a later failure never throws away an answer we already have.
 * The answering candidate is always the last attempt in the log, so in that one case the log is
 * not in the order the calls were made.
 *
 * Cancellation and budgets (M1): one `AbortSignal.timeout`, sized from `task.name`'s configured
 * budget (packages/ai/src/task-budgets.ts), is created per call to `runTask` and shared across
 * every candidate and repair attempt made for it - once it fires, the loop stops and throws
 * TaskTimeoutError with whatever attempts were already made, instead of trying further
 * candidates against a budget that no longer exists.
 *
 * Security review L2: `options.signal`, when given, is combined with that per-task timeout via
 * `AbortSignal.any` - either one firing aborts the shared signal every candidate and repair call
 * receives. The gateway passes the HTTP request's own `AbortSignal` here (services/gateway/src/
 * app.ts), so a client disconnect stops an in-flight provider call immediately instead of only
 * once the task's own (much longer) time budget eventually expires.
 */
export interface RunTaskOptions {
  /** An additional signal to race against the task's own time budget (security review L2).
   * Combined via `AbortSignal.any`, not substituted - the task's own budget still applies even
   * when this signal never fires. */
  readonly signal?: AbortSignal;
}

export async function runTask<I, O>(
  task: TaskDefinition<I, O>,
  input: I,
  deps: RunDeps,
  options?: RunTaskOptions,
): Promise<TaskResult<O>> {
  const candidates = deps.router[task.name];
  if (!candidates || candidates.length === 0) {
    throw new TaskWithoutCandidatesError(task.name);
  }

  const baseRequest = task.buildRequest(input);
  const attempts: Attempt[] = [];
  const timeoutSignal = AbortSignal.timeout(taskBudgetMs(task.name));
  const signal = options?.signal ? AbortSignal.any([timeoutSignal, options.signal]) : timeoutSignal;

  let held: { result: CandidateAttemptResult<O>; attempt: Attempt } | undefined;
  const heldAnswer = (): TaskResult<O> | undefined => {
    // Nobody is waiting for an answer once the caller itself has gone.
    if (held?.result.output === undefined || options?.signal?.aborted) return undefined;
    const { attempt, result } = held;
    return {
      output: result.output as O,
      attempts: [
        ...attempts
          .filter((entry) => entry !== attempt)
          .map((entry): Attempt => ({ ...entry, outcome: "escalated" })),
        { ...attempt, outcome: "inconsistent" },
      ],
      ...(result.report !== undefined ? { report: result.report } : {}),
    };
  };
  const outOfTime = (): TaskResult<O> => {
    const answer = heldAnswer();
    if (answer) return answer;
    throw new TaskTimeoutError(task.name, attempts);
  };

  for (const [index, candidate] of candidates.entries()) {
    if (signal.aborted) return outOfTime();

    const adapter = deps.adapters[candidate.adapter];
    if (!adapter) {
      throw new UnknownAdapterError(task.name, candidate.adapter);
    }
    // Defense in depth (security review L6): re-checked on every call, not trusted from the
    // one-time validateRouterConfig check alone.
    if (!adapter.allowedPrivacy.includes(task.privacy)) {
      throw new PrivacyGateError(task.name, adapter.id, task.privacy);
    }

    const isLastCandidate = index === candidates.length - 1;

    let result: CandidateAttemptResult<O>;
    try {
      result = await attemptCandidate(task, input, baseRequest, adapter, candidate, signal);
    } catch (error) {
      if (error instanceof TaskTimeoutError) {
        // Security review N5: `error.attempts` carries at most one synthesized Attempt for the
        // candidate that was in flight when the budget expired, holding whatever a first call
        // already billed before a repair call timed out (run-task.ts's `partialAttempts()`) -
        // concatenated here, not discarded, so that cost is never silently lost.
        attempts.push(...error.attempts);
        return outOfTime();
      }
      if (error instanceof AdapterError) {
        // Escalation policy: a retryable provider failure (429, 5xx, 529, a timed-out
        // connection) moves on to the next candidate, if one exists. A non-retryable failure -
        // or a retryable one with nothing left to try - fails fast by propagating the original,
        // typed AdapterError, rather than folding it into a generic AllCandidatesFailedError.
        const usable = heldAnswer() !== undefined;
        if ((error.retryable && !isLastCandidate) || usable) {
          // Security review N5: `error.partialCost` holds the first call's billed tokens/cost
          // when it was a *repair* call that hit this retryable error, instead of the zeros a
          // fresh AdapterError (or a first-call failure) correctly carries.
          attempts.push({
            task: task.name,
            taskVersion: task.version,
            adapter: adapter.id,
            model: candidate.model,
            inputTokens: error.partialCost.inputTokens,
            outputTokens: error.partialCost.outputTokens,
            costMicroUsd: error.partialCost.costMicroUsd,
            latencyMs: error.partialCost.latencyMs,
            outcome: "escalated",
          });
          const answer = isLastCandidate || !error.retryable ? heldAnswer() : undefined;
          if (answer) return answer;
          continue;
        }
        // Security review fix round 2, item 2: `attempts` may already hold real, billed cost
        // from one or more earlier candidates this run escalated past before this one - the
        // terminal candidate - failed outright. A bare `throw error` would propagate only this
        // candidate's own `partialCost`, silently discarding every earlier candidate's cost the
        // instant it reaches the gateway (services/gateway/src/app.ts settles the spend-cap
        // reservation from exactly this field) - the same "cost must never be silently dropped"
        // rule `partialAttempts()`/`withPartialCost` exist for elsewhere in this file. Fold the
        // prior attempts' totals into the thrown error's partialCost instead.
        const priorCost = attempts.reduce(
          (totals, attempt) => ({
            inputTokens: totals.inputTokens + attempt.inputTokens,
            outputTokens: totals.outputTokens + attempt.outputTokens,
            costMicroUsd: totals.costMicroUsd + attempt.costMicroUsd,
            latencyMs: totals.latencyMs + attempt.latencyMs,
          }),
          { inputTokens: 0, outputTokens: 0, costMicroUsd: 0, latencyMs: 0 },
        );
        throw error.withPartialCost({
          inputTokens: error.partialCost.inputTokens + priorCost.inputTokens,
          outputTokens: error.partialCost.outputTokens + priorCost.outputTokens,
          costMicroUsd: error.partialCost.costMicroUsd + priorCost.costMicroUsd,
          latencyMs: error.partialCost.latencyMs + priorCost.latencyMs,
        });
      }
      throw error;
    }
    let outcome: AttemptOutcome;
    if (result.outcome !== "invalid") {
      outcome = result.outcome;
    } else if (isLastCandidate && result.inconsistent && result.output !== undefined) {
      outcome = "inconsistent";
    } else {
      outcome = isLastCandidate ? "failed" : "escalated";
    }

    const attempt: Attempt = {
      task: task.name,
      taskVersion: task.version,
      adapter: adapter.id,
      model: candidate.model,
      inputTokens: result.inputTokens,
      outputTokens: result.outputTokens,
      costMicroUsd: result.costMicroUsd,
      latencyMs: result.latencyMs,
      outcome,
    };
    attempts.push(attempt);
    // The first one is kept: candidates are listed best first.
    if (outcome === "escalated" && result.inconsistent) held ??= { result, attempt };

    if (
      result.output !== undefined &&
      (outcome === "valid" || outcome === "repaired" || outcome === "inconsistent")
    ) {
      return result.report !== undefined
        ? { output: result.output, attempts, report: result.report }
        : { output: result.output, attempts };
    }
  }

  if (signal.aborted) return outOfTime();
  const answer = heldAnswer();
  if (answer) return answer;
  throw new AllCandidatesFailedError(task.name, attempts);
}
