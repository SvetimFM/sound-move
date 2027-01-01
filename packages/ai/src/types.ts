import type { VerificationReport } from "@homer/contracts";
import type { PrivacyClass } from "./privacy";

/**
 * A task's output schema, bundled into one self-contained document for a provider's
 * structured-output mechanism (docs/architecture/ai-layer.md, "Structured outputs and
 * verification"). `title` is the schema's title in @homer/contracts, used only for logging; an
 * adapter sends `schema` itself, already $ref-inlined and stripped of keywords that provider
 * doesn't support (see packages/ai/src/schema-bundle.ts). Ajv validation of the raw response
 * against the full, un-stripped schema still enforces everything regardless of what an adapter
 * does with this.
 */
export interface BundledSchema {
  readonly title: string;
  readonly schema: Record<string, unknown>;
}

/** How much effort a model should put into its response (the claude-api skill's `output_config.
 * effort`). Not every model supports every level (or the parameter at all) - set per router
 * candidate (packages/ai/src/router-config.ts) for models that support it; omitted for models
 * that don't (an adapter must not send it to a model that rejects it). */
export type Effort = "low" | "medium" | "high" | "xhigh" | "max";

/**
 * One base64-encoded image attached to a ModelRequest (docs/architecture/ai-layer.md's "vision"
 * tier, `inventory_from_capture`). `mediaType` is the literal string the provider's own image
 * content block expects (the claude-api skill: `source.media_type`) - only JPEG is supported in
 * this phase, since the app converts any HEIC source before it reaches the gateway and the
 * provider's vision input does not take HEIC directly. `data` is base64 with no "data:" URL
 * prefix, matching `schemas/ai/InventoryFromCaptureImage.schema.json#/properties/data`.
 */
export interface ImageAttachment {
  readonly mediaType: "image/jpeg";
  readonly data: string;
}

/**
 * What a task sends to a model: instructions (`system`), the untrusted document/content
 * (`prompt`), any image attachments, the bundled output schema to request structured output
 * against, and a cap on output tokens. Model-agnostic; `runTask` adds a concrete `model`,
 * `effort` and `signal` only when it actually calls an adapter (docs/architecture/ai-layer.md,
 * "Prompt structure": instructions in `system`, untrusted content in the user turn).
 */
export interface ModelRequest {
  /** Model instructions - never untrusted document content (security review L3). Optional only
   * for tests that exercise runTask's mechanics without a real task; every real task sets it. */
  readonly system?: string;
  readonly prompt: string;
  /** Images to send alongside `prompt` (vision tasks only). An adapter that doesn't support
   * images must reject a non-empty list rather than silently drop it. */
  readonly attachments?: readonly ImageAttachment[];
  readonly responseSchema?: BundledSchema;
  readonly maxOutputTokens?: number;
}

/** What a model call returned, and what it cost. */
export interface ModelResponse {
  readonly outputText: string;
  readonly inputTokens: number;
  readonly outputTokens: number;
  readonly costMicroUsd: number;
  readonly latencyMs: number;
}

export interface VerificationIssue {
  readonly code: string;
  readonly message: string;
}

/**
 * One task feature code can run: `runTask(extractQuote, input, deps)`. Feature code never
 * imports a provider SDK or names a model directly (docs/architecture/ai-layer.md, "Tasks").
 */
export interface TaskDefinition<I, O> {
  readonly name: string;
  /** Bumped when the prompt or output schema changes. */
  readonly version: string;
  /** A schema title in packages/contracts, used to validate the model's output. */
  readonly outputSchema: string;
  /** The most sensitive data class this task's input may contain; gates which adapters may run it. */
  readonly privacy: PrivacyClass;
  buildRequest(input: I): ModelRequest;
  /**
   * Deterministic checks that run after schema validation and decide whether to escalate to the
   * next router candidate (docs/architecture/ai-layer.md, "Structured outputs and verification").
   * Performance (M3): this must not itself scan the source document (e.g. via a span check) -
   * `runTask` already builds the full VerificationReport once per attempt via `buildReport` and
   * applies `verifiedSpanRatioFloor` separately, so `verify` only needs arithmetic/date-shaped,
   * `output`-only checks.
   */
  verify?(output: O, input: I): VerificationIssue[];
  /** Builds the full VerificationReport (spans, arithmetic, dates) for this task's output, once
   * per attempt (performance M3: "the report is built once per request") - its result is reused
   * both for `verifiedSpanRatioFloor` and, via `TaskResult.report`, by the caller's response
   * envelope, instead of being recomputed. Omitted for tasks with nothing to verify. */
  buildReport?(output: O, input: I): VerificationReport;
  /** Escalate to the next router candidate when the verified-span ratio (verified spans / spans
   * actually given, from `buildReport`'s result) falls below this floor (security review,
   * "Escalation policy"). Omitted for tasks with no spans to rate. */
  readonly verifiedSpanRatioFloor?: number;
}

/** A provider integration. Only the router config and runTask touch adapters directly. */
export interface ModelAdapter {
  readonly id: string;
  readonly allowedPrivacy: readonly PrivacyClass[];
  generate(
    request: ModelRequest & { model: string; effort?: Effort; signal?: AbortSignal },
  ): Promise<ModelResponse>;
}

export interface Candidate {
  readonly adapter: string;
  readonly model: string;
  /** How much effort this candidate's model should spend (claude-api skill; set explicitly per
   * candidate rather than relying on a model's own default - see packages/ai/src/
   * anthropic-adapter.ts). Omitted for models that don't support the parameter. */
  readonly effort?: Effort;
  readonly maxCostUsd?: number;
  readonly maxLatencyMs?: number;
}

/** Task name -> an ordered list of candidates. Model ids live only here (docs/architecture/ai-layer.md, "Router"). */
export type RouterConfig = Record<string, Candidate[]>;

export type AttemptOutcome =
  | "valid"
  | "repaired"
  | "escalated"
  | "failed"
  /** Schema-valid output whose arithmetic/date checks or span-verification ratio didn't pass, on
   * the last candidate with nowhere left to escalate to - returned anyway (not discarded), with
   * the mismatch visible in the report, as a document inconsistency rather than a hard failure
   * (security review, "Escalation policy"). */
  | "inconsistent";

/** One router candidate's full attempt at a task, including its repair call if it made one. */
export interface Attempt {
  readonly task: string;
  readonly taskVersion: string;
  readonly adapter: string;
  readonly model: string;
  readonly inputTokens: number;
  readonly outputTokens: number;
  readonly costMicroUsd: number;
  readonly latencyMs: number;
  readonly outcome: AttemptOutcome;
}

export interface RunDeps {
  readonly adapters: Readonly<Record<string, ModelAdapter>>;
  readonly router: RouterConfig;
}

export interface TaskResult<O> {
  readonly output: O;
  readonly attempts: readonly Attempt[];
  /** The full VerificationReport for `output`, when the task declares `buildReport` - built once
   * (performance M3), so callers should use this instead of recomputing it. */
  readonly report?: VerificationReport;
}
