/** One case in a task's eval corpus: a known input and the output it should produce. */
export interface EvalCase<I, E> {
  readonly id: string;
  readonly input: I;
  readonly expected: E;
}

export interface ScoreResult {
  readonly score: number;
  readonly notes?: string;
}

/** Compares a task's real output against a case's expected output. Pure: no IO, no model calls. */
export type Scorer<O, E> = (output: O, expected: E) => ScoreResult;

/** One router candidate's aggregate performance over a corpus (docs/architecture/ai-layer.md, "Evals"). */
export interface CandidateReport {
  readonly adapter: string;
  readonly model: string;
  readonly cases: number;
  readonly failures: number;
  readonly averageScore: number;
  readonly totalCostMicroUsd: number;
  readonly averageLatencyMs: number;
}

export interface EvalReport {
  readonly task: string;
  readonly candidates: readonly CandidateReport[];
}
