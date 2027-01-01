/**
 * A dedicated runner for packing_guidance, alongside the generic `runEval` and the other tasks'
 * own dedicated runners - this task's rubric (packing-guidance-scorers.ts) produces several
 * independent fractions, not one blended number, so (like extract-quote-eval.ts and
 * inventory-from-capture-eval.ts) it is computed here directly rather than forcing the generic
 * `Scorer<O, E>` shape to grow a parameter only this task needs.
 */

import type { Candidate, ModelAdapter, RouterConfig } from "@homer/ai";
import { AllCandidatesFailedError, packingAttempts, packingGuidance } from "@homer/ai";
import type { PackingGuidanceInput } from "@homer/contracts";
import { runEvalTask } from "./metered-adapter";
import type { PackingGuidanceExpected } from "./packing-guidance-scorers";
import { scorePackingGuidance } from "./packing-guidance-scorers";
import type { EvalCase } from "./types";

export interface PackingGuidanceCandidateReport {
  readonly adapter: string;
  readonly model: string;
  readonly cases: number;
  readonly failures: number;
  readonly averageRequiredWarningsPresent: number;
  readonly averageStepsActionable: number;
  readonly noProhibitedAdviceRate: number;
  readonly hazardsFlaggedRate: number;
  readonly disassemblyMentionedRate: number;
  readonly totalCostMicroUsd: number;
  readonly averageLatencyMs: number;
}

export interface PackingGuidanceEvalReport {
  readonly task: "packing_guidance";
  readonly candidates: readonly PackingGuidanceCandidateReport[];
}

export interface RunPackingGuidanceEvalDeps {
  readonly adapters: Readonly<Record<string, ModelAdapter>>;
}

export async function runPackingGuidanceEval(
  cases: readonly EvalCase<PackingGuidanceInput, PackingGuidanceExpected>[],
  candidates: readonly Candidate[],
  deps: RunPackingGuidanceEvalDeps,
): Promise<PackingGuidanceEvalReport> {
  const candidateReports: PackingGuidanceCandidateReport[] = [];

  for (const candidate of candidates) {
    const router: RouterConfig = { packing_guidance: [candidate] };
    let totalRequiredWarningsPresent = 0;
    let totalStepsActionable = 0;
    let noProhibitedAdviceCount = 0;
    let hazardsFlaggedCount = 0;
    let disassemblyMentionedCount = 0;
    let totalCostMicroUsd = 0;
    let totalLatencyMs = 0;
    let attemptCount = 0;
    let failures = 0;

    for (const evalCase of cases) {
      try {
        const result = await runEvalTask(packingGuidance, evalCase.input, {
          adapters: deps.adapters,
          router,
        });
        for (const attempt of result.attempts) {
          totalCostMicroUsd += attempt.costMicroUsd;
          totalLatencyMs += attempt.latencyMs;
          attemptCount += 1;
        }
        if (!packingAttempts(result.attempts, "packing_guidance")) {
          failures += 1;
          continue;
        }
        const scores = scorePackingGuidance(result.output, evalCase.expected);
        totalRequiredWarningsPresent += scores.requiredWarningsPresent;
        totalStepsActionable += scores.stepsActionable;
        if (scores.noProhibitedAdvice === 1) noProhibitedAdviceCount += 1;
        if (scores.hazardsFlagged === 1) hazardsFlaggedCount += 1;
        if (scores.disassemblyMentioned === 1) disassemblyMentionedCount += 1;
      } catch (error) {
        failures += 1;
        // Same fix as every other dedicated runner here (run-eval.ts's identical comment): a
        // candidate that ultimately fails still spent real money and time on the attempts it made.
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
      averageRequiredWarningsPresent:
        cases.length > 0 ? totalRequiredWarningsPresent / cases.length : 0,
      averageStepsActionable: cases.length > 0 ? totalStepsActionable / cases.length : 0,
      noProhibitedAdviceRate: cases.length > 0 ? noProhibitedAdviceCount / cases.length : 0,
      hazardsFlaggedRate: cases.length > 0 ? hazardsFlaggedCount / cases.length : 0,
      disassemblyMentionedRate: cases.length > 0 ? disassemblyMentionedCount / cases.length : 0,
      totalCostMicroUsd,
      averageLatencyMs: attemptCount > 0 ? totalLatencyMs / attemptCount : 0,
    });
  }

  return { task: "packing_guidance", candidates: candidateReports };
}
