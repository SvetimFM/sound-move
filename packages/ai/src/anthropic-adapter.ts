/**
 * The Anthropic provider adapter (docs/architecture/ai-layer.md, "Router": "Start with one
 * provider adapter"). Built from the claude-api skill: model ids and pricing from its cached
 * model table, structured output via `output_config: { format: { type: "json_schema", schema } }`
 * on `client.messages.create` (the raw-JSON-Schema form of what the skill's `zodOutputFormat`
 * produces for Zod schemas - confirmed against the installed SDK's own
 * `JSONOutputFormat`/`OutputConfig` type declarations, since this is a raw-schema path the skill
 * only shows for Zod), and the most-specific-first typed-error chain from the skill's
 * "Error Handling" / error-codes guidance.
 *
 * Security review M5 ("no SDK leakage"), M1 ("cancellation and budgets") and N4 (same class of
 * bug, two more instances): the client is built with every option that could otherwise be
 * redirected or widened by an environment variable pinned to an explicit, literal value
 * (confirmed against the installed SDK's own client.ts: an omitted constructor option falls back
 * to reading an env var - `baseURL` to `ANTHROPIC_BASE_URL`, `logLevel` to `ANTHROPIC_LOG`,
 * `authToken` to `ANTHROPIC_AUTH_TOKEN` - but an *explicit* value short-circuits that read
 * entirely, which is the whole point of passing one here). `ANTHROPIC_CUSTOM_HEADERS` is the one
 * exception: the SDK reads it unconditionally into `defaultHeaders`, with no constructor option
 * to override or disable it, so it can't be pinned here at all - `services/gateway/src/env.ts`
 * instead refuses to start the gateway when it's set (N4).
 */
import Anthropic from "@anthropic-ai/sdk";
import { AdapterError } from "./errors";
import type { PrivacyClass } from "./privacy";
import type { Effort, ImageAttachment, ModelAdapter, ModelRequest, ModelResponse } from "./types";

/**
 * Micro-USD per token, by model id - from the claude-api skill's cached pricing table
 * ($/1M tokens; 1 micro-USD is 1/1,000,000 of a dollar, so the $/1M-token price and the
 * micro-USD/token price are the same number). Deliberately closed: routing to a model with no
 * entry here fails loudly instead of silently recording zero cost (docs/architecture/ai-layer.md,
 * "Cost and latency accounting"; CLAUDE.md's $5-per-Move-Pass spend target depends on this being
 * accurate).
 */
const PRICING_MICRO_USD_PER_TOKEN: Readonly<Record<string, { input: number; output: number }>> = {
  "claude-haiku-4-5": { input: 1, output: 5 },
  "claude-sonnet-5": { input: 2, output: 10 },
  "claude-opus-5-5": { input: 4, output: 20 },
};

const DEFAULT_MAX_OUTPUT_TOKENS = 4096;

// Defense in depth (docs/briefs/phase-1c-inventory-task.md: "Respect the per-request image count
// and size limits"): the gateway and schemas/ai/InventoryFromCaptureInput.schema.json already
// cap images at 10 and InventoryFromCaptureImage.data at 10,000,000 base64 characters before a
// request ever reaches this adapter, but any other caller of packages/ai (an eval script, a
// future task) goes through this same adapter too - these are a second, independent ceiling so
// an un-gated caller can't ask it to build an oversized request.
const MAX_IMAGE_ATTACHMENTS = 10;
const MAX_IMAGE_BASE64_CHARS = 10_000_000;

// Pinned so ANTHROPIC_BASE_URL can never redirect provider traffic (security review M5).
const ANTHROPIC_BASE_URL = "https://api.anthropic.com";
// 0 or 1 (security review M1) - a single SDK-level retry for idempotent transient failures,
// distinct from (and smaller than) runTask's own candidate-escalation retries.
const ANTHROPIC_MAX_RETRIES = 1;
// Comfortably above both configured per-task budgets (packages/ai/src/task-budgets.ts: 30s/120s)
// so our own AbortSignal is always what actually bounds a call, not this client-level ceiling.
const ANTHROPIC_CLIENT_TIMEOUT_MS = 150_000;

function toAdapterError(adapter: string, error: unknown): AdapterError {
  // Most-specific-first, as the claude-api skill's error-codes guidance requires: retryable
  // (429, >=500, network, a timed-out connection) must stay distinguishable from non-retryable
  // (4xx, and our own deliberate abort) so callers can decide whether retrying (or escalating to
  // the next router candidate) could ever help.
  if (error instanceof Anthropic.RateLimitError) {
    return new AdapterError(adapter, `rate limited (429): ${error.message}`, true);
  }
  if (error instanceof Anthropic.AuthenticationError) {
    return new AdapterError(adapter, `authentication failed (401): ${error.message}`, false);
  }
  if (error instanceof Anthropic.PermissionDeniedError) {
    return new AdapterError(adapter, `permission denied (403): ${error.message}`, false);
  }
  if (error instanceof Anthropic.NotFoundError) {
    return new AdapterError(adapter, `not found (404, bad model id?): ${error.message}`, false);
  }
  if (error instanceof Anthropic.BadRequestError) {
    return new AdapterError(adapter, `invalid request (400): ${error.message}`, false);
  }
  if (error instanceof Anthropic.InternalServerError) {
    // Covers every 5xx, including 529 ("overloaded") - Anthropic.InternalServerError's own
    // status type is `number`, not literally 500 (confirmed in the installed SDK's core/error.js
    // dispatcher: `status >= 500` is the only condition).
    return new AdapterError(
      adapter,
      `provider server error (${String(error.status)}): ${error.message}`,
      true,
    );
  }
  // APIUserAbortError and APIConnectionTimeoutError both extend APIConnectionError - check the
  // more specific user-abort case first, since it needs the opposite retryable verdict: it means
  // *our own* AbortSignal fired (runTask's per-task budget), not a provider/network hiccup, so
  // retrying or escalating to another candidate has no more time budget to do it in. runTask
  // re-checks `signal.aborted` itself and raises TaskTimeoutError directly in that case, but this
  // mapping keeps the adapter correct for any other caller too.
  if (error instanceof Anthropic.APIUserAbortError) {
    return new AdapterError(adapter, "request aborted (the caller's AbortSignal fired)", false);
  }
  if (error instanceof Anthropic.APIConnectionError) {
    // Includes APIConnectionTimeoutError (the SDK's own connection-level timeout) - a
    // provider/network-side timeout, unlike the user-abort case above.
    return new AdapterError(adapter, `connection failed: ${error.message}`, true);
  }
  if (error instanceof Anthropic.APIError) {
    return new AdapterError(
      adapter,
      `API error (status ${String(error.status)}): ${error.message}`,
      false,
    );
  }
  const message = error instanceof Error ? error.message : String(error);
  return new AdapterError(adapter, `unexpected error calling Anthropic: ${message}`, false);
}

/** One ImageAttachment as an Anthropic image content block (the claude-api skill's Vision
 * section: `{ type: "image", source: { type: "base64", media_type, data } }`). */
function toImageContentBlock(attachment: ImageAttachment): Anthropic.ImageBlockParam {
  return {
    type: "image",
    source: { type: "base64", media_type: attachment.mediaType, data: attachment.data },
  };
}

/** Builds the user turn's `content`: images first, then the prompt text last (the claude-api
 * skill's Vision examples put every image block before the text block that refers to them) -
 * as a plain string when there are no attachments, so a text-only task's request body is
 * unchanged from before image support existed (and its existing tests keep matching a plain
 * string, not a single-element content array). */
function buildUserContent(
  prompt: string,
  attachments: readonly ImageAttachment[],
): string | Anthropic.ContentBlockParam[] {
  if (attachments.length === 0) return prompt;
  return [...attachments.map(toImageContentBlock), { type: "text", text: prompt }];
}

export interface AnthropicAdapterOptions {
  readonly apiKey: string;
  readonly allowedPrivacy: readonly PrivacyClass[];
}

export class AnthropicAdapter implements ModelAdapter {
  readonly id = "anthropic";
  readonly allowedPrivacy: readonly PrivacyClass[];
  private readonly client: Anthropic;

  constructor(options: AnthropicAdapterOptions) {
    this.allowedPrivacy = options.allowedPrivacy;
    this.client = new Anthropic({
      apiKey: options.apiKey,
      // Explicit null, not left unset: an omitted `authToken` falls back to reading
      // ANTHROPIC_AUTH_TOKEN and would let a stray value in the gateway's environment add a
      // second, unintended Bearer-auth credential alongside the explicit `apiKey` above (security
      // review N4).
      authToken: null,
      // Explicit, not the default `warn`: an operator can't turn on request/response logging
      // (which could include document text) by setting ANTHROPIC_LOG (security review M5).
      logLevel: "off",
      baseURL: ANTHROPIC_BASE_URL,
      maxRetries: ANTHROPIC_MAX_RETRIES,
      timeout: ANTHROPIC_CLIENT_TIMEOUT_MS,
    });
  }

  async generate(
    request: ModelRequest & { model: string; effort?: Effort; signal?: AbortSignal },
  ): Promise<ModelResponse> {
    const attachments = request.attachments ?? [];
    if (attachments.length > MAX_IMAGE_ATTACHMENTS) {
      throw new AdapterError(
        this.id,
        `${attachments.length} image attachments exceeds the ${MAX_IMAGE_ATTACHMENTS}-image limit`,
        false,
      );
    }
    for (const [index, attachment] of attachments.entries()) {
      if (attachment.data.length > MAX_IMAGE_BASE64_CHARS) {
        throw new AdapterError(
          this.id,
          `image attachment ${index} exceeds the ${MAX_IMAGE_BASE64_CHARS}-character base64 size limit`,
          false,
        );
      }
    }

    const pricing = PRICING_MICRO_USD_PER_TOKEN[request.model];
    if (!pricing) {
      throw new AdapterError(
        this.id,
        `no pricing entry for model "${request.model}"; add one to PRICING_MICRO_USD_PER_TOKEN before routing to it`,
        false,
      );
    }

    if (request.signal?.aborted) {
      throw new AdapterError(this.id, "request aborted (the caller's AbortSignal fired)", false);
    }

    const startedAt = Date.now();
    let response: Anthropic.Message;
    try {
      response = await this.client.messages.create(
        {
          model: request.model,
          max_tokens: request.maxOutputTokens ?? DEFAULT_MAX_OUTPUT_TOKENS,
          ...(request.system ? { system: request.system } : {}),
          messages: [{ role: "user", content: buildUserContent(request.prompt, attachments) }],
          ...(request.responseSchema || request.effort
            ? {
                output_config: {
                  ...(request.responseSchema
                    ? {
                        format: {
                          type: "json_schema" as const,
                          schema: request.responseSchema.schema,
                        },
                      }
                    : {}),
                  ...(request.effort ? { effort: request.effort } : {}),
                },
              }
            : {}),
          // A model that supports `effort` also always runs adaptive thinking (the claude-api
          // skill: Sonnet 5 and Opus 5.5 both run it even when `thinking` is omitted) - sending it
          // explicitly alongside `effort` makes that deliberate per docs/architecture/ai-layer.md,
          // "Router", rather than an accident of the model's own default, and the task definitions
          // size `maxOutputTokens` to leave room for it (thinking tokens count toward
          // `max_tokens`). A candidate with no `effort` (Haiku 4.5, which rejects the parameter)
          // gets no `thinking` config either.
          ...(request.effort ? { thinking: { type: "adaptive" as const } } : {}),
        },
        { signal: request.signal },
      );
    } catch (error) {
      throw toAdapterError(this.id, error);
    }
    const latencyMs = Date.now() - startedAt;

    if (response.stop_reason === "refusal") {
      throw new AdapterError(this.id, "Anthropic refused the request for safety reasons", false);
    }
    if (response.stop_reason === "max_tokens") {
      throw new AdapterError(
        this.id,
        "Anthropic's response was truncated at max_tokens before finishing",
        false,
      );
    }

    const textBlock = response.content.find(
      (block): block is Anthropic.TextBlock => block.type === "text",
    );
    if (!textBlock) {
      throw new AdapterError(
        this.id,
        `Anthropic's response had no text block (stop_reason: ${String(response.stop_reason)})`,
        false,
      );
    }

    return {
      outputText: textBlock.text,
      inputTokens: response.usage.input_tokens,
      outputTokens: response.usage.output_tokens,
      costMicroUsd:
        response.usage.input_tokens * pricing.input + response.usage.output_tokens * pricing.output,
      latencyMs,
    };
  }
}
