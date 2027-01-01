/**
 * The Adaption provider adapter: open models hosted by Adaption (adaptionlabs.ai), behind its
 * OpenAI-style chat completions endpoint. Modelled on ./anthropic-adapter.ts, with no SDK, so
 * nothing in the environment can redirect a request, add a header or turn on logging.
 *
 * What was tried against the live endpoint on 2026-12-31, one small request each:
 *  - `response_format: json_schema` is enforced on every model below. Asked for a plain sentence,
 *    each still answered with JSON in the requested shape.
 *  - Images as `image_url` data URLs work on every model with `images: true`. The two text models
 *    answer 400.
 *  - `reasoning_effort: "none"` is honoured by all but glm-5.3-flash, which thinks for longer
 *    with "none" than with "low". "low" is the least it does. Thinking counts as output.
 *
 * The enforced schema shapes the answer but the model never reads it, and Homer's schemas carry
 * instructions in their descriptions. So the bundled schema also goes into the instructions.
 *
 * `store: false` is sent on every request. Adaption's docs say responses aren't stored unless a
 * request asks for it (docs/architecture/privacy-and-security.md has the open contract questions).
 */
import { AdapterError, type PartialAttemptCost } from "./errors";
import type { PrivacyClass } from "./privacy";
import type { Effort, ImageAttachment, ModelAdapter, ModelRequest, ModelResponse } from "./types";

/** Pinned. There is no option or environment variable that changes where a document is sent. */
export const ADAPTION_CHAT_URL = "https://api.prod.adaptionlabs.ai/api/v1/chat/completions";

/**
 * What one Adaption credit is assumed to cost, in micro-USD. Adaption's docs price tokens in
 * credits and don't say what a credit costs. Its credit prices for these models are about what
 * other hosts charge for them in US dollars, which suggests roughly $1 a credit. This is twice
 * that, on purpose: the gateway's daily spend cap should stop too early, never too late. Replace it with
 * the invoiced price when there is one.
 */
export const ASSUMED_MICRO_USD_PER_CREDIT = 2_000_000;

interface HostedModel {
  /** Credits per million tokens, from https://docs.adaptionlabs.ai/inference-stacks/models. The
   * cheaper cached-input rate is ignored, so a cached request is billed a little high here. */
  readonly inputCredits: number;
  readonly outputCredits: number;
  readonly images: boolean;
  /** Sent when a candidate sets no effort: the least thinking this model does. */
  readonly least: "none" | "low";
  /** Reasoning efforts this model accepts besides that (same docs, OpenClaw page). */
  readonly efforts: readonly Effort[];
}

/** Closed on purpose, like the Anthropic price table: an unknown model fails loudly instead of
 * being recorded as free. */
export const ADAPTION_MODELS: Readonly<Record<string, HostedModel>> = {
  "deepseek-v4.1-flash-1017": {
    inputCredits: 0.3,
    outputCredits: 1.2,
    images: true,
    least: "none",
    efforts: ["low", "high", "max"],
  },
  "glm-5.3-flash": {
    inputCredits: 0.15,
    outputCredits: 0.5,
    images: true,
    least: "low",
    efforts: ["low", "medium", "high"],
  },
  "qwen4-35b-a3b": {
    inputCredits: 0.06,
    outputCredits: 0.36,
    images: true,
    least: "none",
    efforts: ["low", "high", "xhigh"],
  },
  "gemma-4-31b-it": {
    inputCredits: 0.09,
    outputCredits: 0.34,
    images: true,
    least: "none",
    efforts: ["low", "medium", "high"],
  },
  "glm-5.2": {
    inputCredits: 1.4,
    outputCredits: 4.4,
    images: false,
    least: "none",
    efforts: ["low", "medium", "high"],
  },
  "qwen3.5-397b": {
    inputCredits: 0.55,
    outputCredits: 3.5,
    images: true,
    least: "none",
    efforts: ["low", "medium", "high"],
  },
};

const DEFAULT_MAX_OUTPUT_TOKENS = 4096;
// The same second ceiling the Anthropic adapter keeps for callers that skip the gateway.
const MAX_IMAGE_ATTACHMENTS = 10;
const MAX_IMAGE_BASE64_CHARS = 10_000_000;
// Above every task budget, so runTask's own AbortSignal is what normally ends a call.
const CLIENT_TIMEOUT_MS = 150_000;
// One short wait when the shared per-minute limit is hit. Every model on the key shares it, so
// moving to the next candidate at once would only be refused again.
const MAX_RETRY_AFTER_MS = 8_000;

/** Cost in micro-USD, rounded up to a whole one. */
export function adaptionCostMicroUsd(
  model: string,
  inputTokens: number,
  outputTokens: number,
): number {
  const hosted = Object.hasOwn(ADAPTION_MODELS, model) ? ADAPTION_MODELS[model] : undefined;
  if (!hosted) throw new Error(`no Adaption price for model "${model}"`);
  const credits =
    (inputTokens * hosted.inputCredits + outputTokens * hosted.outputCredits) / 1_000_000;
  // toFixed first: 0.1 + 0.2 style dust must not round a whole number up by one.
  return Math.ceil(Number((credits * ASSUMED_MICRO_USD_PER_CREDIT).toFixed(6)));
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function tokenCount(value: unknown): number | null {
  return typeof value === "number" && Number.isSafeInteger(value) && value >= 0 ? value : null;
}

/** The provider's short error code, or nothing. Its message is left out: it can repeat part of
 * a household's document, and errors end up in logs. */
function errorCode(body: unknown): string {
  const error = isRecord(body) && isRecord(body.error) ? body.error : undefined;
  const code = error?.code ?? error?.type;
  return typeof code === "string" && /^[a-z][a-z0-9_]{1,39}$/.test(code) ? `, ${code}` : "";
}

function statusError(adapter: string, status: number, body: unknown): AdapterError {
  const code = errorCode(body);
  if (status >= 300 && status < 400) {
    return new AdapterError(adapter, `refused to follow a redirect (${status})`, false);
  }
  if (status === 429) return new AdapterError(adapter, `rate limited (429${code})`, true);
  if (status >= 500) return new AdapterError(adapter, `provider error (${status}${code})`, true);
  if (status === 404) {
    // Hosted open models get retired. The next candidate is a different model, so it can help.
    return new AdapterError(adapter, `model not available (404${code})`, true);
  }
  if (status === 401) {
    return new AdapterError(adapter, `authentication failed (401${code})`, false);
  }
  return new AdapterError(adapter, `request refused (${status}${code})`, false);
}

function retryDelayMs(headers: Headers): number | null {
  const seconds = Number(headers.get("retry-after"));
  if (!Number.isFinite(seconds) || seconds <= 0) return 1_000;
  return seconds * 1_000 <= MAX_RETRY_AFTER_MS ? seconds * 1_000 : null;
}

function wait(ms: number, signal: AbortSignal): Promise<void> {
  return new Promise((resolve) => {
    const done = (): void => {
      clearTimeout(timer);
      signal.removeEventListener("abort", done);
      resolve();
    };
    const timer = setTimeout(done, ms);
    signal.addEventListener("abort", done, { once: true });
  });
}

function userContent(prompt: string, attachments: readonly ImageAttachment[]): unknown {
  if (attachments.length === 0) return prompt;
  return [
    ...attachments.map((image) => ({
      type: "image_url",
      image_url: { url: `data:${image.mediaType};base64,${image.data}` },
    })),
    { type: "text", text: prompt },
  ];
}

function systemText(request: ModelRequest): string {
  const parts = request.system ? [request.system] : [];
  if (request.responseSchema) {
    parts.push(
      [
        "Answer with one JSON object and nothing else. It must match this JSON Schema. The",
        "descriptions in it are part of your instructions.",
        JSON.stringify(request.responseSchema.schema),
      ].join("\n"),
    );
  }
  return parts.join("\n\n");
}

export interface AdaptionAdapterOptions {
  readonly apiKey: string;
  readonly allowedPrivacy: readonly PrivacyClass[];
  /** Tests pass a scripted one. Production uses the platform's fetch. */
  readonly fetchImpl?: typeof fetch;
}

export class AdaptionAdapter implements ModelAdapter {
  readonly id = "adaption";
  readonly allowedPrivacy: readonly PrivacyClass[];
  // A real private field: it can't be serialized or show up when an adapter is logged.
  readonly #apiKey: string;
  readonly #fetch: typeof fetch;

  constructor(options: AdaptionAdapterOptions) {
    this.allowedPrivacy = options.allowedPrivacy;
    this.#apiKey = options.apiKey.trim();
    this.#fetch = options.fetchImpl ?? fetch;
  }

  async generate(
    request: ModelRequest & { model: string; effort?: Effort; signal?: AbortSignal },
  ): Promise<ModelResponse> {
    const refuse = (message: string): never => {
      throw new AdapterError(this.id, message, false);
    };
    const hosted = Object.hasOwn(ADAPTION_MODELS, request.model)
      ? ADAPTION_MODELS[request.model]
      : undefined;
    if (!hosted) {
      return refuse(`no pricing entry for model "${request.model}"; add one to ADAPTION_MODELS`);
    }
    if (request.effort !== undefined && !hosted.efforts.includes(request.effort)) {
      refuse(`${request.model} does not take effort "${request.effort}"`);
    }
    const attachments = request.attachments ?? [];
    if (attachments.length > 0 && !hosted.images) refuse(`${request.model} does not take images`);
    if (attachments.length > MAX_IMAGE_ATTACHMENTS) {
      refuse(
        `${attachments.length} image attachments exceeds the ${MAX_IMAGE_ATTACHMENTS}-image limit`,
      );
    }
    for (const [index, attachment] of attachments.entries()) {
      if (attachment.data.length > MAX_IMAGE_BASE64_CHARS) {
        refuse(
          `image attachment ${index} exceeds the ${MAX_IMAGE_BASE64_CHARS}-character base64 size limit`,
        );
      }
    }
    if (request.signal?.aborted) refuse("request aborted (the caller's AbortSignal fired)");

    const maxTokens = request.maxOutputTokens ?? DEFAULT_MAX_OUTPUT_TOKENS;
    const system = systemText(request);
    const body = JSON.stringify({
      model: request.model,
      messages: [
        ...(system ? [{ role: "system", content: system }] : []),
        { role: "user", content: userContent(request.prompt, attachments) },
      ],
      temperature: 0,
      max_tokens: maxTokens,
      reasoning_effort: request.effort ?? hosted.least,
      store: false,
      ...(request.responseSchema
        ? {
            response_format: {
              type: "json_schema",
              json_schema: {
                name: request.responseSchema.title,
                strict: true,
                schema: request.responseSchema.schema,
              },
            },
          }
        : {}),
    });

    const { payload, latencyMs } = await this.#send(body, request.signal);

    const choices = isRecord(payload) && Array.isArray(payload.choices) ? payload.choices : [];
    const choice: unknown = choices[0];
    const message = isRecord(choice) && isRecord(choice.message) ? choice.message : undefined;
    const usage = isRecord(payload) && isRecord(payload.usage) ? payload.usage : undefined;
    // An answer without a bill would count as free, so it's billed at the most it could have
    // cost: a token is at least one byte of the request, plus the whole output allowance.
    const inputTokens = tokenCount(usage?.prompt_tokens) || Buffer.byteLength(body);
    const outputTokens = tokenCount(usage?.completion_tokens) ?? maxTokens;
    const billed: PartialAttemptCost = {
      inputTokens,
      outputTokens,
      costMicroUsd: adaptionCostMicroUsd(request.model, inputTokens, outputTokens),
      latencyMs,
    };

    const finish = isRecord(choice) ? choice.finish_reason : undefined;
    // Both are retryable, unlike the Anthropic adapter's: an open model that ran on or answered
    // with nothing says little about whether the next candidate, a different model, will.
    if (finish === "length") {
      throw new AdapterError(
        this.id,
        `${request.model} was cut off at max_tokens before finishing`,
        true,
        billed,
      );
    }
    const text = message?.content;
    if (typeof text !== "string" || text.trim().length === 0) {
      throw new AdapterError(this.id, `${request.model} answered with no text`, true, billed);
    }
    return { outputText: text, ...billed };
  }

  async #send(
    body: string,
    callerSignal: AbortSignal | undefined,
  ): Promise<{ payload: unknown; latencyMs: number }> {
    const ceiling = AbortSignal.timeout(CLIENT_TIMEOUT_MS);
    const signal = callerSignal ? AbortSignal.any([callerSignal, ceiling]) : ceiling;
    const aborted = (): AdapterError =>
      callerSignal?.aborted
        ? new AdapterError(this.id, "request aborted (the caller's AbortSignal fired)", false)
        : new AdapterError(this.id, "connection timed out", true);

    for (let attempt = 0; ; attempt += 1) {
      const startedAt = Date.now();
      let response: Response;
      let payload: unknown;
      try {
        response = await this.#fetch(ADAPTION_CHAT_URL, {
          method: "POST",
          // A redirect is an answer that isn't a yes. The document never follows it.
          redirect: "manual",
          signal,
          headers: {
            authorization: `Bearer ${this.#apiKey}`,
            "content-type": "application/json",
            accept: "application/json",
            "user-agent": "ai-gateway",
          },
          body,
        });
        payload = await response.json().catch((error: unknown) => {
          if (signal.aborted) throw error;
          return null;
        });
      } catch {
        // The platform's own error text isn't repeated: it can name the request it was making.
        if (signal.aborted) throw aborted();
        throw new AdapterError(this.id, "connection failed", true);
      }
      if (response.status === 200) return { payload, latencyMs: Date.now() - startedAt };

      const error = statusError(this.id, response.status, payload);
      const delay =
        response.status === 429 && attempt === 0 ? retryDelayMs(response.headers) : null;
      if (delay === null) throw error;
      await wait(delay, signal);
      if (signal.aborted) throw aborted();
    }
  }
}
