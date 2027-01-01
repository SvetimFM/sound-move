// GENERATED FILE - do not edit.
// Source: schemas/gateway/GatewayAttempt.schema.json

import type { GatewayAttemptOutcome } from "./GatewayAttemptOutcome";

/** One router candidate's full attempt at a task, as returned to the app (docs/architecture/ai-layer.md, "Cost and latency accounting"). The app records these per move; the gateway itself stores nothing (ADR-0007). */
export interface GatewayAttempt {
  /** The task's name (for example "extract_quote"). */
  task: string;
  /** The version of the task definition that ran. */
  taskVersion: string;
  /** The id of the provider adapter used (for example "anthropic"). */
  adapter: string;
  /** The model id the router chose for this attempt (for example "claude-sonnet-5"). */
  model: string;
  /** Input tokens consumed by this attempt, summed across its repair call if it made one. */
  inputTokens: number;
  /** Output tokens produced by this attempt, summed across its repair call if it made one. */
  outputTokens: number;
  /** This attempt's cost in micro-USD (1/1,000,000 of a US dollar), summed across its repair call if it made one. */
  costMicroUsd: number;
  /** This attempt's wall-clock latency in milliseconds, summed across its repair call if it made one. */
  latencyMs: number;
  /** How this attempt ended. */
  outcome: GatewayAttemptOutcome;
}
