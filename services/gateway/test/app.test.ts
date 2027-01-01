import type { ModelAdapter, ModelResponse, PrivacyClass, RouterConfig, RunDeps } from "@homer/ai";
import { AdapterError, FakeAdapter } from "@homer/ai";
import { afterEach, describe, expect, it, vi } from "vitest";
import { createApp, DEFAULT_RATE_LIMIT_OPTIONS } from "../src/app";
import type { Env } from "../src/env";
import type { LogFields, Logger } from "../src/logger";
import { RateLimiter } from "../src/rate-limit";

const TOKEN = "test-dev-token-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"; // >= 32 chars
const fakeEnv: Env = {
  adaptionApiKey: "fake-provider-key",
  anthropicApiKey: null,
  gatewayDevToken: [TOKEN],
  fmcsaWebKey: null,
  dailySpendCapUsd: 25,
  gatewayTokenSecret: null,
  gatewayAppAttestAllowDevelopment: false,
  gatewayAppId: "U7ZH28L48F.fm.svetim.homer",
};

function capturingLogger(): { logger: Logger; entries: LogFields[] } {
  const entries: LogFields[] = [];
  return { logger: { log: (fields) => entries.push(fields) }, entries };
}

function authHeaders(token: string = TOKEN): Record<string, string> {
  return { Authorization: `Bearer ${token}`, "Content-Type": "application/json" };
}

const CLASSIFY_PATH = "/v1/tasks/classify_document";
const EXTRACT_PATH = "/v1/tasks/extract_quote";

const VALID_INPUT = { text: "[[page 1]]\nSmith Movers LLC", pageCount: 1 };

const VALID_CLASSIFY_OUTPUT = JSON.stringify({ kind: "quote", confidence: 0.91 });

function validExtractOutput(overrides: Record<string, unknown> = {}): string {
  return JSON.stringify({
    vendor: { name: null, usdot: null, mcNumber: null, role: { value: "unknown", span: null } },
    quoteType: { value: "unknown", span: null },
    total: null,
    lineItems: [],
    includedServices: [],
    excludedServices: [],
    inventory: [],
    basis: { value: "unknown", span: null },
    estimatedWeightLb: null,
    estimatedVolumeCuFt: null,
    valuation: { value: "unknown", span: null },
    pickupWindow: null,
    deliveryWindow: null,
    deposit: null,
    cancellationTerms: null,
    ...overrides,
  });
}

/** A FakeAdapter-backed RunDeps for both tasks, each with a single "fake" candidate. */
function singleCandidateRunDeps(script: { classify?: string; extract?: string }): RunDeps {
  const adapter = new FakeAdapter({
    id: "fake",
    allowedPrivacy: ["S"],
    script: [
      ...(script.classify ? [{ outputText: script.classify }] : []),
      ...(script.extract ? [{ outputText: script.extract }] : []),
    ],
  });
  const router: RouterConfig = {
    classify_document: [{ adapter: "fake", model: "fake-1" }],
    extract_quote: [{ adapter: "fake", model: "fake-1" }],
  };
  return { adapters: { fake: adapter }, router };
}

class ThrowingAdapter implements ModelAdapter {
  readonly id: string;
  readonly allowedPrivacy: readonly PrivacyClass[] = ["S"];
  private readonly error: AdapterError;
  constructor(id: string, error: AdapterError) {
    this.id = id;
    this.error = error;
  }
  async generate(): Promise<ModelResponse> {
    throw this.error;
  }
}

/** Resolves after `delayMs` unless aborted first, in which case it rejects immediately - used to
 * prove a timeout actually cancels the in-flight provider call (M1) rather than merely racing an
 * uncancelled promise against a timer. */
class SlowAdapter implements ModelAdapter {
  readonly id = "slow";
  readonly allowedPrivacy: readonly PrivacyClass[] = ["S"];
  private readonly delayMs: number;
  constructor(delayMs: number) {
    this.delayMs = delayMs;
  }
  async generate(request: { signal?: AbortSignal }): Promise<ModelResponse> {
    return new Promise((resolve, reject) => {
      const timer = setTimeout(
        () =>
          resolve({
            outputText: VALID_CLASSIFY_OUTPUT,
            inputTokens: 1,
            outputTokens: 1,
            costMicroUsd: 1,
            latencyMs: this.delayMs,
          }),
        this.delayMs,
      );
      request.signal?.addEventListener("abort", () => {
        clearTimeout(timer);
        reject(new Error("the provider call was aborted"));
      });
    });
  }
}

describe("GET /health", () => {
  it("returns ok with the given version and needs no auth", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "1.2.3",
      runDeps: singleCandidateRunDeps({}),
      logger,
    });

    const res = await app.request("/health");

    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ status: "ok", version: "1.2.3" });
  });
});

describe("POST /v1/tasks/classify_document and /v1/tasks/extract_quote - auth", () => {
  it("rejects a request with no Authorization header with 401, and logs auth_error", async () => {
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({}),
      logger,
    });

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(VALID_INPUT),
    });

    expect(res.status).toBe(401);
    expect(entries).toHaveLength(1);
    expect(entries[0]).toMatchObject({ outcome: "auth_error", task: "classify_document" });
  });

  it("rejects a malformed Authorization header (no Bearer prefix) with 400, and logs auth_error", async () => {
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({}),
      logger,
    });

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: { Authorization: TOKEN, "Content-Type": "application/json" },
      body: JSON.stringify(VALID_INPUT),
    });

    expect(res.status).toBe(400);
    expect(entries[0]?.outcome).toBe("auth_error");
  });

  it("rejects the wrong bearer token with 401, and logs auth_error", async () => {
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({}),
      logger,
    });

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders("not-the-right-token"),
      body: JSON.stringify(VALID_INPUT),
    });

    expect(res.status).toBe(401);
    expect(entries[0]?.outcome).toBe("auth_error");
  });

  it("accepts the correct bearer token", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({ classify: VALID_CLASSIFY_OUTPUT }),
      logger,
    });

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(VALID_INPUT),
    });

    expect(res.status).toBe(200);
  });

  // Security review N7: "failed-auth flooding" - a flood of invalid-token requests has no valid
  // caller identity to key a per-token bucket by, so it must be sampled instead of producing one
  // log line per request.
  it("samples auth_error log lines under a flood of failed-auth attempts, instead of logging every one", async () => {
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({}),
      logger,
    });

    const requestCount = 25;
    for (let i = 0; i < requestCount; i += 1) {
      await app.request(CLASSIFY_PATH, {
        method: "POST",
        headers: authHeaders("not-the-right-token"),
        body: JSON.stringify(VALID_INPUT),
      });
    }

    // Fired back-to-back with the real clock (well under the 1-second sampling window), so only
    // the very first of the 25 failed-auth requests should have actually produced a log line.
    expect(entries.length).toBeLessThan(requestCount);
    const authErrors = entries.filter((e) => e.outcome === "auth_error");
    expect(authErrors).toHaveLength(1);
    expect(authErrors[0]?.suppressedAuthFailures).toBe(0);
  });

  it("logs a suppressed count on the next sampled line once the sampling window elapses", async () => {
    let now = 0;
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({}),
      logger,
      failedAuthLogSampling: { minIntervalMs: 1_000, now: () => now },
    });
    const badAuthRequest = () =>
      app.request(CLASSIFY_PATH, {
        method: "POST",
        headers: authHeaders("not-the-right-token"),
        body: JSON.stringify(VALID_INPUT),
      });

    await badAuthRequest(); // t=0, logged
    now = 100;
    await badAuthRequest(); // suppressed
    now = 500;
    await badAuthRequest(); // suppressed
    now = 1_000;
    await badAuthRequest(); // window elapsed, logged again

    const authErrors = entries.filter((e) => e.outcome === "auth_error");
    expect(authErrors).toHaveLength(2);
    expect(authErrors[0]?.suppressedAuthFailures).toBe(0);
    expect(authErrors[1]?.suppressedAuthFailures).toBe(2);
  });

  describe("dev token (security review L1)", () => {
    it("returns 401 on every request, and logs auth_error, when no dev token is configured", async () => {
      const { logger, entries } = capturingLogger();
      const app = createApp({
        env: { ...fakeEnv, gatewayDevToken: null },
        version: "0",
        runDeps: singleCandidateRunDeps({}),
        logger,
      });

      const res = await app.request(CLASSIFY_PATH, {
        method: "POST",
        headers: { Authorization: `Bearer ${TOKEN}`, "Content-Type": "application/json" },
        body: JSON.stringify(VALID_INPUT),
      });

      expect(res.status).toBe(401);
      expect(entries[0]?.outcome).toBe("auth_error");
    });

    it("accepts either token in a comma-separated list, supporting rotation", async () => {
      const oldToken = "old-token-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx";
      const newToken = "new-token-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx";
      const { logger } = capturingLogger();
      const app = createApp({
        env: { ...fakeEnv, gatewayDevToken: [oldToken, newToken] },
        version: "0",
        runDeps: singleCandidateRunDeps({ classify: VALID_CLASSIFY_OUTPUT }),
        logger,
      });

      const res = await app.request(CLASSIFY_PATH, {
        method: "POST",
        headers: authHeaders(oldToken),
        body: JSON.stringify(VALID_INPUT),
      });

      expect(res.status).toBe(200);
    });
  });
});

describe("POST /v1/tasks/classify_document and /v1/tasks/extract_quote - limits", () => {
  it("rejects a body over the configured size cap with 413, and logs body_too_large", async () => {
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({}),
      logger,
      maxBodyBytes: 16,
    });

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(VALID_INPUT),
    });

    expect(res.status).toBe(413);
    expect(entries[0]?.outcome).toBe("body_too_large");
  });

  it("accepts a body within the configured size cap", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({ classify: VALID_CLASSIFY_OUTPUT }),
      logger,
      maxBodyBytes: 1024,
    });

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(VALID_INPUT),
    });

    expect(res.status).toBe(200);
  });

  it("rejects a document over its task's own text-length cap, under the schema's global maxLength (security review M2)", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({}),
      logger,
      maxBodyBytes: 10 * 1024 * 1024,
    });
    // classify_document's own cap is 50,000 chars; this is under the schema's 200,000 global cap.
    const bigText = `[[page 1]]\n${"x".repeat(60_000)}`;

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ text: bigText, pageCount: 1 }),
    });

    expect(res.status).toBe(400);
  });

  it("rejects an absurd pageCount with a fast 400, never reaching page-sequence validation (security review N1)", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({}),
      logger,
    });

    const startedAt = Date.now();
    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ text: "[[page 1]]\nx", pageCount: 4_294_967_295 }),
    });
    const elapsedMs = Date.now() - startedAt;

    expect(res.status).toBe(400);
    expect(elapsedMs).toBeLessThan(1_000);
  });

  it("rejects input whose page markers aren't exactly 1..pageCount in order (security review L3/L4)", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({}),
      logger,
    });

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ text: "[[page 1]]\na\n\n[[page 3]]\nc", pageCount: 2 }),
    });

    expect(res.status).toBe(400);
  });

  it("cannot silently drop a correction ahead of page one or log its contents", async () => {
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({}),
      logger,
    });
    const res = await app.request(EXTRACT_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({
        text: "Pickup canceled. Gate code 479055.\n[[page 1]]\nPickup date: 2028-02-29",
        pageCount: 1,
      }),
    });
    expect(res.status).toBe(400);
    expect(JSON.stringify(entries) + (await res.text())).not.toMatch(
      /479055|Pickup canceled|2028-02-29/,
    );
  });

  describe("rate limiting (security review M2)", () => {
    afterEach(() => {
      vi.useRealTimers();
    });

    it("rejects a request once the per-token bucket is exhausted, and logs rate_limited", async () => {
      const { logger, entries } = capturingLogger();
      const app = createApp({
        env: fakeEnv,
        version: "0",
        runDeps: singleCandidateRunDeps({ classify: VALID_CLASSIFY_OUTPUT }),
        logger,
        rateLimit: { bucketCapacity: 1, refillPerMs: 0, maxConcurrent: 5 },
      });

      const first = await app.request(CLASSIFY_PATH, {
        method: "POST",
        headers: authHeaders(),
        body: JSON.stringify(VALID_INPUT),
      });
      const second = await app.request(CLASSIFY_PATH, {
        method: "POST",
        headers: authHeaders(),
        body: JSON.stringify(VALID_INPUT),
      });

      expect(first.status).toBe(200);
      expect(second.status).toBe(429);
      expect(entries.at(-1)?.outcome).toBe("rate_limited");
    });

    it("rejects a concurrent request once the per-token concurrency cap is reached", async () => {
      const { logger } = capturingLogger();
      const slow = new SlowAdapter(50);
      const router: RouterConfig = {
        classify_document: [{ adapter: "slow", model: "slow-1" }],
        extract_quote: [],
      };
      const app = createApp({
        env: fakeEnv,
        version: "0",
        runDeps: { adapters: { slow }, router },
        logger,
        rateLimit: { bucketCapacity: 10, refillPerMs: 0, maxConcurrent: 1 },
      });

      const [first, second] = await Promise.all([
        app.request(CLASSIFY_PATH, {
          method: "POST",
          headers: authHeaders(),
          body: JSON.stringify(VALID_INPUT),
        }),
        app.request(CLASSIFY_PATH, {
          method: "POST",
          headers: authHeaders(),
          body: JSON.stringify(VALID_INPUT),
        }),
      ]);

      const statuses = [first.status, second.status].sort();
      expect(statuses).toEqual([200, 429]);
    });

    it("tokens are rate-limited independently - exhausting one token's bucket leaves another's untouched", async () => {
      const otherToken = "other-token-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx";
      const adapter = new FakeAdapter({
        id: "fake",
        allowedPrivacy: ["S"],
        script: [{ outputText: VALID_CLASSIFY_OUTPUT }, { outputText: VALID_CLASSIFY_OUTPUT }],
      });
      const router: RouterConfig = {
        classify_document: [{ adapter: "fake", model: "fake-1" }],
        extract_quote: [],
      };
      const app = createApp({
        env: { ...fakeEnv, gatewayDevToken: [TOKEN, otherToken] },
        version: "0",
        runDeps: { adapters: { fake: adapter }, router },
        logger: capturingLogger().logger,
        rateLimit: { bucketCapacity: 1, refillPerMs: 0, maxConcurrent: 5 },
      });

      const tokenFirst = await app.request(CLASSIFY_PATH, {
        method: "POST",
        headers: authHeaders(TOKEN),
        body: JSON.stringify(VALID_INPUT),
      });
      const tokenSecond = await app.request(CLASSIFY_PATH, {
        method: "POST",
        headers: authHeaders(TOKEN),
        body: JSON.stringify(VALID_INPUT),
      });
      const otherTokenFirst = await app.request(CLASSIFY_PATH, {
        method: "POST",
        headers: authHeaders(otherToken),
        body: JSON.stringify(VALID_INPUT),
      });

      expect(tokenFirst.status).toBe(200);
      expect(tokenSecond.status).toBe(429); // TOKEN's own bucket (capacity 1) is now empty
      expect(otherTokenFirst.status).toBe(200); // a different token has its own, untouched bucket
    });

    // Security review R2 informational ("task-route limiter memory"): unlike the auth routes'
    // own per-IP limiter (security review M1), this one was left unbounded on the theory that
    // every key already requires a genuine attestation to exist - but it still never shrinks
    // over the life of the process. Exercises the *real* production config object directly
    // (not a smaller stand-in, the way `RateLimiter.maxEntries`'s own generic tests do), so this
    // fails before the fix (when `DEFAULT_RATE_LIMIT_OPTIONS.maxEntries` was undefined, this
    // limiter grew to every one of the 100,050 distinct keys below).
    it("DEFAULT_RATE_LIMIT_OPTIONS bounds the limiter's own memory against a flood of distinct installIds", () => {
      expect(DEFAULT_RATE_LIMIT_OPTIONS.maxEntries).toBeDefined();
      const maxEntries = DEFAULT_RATE_LIMIT_OPTIONS.maxEntries as number;
      const limiter = new RateLimiter(DEFAULT_RATE_LIMIT_OPTIONS);
      for (let i = 0; i < maxEntries + 50; i += 1) {
        limiter.tryAcquire(`install-${i}`);
      }
      expect(limiter.size()).toBeLessThanOrEqual(maxEntries);
    });
  });

  it("actually cancels the in-flight provider call once the task's time budget expires (M1), returning 504", async () => {
    process.env.TASK_BUDGET_MS_CLASSIFY_DOCUMENT = "15";
    try {
      const { logger, entries } = capturingLogger();
      const slow = new SlowAdapter(2_000);
      const router: RouterConfig = {
        classify_document: [{ adapter: "slow", model: "slow-1" }],
        extract_quote: [],
      };
      const app = createApp({
        env: fakeEnv,
        version: "0",
        runDeps: { adapters: { slow }, router },
        logger,
      });

      const startedAt = Date.now();
      const res = await app.request(CLASSIFY_PATH, {
        method: "POST",
        headers: authHeaders(),
        body: JSON.stringify(VALID_INPUT),
      });
      const elapsedMs = Date.now() - startedAt;

      expect(res.status).toBe(504);
      // Proves the call was actually cancelled, not merely raced against an uncancelled 2s delay.
      expect(elapsedMs).toBeLessThan(1_000);
      expect(entries.at(-1)?.outcome).toBe("timeout");
    } finally {
      delete process.env.TASK_BUDGET_MS_CLASSIFY_DOCUMENT;
    }
  });
});

describe("POST /v1/tasks/classify_document and /v1/tasks/extract_quote - validation errors", () => {
  it("rejects a malformed JSON body with 400", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({}),
      logger,
    });

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: "{ not json",
    });

    expect(res.status).toBe(400);
  });

  it("rejects a body that fails DocumentText's schema (missing pageCount) with 400 and details", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({}),
      logger,
    });

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ text: "no page count here" }),
    });

    expect(res.status).toBe(400);
    const body = (await res.json()) as { error: string; details: unknown[] };
    expect(body.error).toMatch(/validation/);
    expect(body.details.length).toBeGreaterThan(0);
  });

  it("caps Ajv error details at 10 even when a request fails many checks (security review M2)", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({}),
      logger,
    });
    const junk: Record<string, unknown> = {};
    for (let i = 0; i < 20; i += 1) junk[`extra${i}`] = i;

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(junk),
    });

    expect(res.status).toBe(400);
    const body = (await res.json()) as { details: unknown[] };
    expect(body.details.length).toBeGreaterThan(0);
    expect(body.details.length).toBeLessThanOrEqual(10);
  });

  // Security review fix round 2, item 1: ajvflat.mts/textroute.mts found that Ajv's
  // allErrors:true error collection is itself a memory/time amplifier, independent of
  // JSON.parse - a body with many simultaneously-failing properties forces Ajv to walk and
  // collect one error object per failure, however many that is, before this route's own
  // MAX_AJV_ERROR_DETAILS slice ever runs. Gateway request validation now stops at the first
  // error (`validateFirstError`), so this is exactly 1, not up to 10.
  it("stops at exactly 1 error for a request with many simultaneously-failing properties (security review fix round 2, item 1)", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({}),
      logger,
    });
    const junk: Record<string, unknown> = {};
    for (let i = 0; i < 1_000; i += 1) junk[`extra${i}`] = i;

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(junk),
    });

    expect(res.status).toBe(400);
    const body = (await res.json()) as { details: unknown[] };
    expect(body.details.length).toBe(1);
  });
});

describe("POST /v1/tasks/classify_document - routing and output", () => {
  it("returns the classification output with an empty verification report and the attempt log", async () => {
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({ classify: VALID_CLASSIFY_OUTPUT }),
      logger,
    });

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(VALID_INPUT),
    });

    expect(res.status).toBe(200);
    const body = (await res.json()) as {
      output: { kind: string; confidence: number };
      verification: { spans: unknown[]; arithmetic: unknown[]; dates: unknown[] };
      attempts: { outcome: string; adapter: string; model: string }[];
    };
    expect(body.output).toEqual({ kind: "quote", confidence: 0.91 });
    expect(body.verification).toEqual({ spans: [], arithmetic: [], dates: [] });
    expect(body.attempts).toEqual([
      expect.objectContaining({ adapter: "fake", model: "fake-1", outcome: "valid" }),
    ]);
    expect(entries.at(-1)?.outcome).toBe("success");
    expect(entries.at(-1)?.model).toBe("fake-1");
  });

  it("escalates to the second router candidate and records both attempts", async () => {
    const { logger } = capturingLogger();
    const bad = new FakeAdapter({
      id: "bad",
      allowedPrivacy: ["S"],
      script: [{ outputText: "not json" }, { outputText: "still not json" }],
    });
    const good = new FakeAdapter({
      id: "good",
      allowedPrivacy: ["S"],
      script: [{ outputText: VALID_CLASSIFY_OUTPUT }],
    });
    const router: RouterConfig = {
      classify_document: [
        { adapter: "bad", model: "bad-1" },
        { adapter: "good", model: "good-1" },
      ],
      extract_quote: [],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { bad, good }, router },
      logger,
    });

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(VALID_INPUT),
    });

    expect(res.status).toBe(200);
    const body = (await res.json()) as { attempts: { adapter: string; outcome: string }[] };
    expect(body.attempts).toHaveLength(2);
    expect(body.attempts[0]).toMatchObject({ adapter: "bad", outcome: "escalated" });
    expect(body.attempts[1]).toMatchObject({ adapter: "good", outcome: "valid" });
  });

  it("returns 502 and logs provider_error when every candidate fails", async () => {
    const { logger, entries } = capturingLogger();
    const bad = new FakeAdapter({
      id: "bad",
      allowedPrivacy: ["S"],
      script: [{ outputText: "nope" }, { outputText: "still nope" }],
    });
    const router: RouterConfig = {
      classify_document: [{ adapter: "bad", model: "bad-1" }],
      extract_quote: [],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { bad }, router },
      logger,
    });

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(VALID_INPUT),
    });

    expect(res.status).toBe(502);
    expect(entries.at(-1)?.outcome).toBe("provider_error");
  });

  // Security review N5: a repair call's own failure must not silently drop what the first call in
  // the same attempt already billed from the gateway's metadata log.
  it("logs the first call's billed cost when a retryable error on the repair call reaches the gateway directly (security review N5)", async () => {
    class SucceedsThenThrowsAdapter implements ModelAdapter {
      readonly id = "flaky-after-success";
      readonly allowedPrivacy: readonly PrivacyClass[] = ["S"];
      private calls = 0;
      async generate(): Promise<ModelResponse> {
        this.calls += 1;
        if (this.calls === 1) {
          return {
            outputText: "not json",
            inputTokens: 5,
            outputTokens: 2,
            costMicroUsd: 37,
            latencyMs: 11,
          };
        }
        throw new AdapterError("flaky-after-success", "rate limited (429)", true);
      }
    }
    const flaky = new SucceedsThenThrowsAdapter();
    const router: RouterConfig = {
      classify_document: [{ adapter: "flaky-after-success", model: "m" }],
      extract_quote: [],
    };
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { "flaky-after-success": flaky }, router },
      logger,
    });

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(VALID_INPUT),
    });

    expect(res.status).toBe(503);
    expect(entries.at(-1)).toMatchObject({
      outcome: "provider_error",
      inputTokens: 5,
      outputTokens: 2,
      costMicroUsd: 37,
    });
  });

  it("maps a retryable AdapterError to 503 and a non-retryable one to 502", async () => {
    const retryable = new ThrowingAdapter("flaky", new AdapterError("flaky", "rate limited", true));
    const router: RouterConfig = {
      classify_document: [{ adapter: "flaky", model: "m" }],
      extract_quote: [],
    };
    const retryableApp = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { flaky: retryable }, router },
      logger: capturingLogger().logger,
    });
    const retryableRes = await retryableApp.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(VALID_INPUT),
    });
    expect(retryableRes.status).toBe(503);

    const notRetryable = new ThrowingAdapter(
      "broken",
      new AdapterError("broken", "bad request", false),
    );
    const router2: RouterConfig = {
      classify_document: [{ adapter: "broken", model: "m" }],
      extract_quote: [],
    };
    const notRetryableApp = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { broken: notRetryable }, router: router2 },
      logger: capturingLogger().logger,
    });
    const notRetryableRes = await notRetryableApp.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(VALID_INPUT),
    });
    expect(notRetryableRes.status).toBe(502);
  });
});

describe("daily spend cap (security review M2 remainder)", () => {
  it("returns 503 once the daily cap is reached, without starting another model call", async () => {
    const { logger, entries } = capturingLogger();
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: VALID_CLASSIFY_OUTPUT, costMicroUsd: 200 }],
    });
    const router: RouterConfig = {
      classify_document: [{ adapter: "fake", model: "fake-1" }],
      extract_quote: [],
    };
    const app = createApp({
      env: { ...fakeEnv, dailySpendCapUsd: 0.0501 }, // one reservation plus 100 micro-USD
      version: "0",
      runDeps: { adapters: { fake: adapter }, router },
      logger,
    });

    const first = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(VALID_INPUT),
    });
    expect(first.status).toBe(200); // spend was $0 when this request started

    const second = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(VALID_INPUT),
    });

    expect(second.status).toBe(503);
    expect(entries.at(-1)?.outcome).toBe("spend_cap_exceeded");
    // The second request never reached the model at all - the cap is checked before runTask.
    expect(adapter.calls).toBe(1);
  });

  it("counts a partial (failed, retryable) attempt's cost toward the cap, not just a successful one (security review N5 interaction)", async () => {
    // Succeeds (billed) on its first call, triggering a repair attempt; the repair call then
    // throws a retryable AdapterError - FakeAdapter/ThrowingAdapter alone can't express
    // "succeeds once, then throws".
    class SucceedsThenThrowsAdapter implements ModelAdapter {
      readonly id = "flaky";
      readonly allowedPrivacy: readonly PrivacyClass[] = ["S"];
      private calls = 0;
      async generate(): Promise<ModelResponse> {
        this.calls += 1;
        if (this.calls === 1) {
          return {
            outputText: "not json",
            inputTokens: 1,
            outputTokens: 1,
            costMicroUsd: 90,
            latencyMs: 1,
          };
        }
        throw new AdapterError("flaky", "rate limited (429)", true);
      }
    }
    const flaky = new SucceedsThenThrowsAdapter();
    const router: RouterConfig = {
      classify_document: [{ adapter: "flaky", model: "m" }],
      extract_quote: [],
    };
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: { ...fakeEnv, dailySpendCapUsd: 0.05005 }, // one reservation plus 50 micro-USD, below the 90 partial cost
      version: "0",
      runDeps: { adapters: { flaky }, router },
      logger,
    });

    const first = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(VALID_INPUT),
    });
    // Retryable AdapterError, last (only) candidate - fails fast with 503, but the first call's
    // $0.00009 is still billed and recorded.
    expect(first.status).toBe(503);

    const second = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(VALID_INPUT),
    });

    expect(second.status).toBe(503);
    expect(entries.at(-1)?.outcome).toBe("spend_cap_exceeded");
  });

  it("documents the default cap (25 USD) applying when GATEWAY_DAILY_SPEND_CAP_USD is not overridden", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv, // dailySpendCapUsd: 25, same as loadEnv's default
      version: "0",
      runDeps: singleCandidateRunDeps({ classify: VALID_CLASSIFY_OUTPUT }),
      logger,
    });

    const res = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(VALID_INPUT),
    });

    expect(res.status).toBe(200);
  });
});

describe("POST /v1/tasks/extract_quote - verification results", () => {
  it("includes span, arithmetic and date checks built from the real output and input", async () => {
    const sourceText = "[[page 1]]\nTotal: $300.00";
    const output = validExtractOutput({
      total: {
        value: { amountCents: 30000, currency: "USD" },
        span: { page: 1, quote: "Total: $300.00" },
      },
      lineItems: [
        { description: "Base charge", amount: { amountCents: 30000, currency: "USD" }, span: null },
      ],
      // A fact the model reports with no supporting quote: unverified, but - unlike a quote that
      // was given and didn't check out - this must not trigger a repair/escalation attempt
      // (packages/ai/src/tasks/extract-quote.ts), so this stays a single-attempt, 200 response.
      deposit: { value: { amountCents: 5000, currency: "USD" }, span: null },
    });
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: singleCandidateRunDeps({ extract: output }),
      logger,
    });

    const res = await app.request(EXTRACT_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ text: sourceText, pageCount: 1 }),
    });

    expect(res.status).toBe(200);
    const body = (await res.json()) as {
      verification: {
        spans: { factPath: string; verified: boolean }[];
        arithmetic: { passed: boolean }[];
        dates: unknown[];
      };
    };
    const totalSpan = body.verification.spans.find((s) => s.factPath === "total");
    const depositSpan = body.verification.spans.find((s) => s.factPath === "deposit");
    expect(totalSpan?.verified).toBe(true);
    expect(depositSpan?.verified).toBe(false);
    expect(body.verification.arithmetic).toEqual([
      {
        description: "line items vs total",
        expectedCents: 30000,
        actualCents: 30000,
        toleranceCents: 100,
        passed: true,
      },
    ]);
    expect(body.verification.dates).toEqual([]);
  });
});

describe("the logging rule: no input text ever reaches the logger or the console", () => {
  it("never logs the document text, on success, on a validation error, or on a provider failure", async () => {
    const secretMarker = "ZZZ-SECRET-DOCUMENT-CONTENT-7f3a9c";
    const inputWithSecret = { text: `[[page 1]]\n${secretMarker}`, pageCount: 1 };

    // Security review M5: the custom Logger isn't the only way content could leak - spy on the
    // console too, so a stray console.log/warn/error anywhere in the app or a dependency would
    // also be caught.
    const consoleSpies = [
      vi.spyOn(console, "log").mockImplementation(() => undefined),
      vi.spyOn(console, "warn").mockImplementation(() => undefined),
      vi.spyOn(console, "error").mockImplementation(() => undefined),
      vi.spyOn(console, "info").mockImplementation(() => undefined),
      vi.spyOn(console, "debug").mockImplementation(() => undefined),
    ];

    try {
      // Success path.
      const success = capturingLogger();
      const successApp = createApp({
        env: fakeEnv,
        version: "0",
        runDeps: singleCandidateRunDeps({ classify: VALID_CLASSIFY_OUTPUT }),
        logger: success.logger,
      });
      await successApp.request(CLASSIFY_PATH, {
        method: "POST",
        headers: authHeaders(),
        body: JSON.stringify(inputWithSecret),
      });

      // Provider-failure path.
      const failure = capturingLogger();
      const bad = new FakeAdapter({
        id: "bad",
        allowedPrivacy: ["S"],
        script: [{ outputText: "nope" }, { outputText: "still nope" }],
      });
      const failureApp = createApp({
        env: fakeEnv,
        version: "0",
        runDeps: {
          adapters: { bad },
          router: { classify_document: [{ adapter: "bad", model: "m" }], extract_quote: [] },
        },
        logger: failure.logger,
      });
      await failureApp.request(CLASSIFY_PATH, {
        method: "POST",
        headers: authHeaders(),
        body: JSON.stringify(inputWithSecret),
      });

      // extract_quote success path, where the secret also appears inside the model's own scripted
      // response text (a span's `quote`) - the log must not carry that either.
      const extractCapture = capturingLogger();
      const extractOutput = validExtractOutput({
        cancellationTerms: { value: secretMarker, span: { page: 1, quote: secretMarker } },
      });
      const extractApp = createApp({
        env: fakeEnv,
        version: "0",
        runDeps: singleCandidateRunDeps({ extract: extractOutput }),
        logger: extractCapture.logger,
      });
      await extractApp.request(EXTRACT_PATH, {
        method: "POST",
        headers: authHeaders(),
        body: JSON.stringify(inputWithSecret),
      });

      for (const entries of [success.entries, failure.entries, extractCapture.entries]) {
        expect(entries.length).toBeGreaterThan(0);
        for (const entry of entries) {
          expect(JSON.stringify(entry)).not.toContain(secretMarker);
        }
      }

      for (const spy of consoleSpies) {
        for (const call of spy.mock.calls) {
          expect(call.map(String).join(" ")).not.toContain(secretMarker);
        }
      }
    } finally {
      for (const spy of consoleSpies) spy.mockRestore();
    }
  });
});
