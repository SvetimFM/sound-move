import { inspect } from "node:util";
import { describe, expect, it, vi } from "vitest";
import {
  ADAPTION_CHAT_URL,
  ADAPTION_MODELS,
  AdaptionAdapter,
  ASSUMED_MICRO_USD_PER_CREDIT,
  adaptionCostMicroUsd,
} from "../src/adaption-adapter";
import { AdapterError } from "../src/errors";
import { runTask } from "../src/run-task";
import type { ModelRequest, TaskDefinition } from "../src/types";

const KEY = "fake-adaption-key-never-real";
const MODEL = "deepseek-v4.1-flash-1017";

function answer(overrides: Record<string, unknown> = {}, choice: Record<string, unknown> = {}) {
  return {
    choices: [{ message: { role: "assistant", content: "{}" }, finish_reason: "stop", ...choice }],
    usage: { prompt_tokens: 100, completion_tokens: 50 },
    ...overrides,
  };
}

function reply(body: unknown, status = 200, headers: Record<string, string> = {}): Response {
  return new Response(typeof body === "string" ? body : JSON.stringify(body), { status, headers });
}

function setUp(...replies: (Response | Error)[]) {
  const send = vi.fn(async (_url: string, _init: RequestInit): Promise<Response> => {
    const next = replies.shift();
    if (!next) throw new Error("the test scripted no more replies");
    if (next instanceof Error) throw next;
    return next;
  });
  const adapter = new AdaptionAdapter({
    apiKey: KEY,
    allowedPrivacy: ["A", "H", "S"],
    fetchImpl: send as unknown as typeof fetch,
  });
  const sent = (call = 0) => {
    const [url, init] = send.mock.calls[call] ?? [];
    if (!url || !init) throw new Error(`no request #${call}`);
    return {
      url,
      init,
      headers: init.headers as Record<string, string>,
      body: JSON.parse(String(init.body)),
    };
  };
  return { adapter, send, sent };
}

async function failure(promise: Promise<unknown>): Promise<AdapterError> {
  const error = await promise.then(
    () => {
      throw new Error("expected a failure");
    },
    (caught: unknown) => caught,
  );
  expect(error).toBeInstanceOf(AdapterError);
  return error as AdapterError;
}

describe("AdaptionAdapter", () => {
  describe("what leaves", () => {
    it("asks the pinned https address, refuses redirects and never asks for storage", async () => {
      const { adapter, sent } = setUp(reply(answer()));
      await adapter.generate({ model: MODEL, system: "be brief", prompt: "hello" });
      const { url, init, headers, body } = sent();
      expect(url).toBe("https://api.prod.adaptionlabs.ai/api/v1/chat/completions");
      expect(ADAPTION_CHAT_URL).toBe(url);
      expect(init.redirect).toBe("manual");
      expect(headers.authorization).toBe(`Bearer ${KEY}`);
      expect(body.store).toBe(false);
      expect(body).toMatchObject({
        model: MODEL,
        temperature: 0,
        reasoning_effort: "none",
        messages: [
          { role: "system", content: "be brief" },
          { role: "user", content: "hello" },
        ],
      });
      expect(String(init.body)).not.toContain(KEY);
    });

    it("can't be pointed elsewhere by the environment", async () => {
      vi.stubEnv("ADAPTION_BASE_URL", "https://elsewhere.invalid");
      vi.stubEnv("OPENAI_BASE_URL", "https://elsewhere.invalid");
      try {
        const { adapter, sent } = setUp(reply(answer()));
        await adapter.generate({ model: MODEL, prompt: "hi" });
        expect(sent().url).toBe(ADAPTION_CHAT_URL);
      } finally {
        vi.unstubAllEnvs();
      }
    });

    it("sends the schema both as the enforced format and in the instructions", async () => {
      const { adapter, sent } = setUp(reply(answer()));
      const schema = { type: "object", description: "SEE-THIS" };
      await adapter.generate({
        model: MODEL,
        system: "read it",
        prompt: "text",
        responseSchema: { title: "MoverCheckPlan", schema },
      });
      const { body } = sent();
      expect(body.response_format).toEqual({
        type: "json_schema",
        json_schema: { name: "MoverCheckPlan", strict: true, schema },
      });
      expect(body.messages[0].content).toMatch(/^read it\n/);
      expect(body.messages[0].content).toContain("SEE-THIS");
      // The untrusted part stays alone in the user turn.
      expect(body.messages[1]).toEqual({ role: "user", content: "text" });
    });

    it("puts images before the prompt as data URLs", async () => {
      const { adapter, sent } = setUp(reply(answer()));
      await adapter.generate({
        model: MODEL,
        prompt: "what's here",
        attachments: [
          { mediaType: "image/jpeg", data: "Zmlyc3Q=" },
          { mediaType: "image/jpeg", data: "c2Vjb25k" },
        ],
      });
      expect(sent().body.messages[0].content).toEqual([
        { type: "image_url", image_url: { url: "data:image/jpeg;base64,Zmlyc3Q=" } },
        { type: "image_url", image_url: { url: "data:image/jpeg;base64,c2Vjb25k" } },
        { type: "text", text: "what's here" },
      ]);
    });

    it("asks each model for the least thinking it does, or the effort the router set", async () => {
      const { adapter, sent } = setUp(reply(answer()), reply(answer()));
      await adapter.generate({ model: "glm-5.3-flash", prompt: "hi" });
      await adapter.generate({ model: MODEL, prompt: "hi", effort: "high" });
      expect(sent(0).body.reasoning_effort).toBe("low");
      expect(sent(1).body.reasoning_effort).toBe("high");
    });
  });

  describe("what is refused before anything leaves", () => {
    it.each<[string, Partial<ModelRequest> & { model: string; effort?: "medium" }, RegExp]>([
      ["a model without a price", { model: "gpt-unknown" }, /no pricing entry/],
      ["a name every object has", { model: "constructor" }, /no pricing entry/],
      ["an effort the model rejects", { model: MODEL, effort: "medium" }, /does not take effort/],
      [
        "an image for a text model",
        { model: "glm-5.2", attachments: [{ mediaType: "image/jpeg", data: "AAAA" }] },
        /does not take images/,
      ],
      [
        "eleven images",
        {
          model: MODEL,
          attachments: Array.from({ length: 11 }, () => ({
            mediaType: "image/jpeg" as const,
            data: "AAAA",
          })),
        },
        /exceeds the 10-image limit/,
      ],
      [
        "an oversized image",
        { model: MODEL, attachments: [{ mediaType: "image/jpeg", data: "A".repeat(10_000_001) }] },
        /base64 size limit/,
      ],
    ])("%s", async (_label, request, message) => {
      const { adapter, send } = setUp();
      const error = await failure(adapter.generate({ prompt: "hi", ...request }));
      expect(error.message).toMatch(message);
      expect(error.retryable).toBe(false);
      expect(send).not.toHaveBeenCalled();
    });

    it("a request whose signal already fired", async () => {
      const { adapter, send } = setUp();
      const error = await failure(
        adapter.generate({ model: MODEL, prompt: "hi", signal: AbortSignal.abort() }),
      );
      expect(error.retryable).toBe(false);
      expect(send).not.toHaveBeenCalled();
    });
  });

  describe("the bill", () => {
    it("prices tokens in credits and turns credits into micro-USD, rounding up", () => {
      // One million of each: 0.3 + 1.2 credits.
      expect(adaptionCostMicroUsd(MODEL, 1_000_000, 1_000_000)).toBe(
        1.5 * ASSUMED_MICRO_USD_PER_CREDIT,
      );
      expect(adaptionCostMicroUsd("qwen4-35b-a3b", 1, 0)).toBe(1);
      expect(Number.isSafeInteger(adaptionCostMicroUsd("glm-5.2", 1234, 567))).toBe(true);
      expect(() => adaptionCostMicroUsd("gpt-unknown", 1, 1)).toThrow(/no Adaption price/);
    });

    it("assumes no less than a dollar a credit, so the spend cap errs early", () => {
      expect(ASSUMED_MICRO_USD_PER_CREDIT).toBeGreaterThanOrEqual(1_000_000);
    });

    it("never prices a routed model at zero", () => {
      for (const hosted of Object.values(ADAPTION_MODELS)) {
        expect(hosted.inputCredits).toBeGreaterThan(0);
        expect(hosted.outputCredits).toBeGreaterThan(0);
      }
    });

    it("records the reported tokens", async () => {
      const { adapter } = setUp(reply(answer()));
      const response = await adapter.generate({ model: MODEL, prompt: "hi" });
      expect(response).toMatchObject({ outputText: "{}", inputTokens: 100, outputTokens: 50 });
      expect(response.costMicroUsd).toBe(adaptionCostMicroUsd(MODEL, 100, 50));
    });

    it.each([undefined, {}, { prompt_tokens: 0, completion_tokens: "5" }])(
      "bills the most it could have cost when the usage is %j",
      async (usage) => {
        const { adapter, sent } = setUp(reply(answer({ usage })));
        const response = await adapter.generate({
          model: MODEL,
          prompt: "x".repeat(400),
          maxOutputTokens: 900,
        });
        expect(response.inputTokens).toBe(Buffer.byteLength(String(sent().init.body)));
        expect(response.outputTokens).toBe(900);
        expect(response.costMicroUsd).toBeGreaterThan(0);
      },
    );
  });

  describe("what goes wrong", () => {
    const body = { error: { message: `quotes ${KEY} and 12 Elm Street`, code: "some_code" } };

    it.each<[number, boolean, RegExp]>([
      [302, false, /redirect/],
      [400, false, /refused \(400, some_code\)/],
      [401, false, /authentication/],
      [402, false, /refused \(402/],
      [403, false, /refused \(403/],
      [404, true, /not available/],
      [500, true, /provider error/],
      [503, true, /provider error/],
      [529, true, /provider error/],
    ])("a %i is retryable: %s", async (status, retryable, message) => {
      const { adapter, send } = setUp(
        reply(body, status, { location: "https://elsewhere.invalid" }),
      );
      const error = await failure(adapter.generate({ model: MODEL, prompt: "hi" }));
      expect(error.retryable).toBe(retryable);
      expect(error.message).toMatch(message);
      expect(send).toHaveBeenCalledTimes(1);
    });

    it("keeps the key and the document out of every error", async () => {
      const cases: (Response | Error)[] = [
        ...[302, 400, 401, 404, 500].map((status) => reply(body, status)),
        reply(`not json ${KEY} 12 Elm Street`, 500),
        reply({ error: `${KEY} 12 Elm Street` }, 400),
        reply({ error: { code: `${KEY} 12 Elm Street` } }, 400),
        new Error(`fetch failed for Bearer ${KEY}, 12 Elm Street`),
      ];
      for (const next of cases) {
        const { adapter } = setUp(next);
        const error = await failure(adapter.generate({ model: MODEL, prompt: "12 Elm Street" }));
        const shown = `${error.message} ${error.stack} ${inspect(error, { depth: 5 })}`;
        expect(shown).not.toContain(KEY);
        expect(shown).not.toContain("Elm");
      }
    });

    it("doesn't show its key when it is logged", () => {
      const { adapter } = setUp();
      expect(
        inspect(adapter, { depth: 5, showHidden: true }) + JSON.stringify(adapter),
      ).not.toContain(KEY);
    });

    it("waits as told once when the minute is full, then answers", async () => {
      const { adapter, send } = setUp(reply({}, 429, { "retry-after": "0.02" }), reply(answer()));
      await expect(adapter.generate({ model: MODEL, prompt: "hi" })).resolves.toMatchObject({
        outputText: "{}",
      });
      expect(send).toHaveBeenCalledTimes(2);
    });

    it("gives up on a second 429, and at once on a long wait", async () => {
      const twice = setUp(
        reply({}, 429, { "retry-after": "0.02" }),
        reply({}, 429, { "retry-after": "0.02" }),
      );
      expect(
        (await failure(twice.adapter.generate({ model: MODEL, prompt: "hi" }))).retryable,
      ).toBe(true);
      expect(twice.send).toHaveBeenCalledTimes(2);
      const long = setUp(reply({}, 429, { "retry-after": "60" }));
      expect((await failure(long.adapter.generate({ model: MODEL, prompt: "hi" }))).retryable).toBe(
        true,
      );
      expect(long.send).toHaveBeenCalledTimes(1);
    });

    it("stops waiting when the caller stops", async () => {
      const { adapter, send } = setUp(reply({}, 429, { "retry-after": "5" }), reply(answer()));
      const stop = new AbortController();
      const asked = failure(adapter.generate({ model: MODEL, prompt: "hi", signal: stop.signal }));
      setTimeout(() => stop.abort(), 20);
      expect((await asked).message).toMatch(/aborted/);
      expect(send).toHaveBeenCalledTimes(1);
    });

    it("passes the caller's signal to the request, and says so when it fires", async () => {
      const stop = new AbortController();
      const adapter = new AdaptionAdapter({
        apiKey: KEY,
        allowedPrivacy: ["S"],
        fetchImpl: ((_url: string, init: RequestInit) =>
          new Promise((_resolve, reject) => {
            init.signal?.addEventListener("abort", () => reject(init.signal?.reason));
          })) as unknown as typeof fetch,
      });
      const asked = failure(adapter.generate({ model: MODEL, prompt: "hi", signal: stop.signal }));
      stop.abort();
      const error = await asked;
      expect(error.message).toMatch(/aborted/);
      expect(error.retryable).toBe(false);
    });

    it.each<[string, Record<string, unknown>, RegExp]>([
      ["cut off", { finish_reason: "length" }, /cut off/],
      ["no words", { message: { content: null } }, /no text/],
      ["blank", { message: { content: "  " } }, /no text/],
    ])(
      "lets another model try when the answer is %s, and keeps the bill",
      async (_l, choice, m) => {
        const { adapter } = setUp(reply(answer({}, choice)));
        const error = await failure(adapter.generate({ model: MODEL, prompt: "hi" }));
        expect(error.message).toMatch(m);
        expect(error.retryable).toBe(true);
        expect(error.partialCost).toMatchObject({
          inputTokens: 100,
          outputTokens: 50,
          costMicroUsd: adaptionCostMicroUsd(MODEL, 100, 50),
        });
      },
    );
  });

  it("runTask counts what a cut-off answer cost before another model answers", async () => {
    const task: TaskDefinition<string, { amountCents: number; currency: string }> = {
      name: "price_only",
      version: "1",
      outputSchema: "Money",
      privacy: "S",
      buildRequest: (prompt) => ({ prompt }),
    };
    const { adapter } = setUp(
      reply(answer({}, { finish_reason: "length" })),
      reply(answer({}, { message: { content: '{"amountCents":5,"currency":"USD"}' } })),
    );
    const result = await runTask(task, "x", {
      adapters: { adaption: adapter },
      router: {
        price_only: [
          { adapter: "adaption", model: MODEL },
          { adapter: "adaption", model: "glm-5.2" },
        ],
      },
    });
    expect(result.attempts.map((attempt) => [attempt.outcome, attempt.costMicroUsd])).toEqual([
      ["escalated", adaptionCostMicroUsd(MODEL, 100, 50)],
      ["valid", adaptionCostMicroUsd("glm-5.2", 100, 50)],
    ]);
  });
});
