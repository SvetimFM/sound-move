/**
 * A dedicated runner for extract_quote, alongside the generic `runEval` (used by classify_document,
 * whose output has nothing to verify spans against). extract_quote needs one metric `runEval`'s
 * generic `Scorer<O, E>` has no way to produce: span accuracy, which checks the *output's own*
 * citations against the source document (`checkSpans`), not against a hand-authored expected
 * value - so it is computed here, alongside the field-correctness scorer, in one pass per case
 * rather than forcing a second shared interface to grow a parameter only this task needs.
 */

import type { Candidate, ModelAdapter, RouterConfig } from "@homer/ai";
import { AllCandidatesFailedError, checkSpans, extractQuote } from "@homer/ai";
import type { DocumentText, QuoteExtraction } from "@homer/contracts";
import { runEvalTask } from "./metered-adapter";
import type { ExtractQuoteExpected } from "./scorers";
import { expectedWindow, extractQuoteFieldScorer, matchesWindow, stops } from "./scorers";
import type { EvalCase } from "./types";

export interface ExtractQuoteCandidateReport {
  readonly adapter: string;
  readonly model: string;
  readonly cases: number;
  readonly failures: number;
  readonly averageFieldScore: number;
  /** An empty denominator says nothing about the accuracy of citations. */
  readonly spanAccuracy: number | null;
  readonly givenSpans: number;
  readonly verifiedSpans: number;
  readonly expectedTotals: number;
  readonly supportedTotals: number;
  readonly incorrectVerifiedTotals: number;
  readonly expectedWindows: number;
  readonly exactWindows: number;
  readonly supportedWindows: number;
  readonly incorrectVerifiedWindows: number;
  readonly unexpectedWindows: number;
  readonly totalCostMicroUsd: number;
  readonly averageLatencyMs: number;
}

export interface ExtractQuoteEvalReport {
  readonly task: "extract_quote";
  readonly candidates: readonly ExtractQuoteCandidateReport[];
}

export interface RunExtractQuoteEvalDeps {
  readonly adapters: Readonly<Record<string, ModelAdapter>>;
}

export async function runExtractQuoteEval(
  cases: readonly EvalCase<DocumentText, ExtractQuoteExpected>[],
  candidates: readonly Candidate[],
  deps: RunExtractQuoteEvalDeps,
): Promise<ExtractQuoteEvalReport> {
  const candidateReports: ExtractQuoteCandidateReport[] = [];

  for (const candidate of candidates) {
    const router: RouterConfig = { extract_quote: [candidate] };
    let totalFieldScore = 0;
    let totalCostMicroUsd = 0;
    let totalLatencyMs = 0;
    let attemptCount = 0;
    let failures = 0;
    let verifiedSpans = 0;
    let givenSpans = 0;
    let exactWindows = 0,
      supportedWindows = 0,
      incorrectVerifiedWindows = 0,
      unexpectedWindows = 0;
    const expectedWindows = cases.reduce(
      (total, c) => total + stops.filter((s) => expectedWindow(c.expected, s) !== null).length,
      0,
    );
    let supportedTotals = 0,
      incorrectVerifiedTotals = 0;
    const expectedTotals = cases.filter((c) => c.expected.totalCents !== null).length;

    for (const evalCase of cases) {
      try {
        const result = await runEvalTask(extractQuote, evalCase.input, {
          adapters: deps.adapters,
          router,
        });
        totalFieldScore += extractQuoteFieldScorer(result.output, evalCase.expected).score;

        const spans =
          result.report?.spans ?? checkSpans(result.output as QuoteExtraction, evalCase.input.text);
        if (spans.some((c) => c.factPath === "total" && c.verified)) {
          const price = result.output.total?.value;
          if (price?.currency === "USD" && price.amountCents === evalCase.expected.totalCents)
            supportedTotals++;
          else incorrectVerifiedTotals++;
        }
        for (const stop of stops) {
          const key = `${stop}Window` as const;
          const reference = expectedWindow(evalCase.expected, stop);
          const stated = result.output[key]?.value ?? null;
          const correct = reference !== null && matchesWindow(stated, reference);
          if (correct) exactWindows++;
          if (!reference && stated) unexpectedWindows++;
          if (spans.some((x) => x.factPath === key && x.verified)) {
            if (correct) supportedWindows++;
            else incorrectVerifiedWindows++;
          }
        }
        for (const check of spans) {
          if (check.quote === null) continue; // no span given at all - excluded from the ratio
          givenSpans += 1;
          if (check.verified) verifiedSpans += 1;
        }

        for (const attempt of result.attempts) {
          totalCostMicroUsd += attempt.costMicroUsd;
          totalLatencyMs += attempt.latencyMs;
          attemptCount += 1;
        }
      } catch (error) {
        failures += 1;
        // Correctness review 12: see packages/evals/src/run-eval.ts's identical fix.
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
      averageFieldScore: cases.length > 0 ? totalFieldScore / cases.length : 0,
      spanAccuracy: givenSpans > 0 ? verifiedSpans / givenSpans : null,
      givenSpans,
      verifiedSpans,
      expectedTotals,
      supportedTotals,
      incorrectVerifiedTotals,
      expectedWindows,
      exactWindows,
      supportedWindows,
      incorrectVerifiedWindows,
      unexpectedWindows,
      totalCostMicroUsd,
      averageLatencyMs: attemptCount > 0 ? totalLatencyMs / attemptCount : 0,
    });
  }

  return { task: "extract_quote", candidates: candidateReports };
}
