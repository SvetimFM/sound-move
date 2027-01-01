/**
 * A dedicated runner for inventory_from_capture, alongside the generic `runEval` and
 * extract_quote's own `runExtractQuoteEval` - this task's metrics (item recall/precision,
 * quantity accuracy, volume-range coverage, room-total coverage) don't fit the generic
 * `Scorer<O, E>` shape (one blended number), so they're computed directly here, the same reason
 * extract-quote-eval.ts gives for its own dedicated runner.
 */

import type { Candidate, ModelAdapter, RouterConfig } from "@homer/ai";
import { AllCandidatesFailedError, inventoryFromCapture } from "@homer/ai";
import type { InventoryFromCaptureInput } from "@homer/contracts";
import type { InventoryFromCaptureExpected } from "./inventory-scorers";
import { scoreInventoryFromCapture } from "./inventory-scorers";
import { runEvalTask } from "./metered-adapter";
import type { EvalCase } from "./types";

export interface InventoryFromCaptureCandidateReport {
  readonly adapter: string;
  readonly model: string;
  readonly cases: number;
  readonly failures: number;
  readonly averageItemRecall: number;
  readonly averageItemPrecision: number;
  readonly averageQuantityAccuracy: number;
  readonly averageVolumeRangeCoverage: number;
  readonly roomTotalCoverageRate: number;
  readonly totalCostMicroUsd: number;
  readonly averageLatencyMs: number;
}

export interface InventoryFromCaptureEvalReport {
  readonly task: "inventory_from_capture";
  readonly candidates: readonly InventoryFromCaptureCandidateReport[];
}

export interface RunInventoryFromCaptureEvalDeps {
  readonly adapters: Readonly<Record<string, ModelAdapter>>;
}

export async function runInventoryFromCaptureEval(
  cases: readonly EvalCase<InventoryFromCaptureInput, InventoryFromCaptureExpected>[],
  candidates: readonly Candidate[],
  deps: RunInventoryFromCaptureEvalDeps,
): Promise<InventoryFromCaptureEvalReport> {
  const candidateReports: InventoryFromCaptureCandidateReport[] = [];

  for (const candidate of candidates) {
    const router: RouterConfig = { inventory_from_capture: [candidate] };
    let totalItemRecall = 0;
    let totalItemPrecision = 0;
    let totalQuantityAccuracy = 0;
    let totalVolumeRangeCoverage = 0;
    let roomTotalCoveredCount = 0;
    let totalCostMicroUsd = 0;
    let totalLatencyMs = 0;
    let attemptCount = 0;
    let failures = 0;

    for (const evalCase of cases) {
      try {
        const result = await runEvalTask(inventoryFromCapture, evalCase.input, {
          adapters: deps.adapters,
          router,
        });
        const scores = scoreInventoryFromCapture(result.output, evalCase.expected);
        totalItemRecall += scores.itemRecall;
        totalItemPrecision += scores.itemPrecision;
        totalQuantityAccuracy += scores.quantityAccuracy;
        totalVolumeRangeCoverage += scores.volumeRangeCoverage;
        if (scores.roomTotalCovered) roomTotalCoveredCount += 1;

        for (const attempt of result.attempts) {
          totalCostMicroUsd += attempt.costMicroUsd;
          totalLatencyMs += attempt.latencyMs;
          attemptCount += 1;
        }
      } catch (error) {
        failures += 1;
        // Correctness review 12 (packages/evals/src/run-eval.ts's identical fix): a candidate
        // that ultimately fails still spent real money and time on the attempts it made.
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
      // A failed case contributes 0 but still counts in the denominator - the same convention
      // run-eval.ts's averageScore and extract-quote-eval.ts's averageFieldScore both use.
      averageItemRecall: cases.length > 0 ? totalItemRecall / cases.length : 0,
      averageItemPrecision: cases.length > 0 ? totalItemPrecision / cases.length : 0,
      averageQuantityAccuracy: cases.length > 0 ? totalQuantityAccuracy / cases.length : 0,
      averageVolumeRangeCoverage: cases.length > 0 ? totalVolumeRangeCoverage / cases.length : 0,
      roomTotalCoverageRate: cases.length > 0 ? roomTotalCoveredCount / cases.length : 0,
      totalCostMicroUsd,
      averageLatencyMs: attemptCount > 0 ? totalLatencyMs / attemptCount : 0,
    });
  }

  return { task: "inventory_from_capture", candidates: candidateReports };
}
