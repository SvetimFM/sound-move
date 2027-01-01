import Anthropic from "@anthropic-ai/sdk";
import { describe, expect, it, vi } from "vitest";
import { AnthropicAdapter } from "../src/anthropic-adapter";
import { AdapterError } from "../src/errors";

/** Reaches into the adapter's private client - the adapter intentionally exposes no public way
 * to get at it, since nothing outside this adapter should ever touch the SDK client directly
 * (docs/architecture/ai-layer.md, "Router": "Only the router config and runTask touch adapters
 * directly"). Tests are the one place that's worth reaching past that. */
function clientOf(adapter: AnthropicAdapter): Anthropic {
  return (adapter as unknown as { client: Anthropic }).client;
}

function fakeMessage(overrides: Partial<Anthropic.Message> = {}): Anthropic.Message {
  return {
    id: "msg_fake",
    type: "message",
    role: "assistant",
    model: "claude-sonnet-5",
    content: [{ type: "text", text: "{}", citations: null }],
    stop_reason: "end_turn",
    stop_sequence: null,
    usage: {
      input_tokens: 10,
      output_tokens: 10,
      cache_creation_input_tokens: null,
      cache_read_input_tokens: null,
      server_tool_use: null,
      service_tier: null,
    },
    ...overrides,
  } as Anthropic.Message;
}

describe("AnthropicAdapter", () => {
  describe("construction (security review M5: no SDK leakage)", () => {
    it("pins baseURL, logLevel, authToken, maxRetries and timeout explicitly, so env vars can't override them", () => {
      const adapter = new AnthropicAdapter({
        apiKey: "fake-key-no-network-call-made",
        allowedPrivacy: ["S"],
      });
      const client = clientOf(adapter);

      expect(client.baseURL).toBe("https://api.anthropic.com");
      expect(client.logLevel).toBe("off");
      expect(client.maxRetries).toBeLessThanOrEqual(1);
      expect(client.timeout).toBeGreaterThan(0);
    });

    // Security review N4: an omitted `authToken` falls back to reading ANTHROPIC_AUTH_TOKEN from
    // the environment - pinning it to `null` is what stops a stray value there from adding an
    // unintended second auth credential alongside the explicit apiKey.
    it("pins authToken to null even when ANTHROPIC_AUTH_TOKEN is set in the environment (security review N4)", () => {
      const original = process.env.ANTHROPIC_AUTH_TOKEN;
      process.env.ANTHROPIC_AUTH_TOKEN = "env-token-should-never-be-used";
      try {
        const adapter = new AnthropicAdapter({
          apiKey: "fake-key-no-network-call-made",
          allowedPrivacy: ["S"],
        });
        expect(clientOf(adapter).authToken).toBeNull();
      } finally {
        if (original === undefined) delete process.env.ANTHROPIC_AUTH_TOKEN;
        else process.env.ANTHROPIC_AUTH_TOKEN = original;
      }
    });

    it('declares id "anthropic" and the configured allowed privacy classes', () => {
      const adapter = new AnthropicAdapter({ apiKey: "fake-key", allowedPrivacy: ["S"] });
      expect(adapter.id).toBe("anthropic");
      expect(adapter.allowedPrivacy).toEqual(["S"]);
    });
  });

  describe("pre-network-call guards", () => {
    const adapter = new AnthropicAdapter({
      apiKey: "fake-key-no-network-call-made",
      allowedPrivacy: ["S"],
    });

    // Defense in depth (docs/briefs/phase-1c-inventory-task.md: "Respect the per-request image
    // count and size limits") - a second, independent ceiling below the schema's own 10-image /
    // 10,000,000-char caps, for any caller of packages/ai that bypasses the gateway's HTTP layer.
    it("rejects more than 10 image attachments before making any call", async () => {
      const attachments = Array.from({ length: 11 }, () => ({
        mediaType: "image/jpeg" as const,
        data: "AAAA",
      }));
      await expect(
        adapter.generate({ model: "claude-sonnet-5", prompt: "hi", attachments }),
      ).rejects.toMatchObject({ retryable: false });
      await expect(
        adapter.generate({ model: "claude-sonnet-5", prompt: "hi", attachments }),
      ).rejects.toThrow(/exceeds the 10-image limit/);
    });

    it("rejects an oversized image attachment before making any call", async () => {
      const attachments = [{ mediaType: "image/jpeg" as const, data: "A".repeat(10_000_001) }];
      await expect(
        adapter.generate({ model: "claude-sonnet-5", prompt: "hi", attachments }),
      ).rejects.toMatchObject({ retryable: false });
      await expect(
        adapter.generate({ model: "claude-sonnet-5", prompt: "hi", attachments }),
      ).rejects.toThrow(/exceeds the 10000000-character base64 size limit/);
    });

    it("rejects a model with no pricing entry before making any call", async () => {
      await expect(
        adapter.generate({ model: "claude-does-not-exist", prompt: "hi" }),
      ).rejects.toThrow(/no pricing entry/);
    });

    it("rejects a request whose signal has already fired before making any call", async () => {
      const controller = new AbortController();
      controller.abort();
      await expect(
        adapter.generate({ model: "claude-sonnet-5", prompt: "hi", signal: controller.signal }),
      ).rejects.toThrow(AdapterError);
    });
  });

  describe("with a mocked SDK client (correctness review 13)", () => {
    function adapterWithMockedCreate(): {
      adapter: AnthropicAdapter;
      create: ReturnType<typeof vi.fn>;
    } {
      const adapter = new AnthropicAdapter({ apiKey: "fake-key", allowedPrivacy: ["S"] });
      const create = vi.fn();
      clientOf(adapter).messages.create = create as unknown as Anthropic["messages"]["create"];
      return { adapter, create };
    }

    it("computes cost from the response's own token counts and the model's pricing", async () => {
      const { adapter, create } = adapterWithMockedCreate();
      create.mockResolvedValue(
        fakeMessage({ usage: { ...fakeMessage().usage, input_tokens: 100, output_tokens: 50 } }),
      );

      // claude-sonnet-5: 2 micro-USD/input token, 10 micro-USD/output token.
      const response = await adapter.generate({ model: "claude-sonnet-5", prompt: "hi" });

      expect(response.inputTokens).toBe(100);
      expect(response.outputTokens).toBe(50);
      expect(response.costMicroUsd).toBe(100 * 2 + 50 * 10);
    });

    it("computes cost correctly per model (claude-opus-5-5: 4 input / 20 output micro-USD/token)", async () => {
      const { adapter, create } = adapterWithMockedCreate();
      create.mockResolvedValue(
        fakeMessage({
          model: "claude-opus-5-5",
          usage: { ...fakeMessage().usage, input_tokens: 10, output_tokens: 10 },
        }),
      );

      const response = await adapter.generate({
        model: "claude-opus-5-5",
        prompt: "hi",
        effort: "high",
      });

      expect(response.costMicroUsd).toBe(10 * 4 + 10 * 20);
    });

    it("maps stop_reason 'refusal' to a non-retryable AdapterError", async () => {
      const { adapter, create } = adapterWithMockedCreate();
      create.mockResolvedValue(fakeMessage({ stop_reason: "refusal" }));

      await expect(
        adapter.generate({ model: "claude-sonnet-5", prompt: "hi" }),
      ).rejects.toMatchObject({
        retryable: false,
      });
      await expect(adapter.generate({ model: "claude-sonnet-5", prompt: "hi" })).rejects.toThrow(
        /refus/,
      );
    });

    it("maps stop_reason 'max_tokens' (truncated before finishing) to a non-retryable AdapterError", async () => {
      const { adapter, create } = adapterWithMockedCreate();
      create.mockResolvedValue(fakeMessage({ stop_reason: "max_tokens" }));

      await expect(
        adapter.generate({ model: "claude-sonnet-5", prompt: "hi" }),
      ).rejects.toMatchObject({
        retryable: false,
      });
      await expect(adapter.generate({ model: "claude-sonnet-5", prompt: "hi" })).rejects.toThrow(
        /max_tokens/,
      );
    });

    it("rejects a response with no text content block", async () => {
      const { adapter, create } = adapterWithMockedCreate();
      create.mockResolvedValue(fakeMessage({ content: [] }));

      await expect(adapter.generate({ model: "claude-sonnet-5", prompt: "hi" })).rejects.toThrow(
        /no text block/,
      );
    });

    it("sends system, the user prompt, and - only when effort is set - thinking and output_config.effort together", async () => {
      const { adapter, create } = adapterWithMockedCreate();
      create.mockResolvedValue(fakeMessage());

      await adapter.generate({
        model: "claude-sonnet-5",
        system: "be terse",
        prompt: "hello",
        effort: "high",
      });

      expect(create).toHaveBeenCalledWith(
        expect.objectContaining({
          system: "be terse",
          messages: [{ role: "user", content: "hello" }],
          thinking: { type: "adaptive" },
          output_config: expect.objectContaining({ effort: "high" }),
        }),
        expect.anything(),
      );
    });

    it("sends neither thinking nor output_config.effort when the candidate set no effort (e.g. Haiku 4.5)", async () => {
      const { adapter, create } = adapterWithMockedCreate();
      create.mockResolvedValue(fakeMessage());

      await adapter.generate({ model: "claude-haiku-4-5", prompt: "hello" });

      const params = create.mock.calls[0]?.[0] as Record<string, unknown>;
      expect(params).not.toHaveProperty("thinking");
      expect(params).not.toHaveProperty("output_config");
    });

    it("forwards the caller's AbortSignal as the request option, not a body field", async () => {
      const { adapter, create } = adapterWithMockedCreate();
      create.mockResolvedValue(fakeMessage());
      const controller = new AbortController();

      await adapter.generate({ model: "claude-sonnet-5", prompt: "hi", signal: controller.signal });

      expect(create).toHaveBeenCalledWith(
        expect.not.objectContaining({ signal: expect.anything() }),
        expect.objectContaining({ signal: controller.signal }),
      );
    });

    describe("image attachments (Phase 1c-inventory: vision requests)", () => {
      it("sends the prompt as a plain string when there are no attachments, unchanged from before image support existed", async () => {
        const { adapter, create } = adapterWithMockedCreate();
        create.mockResolvedValue(fakeMessage());

        await adapter.generate({ model: "claude-sonnet-5", prompt: "hello" });

        expect(create).toHaveBeenCalledWith(
          expect.objectContaining({ messages: [{ role: "user", content: "hello" }] }),
          expect.anything(),
        );
      });

      it("builds image content blocks before a trailing text block, in attachment order", async () => {
        const { adapter, create } = adapterWithMockedCreate();
        create.mockResolvedValue(fakeMessage());

        await adapter.generate({
          model: "claude-sonnet-5",
          prompt: "describe these photos",
          attachments: [
            { mediaType: "image/jpeg", data: "Zmlyc3Q=" },
            { mediaType: "image/jpeg", data: "c2Vjb25k" },
          ],
        });

        const params = create.mock.calls[0]?.[0] as { messages: Anthropic.MessageParam[] };
        expect(params.messages).toEqual([
          {
            role: "user",
            content: [
              {
                type: "image",
                source: { type: "base64", media_type: "image/jpeg", data: "Zmlyc3Q=" },
              },
              {
                type: "image",
                source: { type: "base64", media_type: "image/jpeg", data: "c2Vjb25k" },
              },
              { type: "text", text: "describe these photos" },
            ],
          },
        ]);
      });
    });

    describe("the toAdapterError chain (correctness review 13)", () => {
      const headers = new Headers();

      it.each<[string, unknown, boolean]>([
        [
          "RateLimitError (429)",
          new Anthropic.RateLimitError(429, {}, "rate limited", headers),
          true,
        ],
        [
          "AuthenticationError (401)",
          new Anthropic.AuthenticationError(401, {}, "bad key", headers),
          false,
        ],
        [
          "PermissionDeniedError (403)",
          new Anthropic.PermissionDeniedError(403, {}, "denied", headers),
          false,
        ],
        ["NotFoundError (404)", new Anthropic.NotFoundError(404, {}, "not found", headers), false],
        [
          "BadRequestError (400)",
          new Anthropic.BadRequestError(400, {}, "bad request", headers),
          false,
        ],
        [
          "InternalServerError (500)",
          new Anthropic.InternalServerError(500, {}, "server error", headers),
          true,
        ],
        [
          "InternalServerError (529, overloaded)",
          new Anthropic.InternalServerError(529, {}, "overloaded", headers),
          true,
        ],
        [
          "APIConnectionError (network failure)",
          new Anthropic.APIConnectionError({ message: "network down" }),
          true,
        ],
        [
          "APIConnectionTimeoutError (provider-side timeout)",
          new Anthropic.APIConnectionTimeoutError({ message: "timed out" }),
          true,
        ],
        ["APIUserAbortError (our own AbortSignal fired)", new Anthropic.APIUserAbortError(), false],
        [
          "a generic APIError the chain doesn't special-case (e.g. 409)",
          new Anthropic.APIError(409, {}, "conflict", headers),
          false,
        ],
      ])("%s -> AdapterError.retryable === %s", async (_label, thrown, retryable) => {
        const { adapter, create } = adapterWithMockedCreate();
        create.mockRejectedValue(thrown);

        const result = adapter.generate({ model: "claude-sonnet-5", prompt: "hi" });
        await expect(result).rejects.toThrow(AdapterError);
        await expect(result).rejects.toMatchObject({ retryable });
      });

      it("wraps a non-Anthropic error (a genuine bug) as a non-retryable AdapterError", async () => {
        const { adapter, create } = adapterWithMockedCreate();
        create.mockRejectedValue(new Error("something else entirely"));

        await expect(
          adapter.generate({ model: "claude-sonnet-5", prompt: "hi" }),
        ).rejects.toMatchObject({
          retryable: false,
        });
      });
    });
  });
});
