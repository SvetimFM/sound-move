/**
 * Which model answers each task, and the wiring the gateway needs. Model ids live only here and in
 * the adapters' price tables (docs/architecture/ai-layer.md, "Router").
 *
 * Homer runs on open models hosted by Adaption. Each task's order comes from the live evals in
 * packages/evals/reports, summed up in docs/architecture/ai-layer.md ("Which model does what").
 * The second candidate is always from another family, so one bad release or one retired model
 * can't take a task down.
 */
import { AdaptionAdapter } from "./adaption-adapter";
import { AnthropicAdapter } from "./anthropic-adapter";
import { validateRouterConfig } from "./router-config";
import { boxContentsStep } from "./tasks/box-contents-step";
import { classifyDocument } from "./tasks/classify-document";
import { extractQuote } from "./tasks/extract-quote";
import { extractRentalReservation } from "./tasks/extract-rental-reservation";
import { inventoryFromCapture } from "./tasks/inventory-from-capture";
import { moverCheck } from "./tasks/mover-check";
import { packingGuidance } from "./tasks/packing-guidance";
import { planPacking } from "./tasks/plan-packing";
import { walkthroughStep } from "./tasks/walkthrough-step";
import type { Candidate, Effort, ModelAdapter, RouterConfig, RunDeps } from "./types";

const adaption = (model: string, effort?: Effort): Candidate =>
  effort ? { adapter: "adaption", model, effort } : { adapter: "adaption", model };

export const defaultRouterConfig: RouterConfig = {
  classify_document: [adaption("gemma-4-31b-it"), adaption("qwen3.5-397b")],
  extract_quote: [adaption("qwen4-35b-a3b"), adaption("gemma-4-31b-it")],
  extract_rental_reservation: [adaption("deepseek-v4.1-flash-1017"), adaption("glm-5.2")],
  mover_check: [adaption("deepseek-v4.1-flash-1017"), adaption("gemma-4-31b-it")],
  inventory_from_capture: [adaption("qwen4-35b-a3b"), adaption("deepseek-v4.1-flash-1017")],
  walkthrough_step: [adaption("qwen4-35b-a3b"), adaption("gemma-4-31b-it")],
  box_contents_step: [adaption("gemma-4-31b-it"), adaption("qwen4-35b-a3b")],
  packing_guidance: [adaption("gemma-4-31b-it"), adaption("qwen4-35b-a3b")],
  plan_packing: [adaption("qwen4-35b-a3b"), adaption("gemma-4-31b-it")],
};

/**
 * Tasks whose receipt the iPhone checks before it keeps an answer. Its rule for a model's name
 * (`WalkthroughStep.Receipt.serviceLabel`, and `packingAttempts` here) refuses anything that could
 * be a code or a phone number, and four digits in a row read as one: "deepseek-v4.1-flash-1017"
 * and "qwen3.5-397b" are refused. Until that rule changes on the device, routing one of these
 * tasks to such a model would throw away every good answer. test/router.test.ts holds the line.
 */
export const DEVICE_RECEIPT_TASKS = [
  "walkthrough_step",
  "box_contents_step",
  "packing_guidance",
  "plan_packing",
] as const;

// The config used when the only key is Anthropic's. Effort is set explicitly per candidate
// (claude-api skill) rather than left to each model's own
// default, and only on models that support the parameter at all - Haiku 4.5 rejects it, so its
// candidate below omits it (packages/ai/src/anthropic-adapter.ts sends `thinking`/`effort`
// together only when `effort` is set, so Haiku 4.5 gets neither). "low" is enough for the fast,
// cheap classification tier; "high" for the strong tier extract_quote runs on, including its own
// escalation candidate (docs/architecture/ai-layer.md, "Router": fast vs. strong tiers). Every
// candidate with an `effort` also needs `maxOutputTokens` headroom for thinking (which counts
// toward `max_tokens`) - see the task definitions in ./tasks/.
export const anthropicRouterConfig: RouterConfig = {
  classify_document: [
    { adapter: "anthropic", model: "claude-haiku-4-5" },
    { adapter: "anthropic", model: "claude-sonnet-5", effort: "low" },
  ],
  // Short, minimized booking lines. Keep candidates provisional until a measured eval.
  extract_rental_reservation: [
    { adapter: "anthropic", model: "claude-haiku-4-5" },
    { adapter: "anthropic", model: "claude-sonnet-5", effort: "low" },
  ],
  extract_quote: [
    { adapter: "anthropic", model: "claude-sonnet-5", effort: "high" },
    { adapter: "anthropic", model: "claude-opus-5-5", effort: "high" },
  ],
  // Vision tier (docs/briefs/phase-1c-inventory-task.md: "candidates Sonnet 5 then Opus 5.5,
  // with explicit thinking or effort settings").
  inventory_from_capture: [
    { adapter: "anthropic", model: "claude-sonnet-5", effort: "high" },
    { adapter: "anthropic", model: "claude-opus-5-5", effort: "high" },
  ],
  // Core 1 W1 (docs/briefs/core-1-guided-walkthrough.md): "a fast vision model first (Haiku
  // 4.5), with Sonnet 5 at low effort as the fallback. The eval decides." Steps must stay fast,
  // so the fallback uses "low" effort rather than extract_quote/inventory_from_capture's "high".
  box_contents_step: [
    { adapter: "anthropic", model: "claude-haiku-4-5" },
    { adapter: "anthropic", model: "claude-sonnet-5", effort: "low" },
  ],
  walkthrough_step: [
    { adapter: "anthropic", model: "claude-haiku-4-5" },
    { adapter: "anthropic", model: "claude-sonnet-5", effort: "low" },
  ],
  // Core 3 (docs/briefs/core-2-3-packing.md): a small, single-item text-plus-optional-photo
  // call, so "low" is enough - escalates to Opus 5.5 only on a structural range-order issue or a
  // provider failure, never on a judgment call (ADR-0009: soft checks are shown, not rejected).
  packing_guidance: [
    { adapter: "anthropic", model: "claude-sonnet-5", effort: "low" },
    { adapter: "anthropic", model: "claude-opus-5-5", effort: "low" },
  ],
  // Core 2a (docs/briefs/core-2-3-packing.md): the same vision-tier pairing, since this task
  // reasons over a whole household's inventory at once rather than a single document.
  plan_packing: [
    { adapter: "anthropic", model: "claude-sonnet-5", effort: "high" },
    { adapter: "anthropic", model: "claude-opus-5-5", effort: "high" },
  ],
  // Not measured yet: no Anthropic key existed when mover_check was built.
  mover_check: [
    { adapter: "anthropic", model: "claude-sonnet-5", effort: "low" },
    { adapter: "anthropic", model: "claude-opus-5-5", effort: "low" },
  ],
};

/** At least one key. Neither is required alone. */
export interface BuildRunDepsOptions {
  readonly adaptionApiKey?: string | null;
  readonly anthropicApiKey?: string | null;
}

/**
 * Exactly one provider per deployment: Adaption whenever its key is set, otherwise Anthropic.
 * Never one falling back to the other, because the app tells the household who reads their
 * paperwork before it is sent (docs/architecture/decisions/0023-provider-consent.md), and a quiet
 * switch to a second company would make that untrue.
 */
export function buildAdapters(options: BuildRunDepsOptions): Record<string, ModelAdapter> {
  const allowedPrivacy = ["A", "H", "S"] as const;
  if (options.adaptionApiKey) {
    return { adaption: new AdaptionAdapter({ apiKey: options.adaptionApiKey, allowedPrivacy }) };
  }
  if (options.anthropicApiKey) {
    return { anthropic: new AnthropicAdapter({ apiKey: options.anthropicApiKey, allowedPrivacy }) };
  }
  throw new Error("No model provider key: set ADAPTION_API_KEY, or ANTHROPIC_API_KEY");
}

/** Every task the gateway runs. Only what `validateRouterConfig` needs, since TypeScript can't
 * hold tasks with different input and output types in one array. */
export const registeredTasks = [
  classifyDocument,
  extractQuote,
  extractRentalReservation,
  moverCheck,
  inventoryFromCapture,
  walkthroughStep,
  boxContentsStep,
  packingGuidance,
  planPacking,
].map(({ name, privacy }) => ({ name, privacy }));

/**
 * Builds the real RunDeps the gateway passes to `runTask`, validating the router config against
 * the registered tasks and adapters first (docs/architecture/ai-layer.md, "Router": "Config
 * loading fails on an unknown task name, a task without candidates, an unknown adapter, any
 * adapter that accepts class E, or a task routed to an adapter that isn't allowed its class").
 */
export function buildRunDeps(options: BuildRunDepsOptions): RunDeps {
  const adapters = buildAdapters(options);
  const router = adapters.adaption ? defaultRouterConfig : anthropicRouterConfig;
  validateRouterConfig(registeredTasks, adapters, router);
  return { adapters, router };
}
