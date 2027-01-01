import type { Attempt, Candidate, ModelAdapter, RouterConfig, TaskDefinition } from "@homer/ai";
import { AllCandidatesFailedError } from "@homer/ai";
import { runEvalTask } from "./metered-adapter";
import type { CandidateReport, EvalCase, EvalReport, Scorer } from "./types";

export interface RunEvalDeps {
  readonly adapters: Readonly<Record<string, ModelAdapter>>;
  readonly admit?: (attempts: readonly Attempt[]) => boolean;
}

/**
 * Runs `task` over every case in `cases`, once per candidate in `candidates` - each candidate
 * run in isolation (a single-candidate router config), so the report compares candidates
 * head-to-head rather than only seeing whichever one runTask's own escalation happened to pick
 * (docs/architecture/ai-layer.md, "Evals": "Reports compare candidates on quality × cost ×
 * latency"). A case whose candidate exhausts its own repair attempt counts as a failure for
 * that candidate rather than stopping the whole eval.
 */
export async function runEval<I, O, E>(
  task: TaskDefinition<I, O>,
  cases: readonly EvalCase<I, E>[],
  candidates: readonly Candidate[],
  scorer: Scorer<O, E>,
  deps: RunEvalDeps,
): Promise<EvalReport> {
  const candidateReports: CandidateReport[] = [];

  for (const candidate of candidates) {
    const router: RouterConfig = { [task.name]: [candidate] };
    let totalScore = 0;
    let totalCostMicroUsd = 0;
    let totalLatencyMs = 0;
    let attemptCount = 0;
    let failures = 0;

    for (const evalCase of cases) {
      try {
        const result = await runEvalTask(task, evalCase.input, { adapters: deps.adapters, router });
        if (deps.admit && !deps.admit(result.attempts)) failures += 1;
        else totalScore += scorer(result.output, evalCase.expected).score;
        for (const attempt of result.attempts) {
          totalCostMicroUsd += attempt.costMicroUsd;
          totalLatencyMs += attempt.latencyMs;
          attemptCount += 1;
        }
      } catch (error) {
        failures += 1;
        // Correctness review 12: a candidate that ultimately fails still spent real money and
        // time on the attempts it made - AllCandidatesFailedError carries that attempt log, and
        // it must still count toward this candidate's totals, or a candidate that fails often
        // looks misleadingly cheap/fast in the report.
        if (error instanceof AllCandidatesFailedError) {
          for (const attempt of error.attempts) {
            totalCostMicroUsd += attempt.costMicroUsd;
            totalLatencyMs += attempt.latencyMs;
            attemptCount += 1;
          }
        }
      }
    }

    candidateReports.push({
      adapter: candidate.adapter,
      model: candidate.model,
      cases: cases.length,
      failures,
      averageScore: cases.length > 0 ? totalScore / cases.length : 0,
      totalCostMicroUsd,
      averageLatencyMs: attemptCount > 0 ? totalLatencyMs / attemptCount : 0,
    });
  }

  return { task: task.name, candidates: candidateReports };
}
