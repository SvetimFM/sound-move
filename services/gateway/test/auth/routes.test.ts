/**
 * Integration tests for POST /v1/auth/{challenge,attest,refresh}, through the real `createApp` -
 * exercising `registerAuthRoutes` wired exactly as production does, plus the task-route auth
 * middleware's acceptance of a freshly-issued access token.
 */
import type { RouterConfig, RunDeps } from "@homer/ai";
import { FakeAdapter } from "@homer/ai";
import { describe, expect, it } from "vitest";
import { type AppDeps, createApp } from "../../src/app";
import { DEVELOPMENT_AAGUID } from "../../src/auth/app-attest";
import type { Env } from "../../src/env";
import type { LogFields, Logger } from "../../src/logger";
import {
  buildAttestationFixture,
  generateTestTrustedRoot,
  type TestTrustedRoot,
} from "../support/app-attest-fixture";
import { buildAssertionBase64 } from "../support/assertion-fixture";

const DEV_TOKEN = "test-dev-token-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx";
const SECRET_A = "s".repeat(32);

const baseEnv: Env = {
  adaptionApiKey: "fake-provider-key",
  anthropicApiKey: null,
  gatewayDevToken: [DEV_TOKEN],
  fmcsaWebKey: null,
  dailySpendCapUsd: 25,
  gatewayTokenSecret: [SECRET_A],
  gatewayAppAttestAllowDevelopment: false,
  gatewayAppId: "U7ZH28L48F.fm.svetim.homer",
};

function capturingLogger(): { logger: Logger; entries: LogFields[] } {
  const entries: LogFields[] = [];
  return { logger: { log: (fields) => entries.push(fields) }, entries };
}

function noopRunDeps(classifyOutput?: string, scriptedCalls = 1): RunDeps {
  const adapter = new FakeAdapter({
    id: "fake",
    allowedPrivacy: ["S"],
    script: classifyOutput
      ? Array.from({ length: scriptedCalls }, () => ({ outputText: classifyOutput }))
      : [],
  });
  const router: RouterConfig = {
    classify_document: classifyOutput ? [{ adapter: "fake", model: "fake-1" }] : [],
    extract_quote: [],
  };
  return { adapters: { fake: adapter }, router };
}

const VALID_CLASSIFY_OUTPUT = JSON.stringify({ kind: "quote", confidence: 0.91 });
const CLASSIFY_PATH = "/v1/tasks/classify_document";

// Fast, deterministic per-test rate limiting - the default production limiter is far too
// generous to ever trip inside one test, and far too slow-to-refill to test refill at all.
const PERMISSIVE_IP_RATE_LIMIT = { bucketCapacity: 1000, refillPerMs: 1, maxConcurrent: 100 };

interface TestSetup {
  readonly app: ReturnType<typeof createApp>;
  readonly entries: LogFields[];
  readonly trustedRoot: TestTrustedRoot;
  readonly now: () => number;
}

/** Builds a `createApp` instance wired for the auth routes, plus a `TestTrustedRoot` every
 * `buildAttestationFixture` call in a test must pass back in (`{ trustedRoot }`) so the
 * certificate chain it signs actually leads to the one root this same app trusts. */
function setup(overrides: Partial<AppDeps> & { env?: Env; nowMs?: number } = {}): TestSetup {
  const { logger, entries } = capturingLogger();
  const trustedRoot = generateTestTrustedRoot();
  const nowMs = overrides.nowMs ?? 1_700_000_000_000;
  const app = createApp({
    env: overrides.env ?? baseEnv,
    version: "0",
    runDeps: overrides.runDeps ?? noopRunDeps(),
    logger,
    authNow: () => nowMs,
    authTrustedRootPem: trustedRoot.pem,
    authIpRateLimit: overrides.authIpRateLimit ?? PERMISSIVE_IP_RATE_LIMIT,
    // Tests run with no `FLY_APP_NAME` in their environment at all, unlike production - default
    // to trusting `Fly-Client-IP` anyway so the existing per-IP-limiter tests (which send that
    // header directly) keep exercising it; `security review M1`'s own tests below override this
    // explicitly to exercise the untrusted-header fallback path.
    authTrustFlyClientIpHeader: overrides.authTrustFlyClientIpHeader ?? true,
    ...(overrides.rateLimit !== undefined ? { rateLimit: overrides.rateLimit } : {}),
  });
  return { app, entries, trustedRoot, now: () => nowMs };
}

async function getChallenge(app: ReturnType<typeof createApp>): Promise<string> {
  const response = await app.request("/v1/auth/challenge", { method: "POST" });
  const body = (await response.json()) as { challenge: string };
  return body.challenge;
}

describe("POST /v1/auth/challenge", () => {
  it("returns a challenge and an expiresAt 5 minutes out", async () => {
    const { app, now } = setup();
    const response = await app.request("/v1/auth/challenge", { method: "POST" });
    expect(response.status).toBe(200);
    const body = (await response.json()) as { challenge: string; expiresAt: string };
    expect(typeof body.challenge).toBe("string");
    expect(body.expiresAt).toBe(new Date(now() + 5 * 60 * 1000).toISOString());
  });

  it("returns 503 when GATEWAY_TOKEN_SECRET is not configured, and logs auth_unavailable", async () => {
    const { app, entries } = setup({ env: { ...baseEnv, gatewayTokenSecret: null } });
    const response = await app.request("/v1/auth/challenge", { method: "POST" });
    expect(response.status).toBe(503);
    expect(entries.at(-1)?.outcome).toBe("auth_unavailable");
  });

  it("also returns 503 for attest and refresh when unconfigured", async () => {
    const { app } = setup({ env: { ...baseEnv, gatewayTokenSecret: null } });
    const attest = await app.request("/v1/auth/attest", { method: "POST", body: "{}" });
    const refresh = await app.request("/v1/auth/refresh", { method: "POST", body: "{}" });
    expect(attest.status).toBe(503);
    expect(refresh.status).toBe(503);
  });

  it("enforces its own small per-client-IP limiter, independent of the task routes' per-token one", async () => {
    const { app, entries } = setup({
      authIpRateLimit: { bucketCapacity: 1, refillPerMs: 0, maxConcurrent: 5 },
    });

    const first = await app.request("/v1/auth/challenge", {
      method: "POST",
      headers: { "Fly-Client-IP": "203.0.113.5" },
    });
    const second = await app.request("/v1/auth/challenge", {
      method: "POST",
      headers: { "Fly-Client-IP": "203.0.113.5" },
    });
    const thirdDifferentIp = await app.request("/v1/auth/challenge", {
      method: "POST",
      headers: { "Fly-Client-IP": "203.0.113.9" },
    });

    expect(first.status).toBe(200);
    expect(second.status).toBe(429);
    expect(thirdDifferentIp.status).toBe(200);
    expect(entries.some((e) => e.outcome === "rate_limited")).toBe(true);
  });

  // Security review M1: an unvalidated Fly-Client-IP (or one trusted when it shouldn't be) lets
  // a caller mint unlimited limiter buckets for free.
  it("ignores Fly-Client-IP when it isn't a syntactically valid IP literal, falling back to the shared bucket", async () => {
    const { app } = setup({
      authIpRateLimit: { bucketCapacity: 1, refillPerMs: 0, maxConcurrent: 5 },
    });
    const first = await app.request("/v1/auth/challenge", {
      method: "POST",
      headers: { "Fly-Client-IP": "not-an-ip-at-all" },
    });
    const second = await app.request("/v1/auth/challenge", {
      method: "POST",
      headers: { "Fly-Client-IP": "also-not-an-ip" }, // a different garbage value
    });
    expect(first.status).toBe(200);
    // Both garbage values fall back to the same "unknown" bucket (capacity 1) - a real attacker
    // sending an arbitrary header value can't mint a fresh bucket per request this way.
    expect(second.status).toBe(429);
  });

  it("does not trust Fly-Client-IP at all when trustFlyClientIpHeader is false (not running behind Fly's edge)", async () => {
    const { app } = setup({
      authIpRateLimit: { bucketCapacity: 1, refillPerMs: 0, maxConcurrent: 5 },
      authTrustFlyClientIpHeader: false,
    });
    const first = await app.request("/v1/auth/challenge", {
      method: "POST",
      headers: { "Fly-Client-IP": "203.0.113.5" },
    });
    const second = await app.request("/v1/auth/challenge", {
      method: "POST",
      headers: { "Fly-Client-IP": "203.0.113.9" }, // a genuinely different, valid IP
    });
    expect(first.status).toBe(200);
    // Even two different, valid IPs share one bucket when the header isn't trusted at all.
    expect(second.status).toBe(429);
  });

  it("collapses a valid IPv6 Fly-Client-IP to its /64, so rotating within one /64 shares a bucket", async () => {
    const { app } = setup({
      authIpRateLimit: { bucketCapacity: 1, refillPerMs: 0, maxConcurrent: 5 },
    });
    const first = await app.request("/v1/auth/challenge", {
      method: "POST",
      headers: { "Fly-Client-IP": "2001:db8:abcd:0012:0000:0000:0000:0001" },
    });
    const second = await app.request("/v1/auth/challenge", {
      method: "POST",
      // Same /64 (2001:db8:abcd:0012::/64), different host bits.
      headers: { "Fly-Client-IP": "2001:db8:abcd:0012:ffff:ffff:ffff:ffff" },
    });
    const thirdDifferentPrefix = await app.request("/v1/auth/challenge", {
      method: "POST",
      headers: { "Fly-Client-IP": "2001:db8:abcd:0013::1" }, // a genuinely different /64
    });
    expect(first.status).toBe(200);
    expect(second.status).toBe(429);
    expect(thirdDifferentPrefix.status).toBe(200);
  });

  // Security review R2-L3: an IPv4-mapped IPv6 literal must key on its embedded IPv4 address,
  // never the collapsed-to-/64 IPv6 form - every such address shares the same /64
  // (`0000:0000:0000:0000::/64`), which would otherwise put every IPv4-mapped client in one
  // shared bucket.
  it("keys an IPv4-mapped IPv6 Fly-Client-IP on its embedded IPv4 address, not a shared /64 bucket", async () => {
    const { app } = setup({
      authIpRateLimit: { bucketCapacity: 1, refillPerMs: 0, maxConcurrent: 5 },
    });
    const first = await app.request("/v1/auth/challenge", {
      method: "POST",
      headers: { "Fly-Client-IP": "::ffff:203.0.113.5" },
    });
    const secondDifferentMappedIp = await app.request("/v1/auth/challenge", {
      method: "POST",
      // A different embedded IPv4 - before this fix, both map to the same `::/64` bucket.
      headers: { "Fly-Client-IP": "::ffff:203.0.113.9" },
    });
    const thirdSameMappedIp = await app.request("/v1/auth/challenge", {
      method: "POST",
      headers: { "Fly-Client-IP": "::ffff:203.0.113.5" },
    });
    expect(first.status).toBe(200);
    expect(secondDifferentMappedIp.status).toBe(200);
    // The *same* embedded IPv4 shares a bucket with itself (capacity 1, already spent above).
    expect(thirdSameMappedIp.status).toBe(429);
  });

  it("rejects an oversized auth request body with 413", async () => {
    const { app } = setup();
    const response = await app.request("/v1/auth/attest", {
      method: "POST",
      body: "x".repeat(70 * 1024),
    });
    expect(response.status).toBe(413);
  });
});

describe("POST /v1/auth/attest", () => {
  it("accepts a valid attestation and issues working credentials, and the access token then authorizes a task route", async () => {
    const { app, entries, trustedRoot, now } = setup({
      runDeps: noopRunDeps(VALID_CLASSIFY_OUTPUT),
    });
    const challenge = await getChallenge(app);

    const fixture = buildAttestationFixture({
      challenge,
      appId: baseEnv.gatewayAppId,
      trustedRoot,
    });
    const attestResponse = await app.request("/v1/auth/attest", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        keyId: fixture.keyIdBase64,
        attestation: fixture.attestationBase64,
        challenge,
      }),
    });
    expect(attestResponse.status).toBe(200);
    const credentials = (await attestResponse.json()) as {
      accessToken: string;
      accessExpiresAt: string;
      refreshCredential: string;
    };
    expect(credentials.accessToken).toBeTruthy();
    expect(credentials.refreshCredential).toBeTruthy();
    expect(credentials.accessExpiresAt).toBe(new Date(now() + 30 * 60 * 1000).toISOString());
    expect(entries.at(-1)?.outcome).toBe("success");

    const taskResponse = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${credentials.accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ text: "[[page 1]]\nSmith Movers LLC", pageCount: 1 }),
    });
    expect(taskResponse.status).toBe(200);
  });

  it("rejects a reused (replayed) challenge the second time", async () => {
    const { app, trustedRoot } = setup();
    const challenge = await getChallenge(app);
    const fixture = buildAttestationFixture({
      challenge,
      appId: baseEnv.gatewayAppId,
      trustedRoot,
    });
    const body = JSON.stringify({
      keyId: fixture.keyIdBase64,
      attestation: fixture.attestationBase64,
      challenge,
    });

    const first = await app.request("/v1/auth/attest", { method: "POST", body });
    const second = await app.request("/v1/auth/attest", { method: "POST", body });
    expect(first.status).toBe(200);
    expect(second.status).toBe(401);
  });

  it("rejects an expired challenge", async () => {
    const { logger, entries } = capturingLogger();
    const trustedRoot = generateTestTrustedRoot();
    let nowMs = 1_700_000_000_000;
    const app = createApp({
      env: baseEnv,
      version: "0",
      runDeps: noopRunDeps(),
      logger,
      authNow: () => nowMs,
      authTrustedRootPem: trustedRoot.pem,
      authIpRateLimit: PERMISSIVE_IP_RATE_LIMIT,
    });

    const challenge = await getChallenge(app);
    nowMs += 5 * 60 * 1000 + 1;
    const fixture = buildAttestationFixture({
      challenge,
      appId: baseEnv.gatewayAppId,
      trustedRoot,
    });
    const response = await app.request("/v1/auth/attest", {
      method: "POST",
      body: JSON.stringify({
        keyId: fixture.keyIdBase64,
        attestation: fixture.attestationBase64,
        challenge,
      }),
    });
    expect(response.status).toBe(401);
    expect(entries.at(-1)?.outcome).toBe("challenge_invalid");
  });

  it("rejects malformed JSON with 400 and logs validation_error", async () => {
    const { app, entries } = setup();
    const response = await app.request("/v1/auth/attest", { method: "POST", body: "{not json" });
    expect(response.status).toBe(400);
    expect(entries.at(-1)?.outcome).toBe("validation_error");
  });

  it("rejects a schema-invalid body (missing field) with 400", async () => {
    const { app } = setup();
    const response = await app.request("/v1/auth/attest", {
      method: "POST",
      body: JSON.stringify({ keyId: "a" }),
    });
    expect(response.status).toBe(400);
  });

  it("rejects a tampered attestation (wrong chain) and logs an attest_* outcome", async () => {
    const { app, entries, trustedRoot } = setup();
    const challenge = await getChallenge(app);
    const fixture = buildAttestationFixture({
      challenge,
      appId: baseEnv.gatewayAppId,
      trustedRoot,
      untrustedChain: true,
    });
    const response = await app.request("/v1/auth/attest", {
      method: "POST",
      body: JSON.stringify({
        keyId: fixture.keyIdBase64,
        attestation: fixture.attestationBase64,
        challenge,
      }),
    });
    expect(response.status).toBe(401);
    expect(entries.at(-1)?.outcome).toBe("attest_chain_invalid");
  });
});

describe("POST /v1/auth/refresh", () => {
  async function attestOnce(setupResult: TestSetup) {
    const challenge = await getChallenge(setupResult.app);
    const fixture = buildAttestationFixture({
      challenge,
      appId: baseEnv.gatewayAppId,
      trustedRoot: setupResult.trustedRoot,
    });
    const attestResponse = await setupResult.app.request("/v1/auth/attest", {
      method: "POST",
      body: JSON.stringify({
        keyId: fixture.keyIdBase64,
        attestation: fixture.attestationBase64,
        challenge,
      }),
    });
    const credentials = (await attestResponse.json()) as {
      accessToken: string;
      refreshCredential: string;
    };
    return { credentials, fixture };
  }

  it("refreshes successfully with a correctly incremented counter, and a new refresh credential replaces the old one", async () => {
    const setupResult = setup();
    const { credentials, fixture } = await attestOnce(setupResult);

    const refreshChallenge = await getChallenge(setupResult.app);
    const assertion = buildAssertionBase64({
      privateKey: fixture.leafPrivateKey,
      challenge: refreshChallenge,
      appId: baseEnv.gatewayAppId,
      counter: 1,
    });
    const response = await setupResult.app.request("/v1/auth/refresh", {
      method: "POST",
      body: JSON.stringify({
        refreshCredential: credentials.refreshCredential,
        assertion,
        challenge: refreshChallenge,
      }),
    });
    expect(response.status).toBe(200);
    const refreshed = (await response.json()) as { accessToken: string; refreshCredential: string };
    expect(refreshed.accessToken).toBeTruthy();
    expect(refreshed.refreshCredential).not.toBe(credentials.refreshCredential);
  });

  it("rejects a refresh whose counter does not increase (replay of an old assertion)", async () => {
    const setupResult = setup();
    const { credentials, fixture } = await attestOnce(setupResult);
    const challenge = await getChallenge(setupResult.app);
    const assertion = buildAssertionBase64({
      privateKey: fixture.leafPrivateKey,
      challenge,
      appId: baseEnv.gatewayAppId,
      counter: 0, // not greater than the attested credential's own counter (0)
    });
    const response = await setupResult.app.request("/v1/auth/refresh", {
      method: "POST",
      body: JSON.stringify({
        refreshCredential: credentials.refreshCredential,
        assertion,
        challenge,
      }),
    });
    expect(response.status).toBe(401);
  });

  it("rejects a tampered refresh credential", async () => {
    const setupResult = setup();
    const { credentials, fixture } = await attestOnce(setupResult);
    const challenge = await getChallenge(setupResult.app);
    const assertion = buildAssertionBase64({
      privateKey: fixture.leafPrivateKey,
      challenge,
      appId: baseEnv.gatewayAppId,
      counter: 1,
    });
    const response = await setupResult.app.request("/v1/auth/refresh", {
      method: "POST",
      body: JSON.stringify({
        refreshCredential: `${credentials.refreshCredential}tampered`,
        assertion,
        challenge,
      }),
    });
    expect(response.status).toBe(401);
  });

  it("rejects a signature that does not verify (wrong key)", async () => {
    const setupResult = setup();
    const { credentials } = await attestOnce(setupResult);
    const challenge = await getChallenge(setupResult.app);
    const otherFixture = buildAttestationFixture({
      challenge: "irrelevant",
      trustedRoot: setupResult.trustedRoot,
    });
    const assertion = buildAssertionBase64({
      privateKey: otherFixture.leafPrivateKey,
      challenge,
      appId: baseEnv.gatewayAppId,
      counter: 1,
    });
    const response = await setupResult.app.request("/v1/auth/refresh", {
      method: "POST",
      body: JSON.stringify({
        refreshCredential: credentials.refreshCredential,
        assertion,
        challenge,
      }),
    });
    expect(response.status).toBe(401);
  });

  it("rejects a reused (replayed) challenge on refresh too", async () => {
    const setupResult = setup();
    const { credentials, fixture } = await attestOnce(setupResult);
    const challenge = await getChallenge(setupResult.app);
    const assertion = buildAssertionBase64({
      privateKey: fixture.leafPrivateKey,
      challenge,
      appId: baseEnv.gatewayAppId,
      counter: 1,
    });
    const body = JSON.stringify({
      refreshCredential: credentials.refreshCredential,
      assertion,
      challenge,
    });
    const first = await setupResult.app.request("/v1/auth/refresh", { method: "POST", body });
    const second = await setupResult.app.request("/v1/auth/refresh", { method: "POST", body });
    expect(first.status).toBe(200);
    expect(second.status).toBe(401);
  });

  // Security review L2: a development credential attested while
  // GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT was on must stop refreshing once that flag is off again
  // - a refresh credential otherwise never expires on its own.
  it("rejects a refresh with a development-environment credential once development is no longer allowed", async () => {
    const { logger } = capturingLogger();
    const trustedRoot = generateTestTrustedRoot();
    const nowMs = 1_700_000_000_000;
    const devAllowedApp = createApp({
      env: { ...baseEnv, gatewayAppAttestAllowDevelopment: true },
      version: "0",
      runDeps: noopRunDeps(),
      logger,
      authNow: () => nowMs,
      authTrustedRootPem: trustedRoot.pem,
      authIpRateLimit: PERMISSIVE_IP_RATE_LIMIT,
    });

    const challenge = await getChallenge(devAllowedApp);
    const fixture = buildAttestationFixture({
      challenge,
      appId: baseEnv.gatewayAppId,
      trustedRoot,
      aaguid: DEVELOPMENT_AAGUID,
    });
    const attestResponse = await devAllowedApp.request("/v1/auth/attest", {
      method: "POST",
      body: JSON.stringify({
        keyId: fixture.keyIdBase64,
        attestation: fixture.attestationBase64,
        challenge,
      }),
    });
    expect(attestResponse.status).toBe(200);
    const credentials = (await attestResponse.json()) as { refreshCredential: string };

    // Same secrets and trusted root (so the credential's MAC and the original attestation's
    // chain both still verify), but development is no longer allowed - e.g. the flag was
    // removed after a one-off device test against the deployed gateway.
    const devDisallowedApp = createApp({
      env: { ...baseEnv, gatewayAppAttestAllowDevelopment: false },
      version: "0",
      runDeps: noopRunDeps(),
      logger,
      authNow: () => nowMs,
      authTrustedRootPem: trustedRoot.pem,
      authIpRateLimit: PERMISSIVE_IP_RATE_LIMIT,
    });
    const refreshChallenge = await getChallenge(devDisallowedApp);
    const assertion = buildAssertionBase64({
      privateKey: fixture.leafPrivateKey,
      challenge: refreshChallenge,
      appId: baseEnv.gatewayAppId,
      counter: 1,
    });
    const response = await devDisallowedApp.request("/v1/auth/refresh", {
      method: "POST",
      body: JSON.stringify({
        refreshCredential: credentials.refreshCredential,
        assertion,
        challenge: refreshChallenge,
      }),
    });
    expect(response.status).toBe(401);
  });

  it("still refreshes a development-environment credential when development remains allowed", async () => {
    const setupResult = setup({ env: { ...baseEnv, gatewayAppAttestAllowDevelopment: true } });
    const challenge = await getChallenge(setupResult.app);
    const fixture = buildAttestationFixture({
      challenge,
      appId: baseEnv.gatewayAppId,
      trustedRoot: setupResult.trustedRoot,
      aaguid: DEVELOPMENT_AAGUID,
    });
    const attestResponse = await setupResult.app.request("/v1/auth/attest", {
      method: "POST",
      body: JSON.stringify({
        keyId: fixture.keyIdBase64,
        attestation: fixture.attestationBase64,
        challenge,
      }),
    });
    const credentials = (await attestResponse.json()) as { refreshCredential: string };

    const refreshChallenge = await getChallenge(setupResult.app);
    const assertion = buildAssertionBase64({
      privateKey: fixture.leafPrivateKey,
      challenge: refreshChallenge,
      appId: baseEnv.gatewayAppId,
      counter: 1,
    });
    const response = await setupResult.app.request("/v1/auth/refresh", {
      method: "POST",
      body: JSON.stringify({
        refreshCredential: credentials.refreshCredential,
        assertion,
        challenge: refreshChallenge,
      }),
    });
    expect(response.status).toBe(200);
  });
});

describe("the task-route auth middleware accepts access tokens and keys rate limiting by installId", () => {
  it("two different installs (two different attested keys) are rate-limited independently", async () => {
    const setupResult = setup({
      // tokenA's one successful call plus tokenB's one successful call, below.
      runDeps: noopRunDeps(VALID_CLASSIFY_OUTPUT, 2),
      rateLimit: { bucketCapacity: 1, refillPerMs: 0, maxConcurrent: 5 },
    });

    async function attestFreshInstall(): Promise<string> {
      const challenge = await getChallenge(setupResult.app);
      const fixture = buildAttestationFixture({
        challenge,
        appId: baseEnv.gatewayAppId,
        trustedRoot: setupResult.trustedRoot,
      });
      const attestResponse = await setupResult.app.request("/v1/auth/attest", {
        method: "POST",
        body: JSON.stringify({
          keyId: fixture.keyIdBase64,
          attestation: fixture.attestationBase64,
          challenge,
        }),
      });
      const credentials = (await attestResponse.json()) as { accessToken: string };
      return credentials.accessToken;
    }

    const tokenA = await attestFreshInstall();
    const tokenB = await attestFreshInstall();

    const call = (token: string) =>
      setupResult.app.request(CLASSIFY_PATH, {
        method: "POST",
        headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
        body: JSON.stringify({ text: "[[page 1]]\nSmith Movers LLC", pageCount: 1 }),
      });

    expect((await call(tokenA)).status).toBe(200);
    expect((await call(tokenA)).status).toBe(429); // tokenA's bucket (capacity 1) is now empty
    expect((await call(tokenB)).status).toBe(200); // tokenB's own bucket is untouched
  });

  it("rejects an expired access token with 401 (and the dev token still works)", async () => {
    const { logger } = capturingLogger();
    const trustedRoot = generateTestTrustedRoot();
    let nowMs = 1_700_000_000_000;
    const app = createApp({
      env: baseEnv,
      version: "0",
      runDeps: noopRunDeps(VALID_CLASSIFY_OUTPUT),
      logger,
      authNow: () => nowMs,
      authTrustedRootPem: trustedRoot.pem,
      authIpRateLimit: PERMISSIVE_IP_RATE_LIMIT,
    });

    const challenge = await getChallenge(app);
    const fixture = buildAttestationFixture({
      challenge,
      appId: baseEnv.gatewayAppId,
      trustedRoot,
    });
    const attestResponse = await app.request("/v1/auth/attest", {
      method: "POST",
      body: JSON.stringify({
        keyId: fixture.keyIdBase64,
        attestation: fixture.attestationBase64,
        challenge,
      }),
    });
    const credentials = (await attestResponse.json()) as { accessToken: string };

    nowMs += 30 * 60 * 1000 + 1; // past the access token's 30-minute lifetime

    const expired = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${credentials.accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ text: "[[page 1]]\nSmith Movers LLC", pageCount: 1 }),
    });
    expect(expired.status).toBe(401);

    const withDevToken = await app.request(CLASSIFY_PATH, {
      method: "POST",
      headers: { Authorization: `Bearer ${DEV_TOKEN}`, "Content-Type": "application/json" },
      body: JSON.stringify({ text: "[[page 1]]\nSmith Movers LLC", pageCount: 1 }),
    });
    expect(withDevToken.status).toBe(200);
  });
});

// Correctness review (finding 1): every 401 from these three routes carries a machine-readable
// `code`, so GatewayAuthenticator.swift can tell a stale/replayed challenge (retry once with a
// fresh one) apart from a rejected key/credential (discard it and attest again).
describe("AuthError.code on every 401 (correctness review finding 1)", () => {
  it("challenge_invalid on attest, for an expired challenge", async () => {
    const { logger, entries } = capturingLogger();
    const trustedRoot = generateTestTrustedRoot();
    let nowMs = 1_700_000_000_000;
    const app = createApp({
      env: baseEnv,
      version: "0",
      runDeps: noopRunDeps(),
      logger,
      authNow: () => nowMs,
      authTrustedRootPem: trustedRoot.pem,
      authIpRateLimit: PERMISSIVE_IP_RATE_LIMIT,
    });
    const challenge = await getChallenge(app);
    nowMs += 5 * 60 * 1000 + 1;
    const fixture = buildAttestationFixture({
      challenge,
      appId: baseEnv.gatewayAppId,
      trustedRoot,
    });
    const response = await app.request("/v1/auth/attest", {
      method: "POST",
      body: JSON.stringify({
        keyId: fixture.keyIdBase64,
        attestation: fixture.attestationBase64,
        challenge,
      }),
    });
    expect(response.status).toBe(401);
    expect((await response.json()) as { code: string }).toMatchObject({
      code: "challenge_invalid",
    });
    expect(entries.at(-1)?.outcome).toBe("challenge_invalid");
  });

  it("challenge_replayed on attest, for a reused challenge", async () => {
    const { app, trustedRoot } = setup();
    const challenge = await getChallenge(app);
    const fixture = buildAttestationFixture({
      challenge,
      appId: baseEnv.gatewayAppId,
      trustedRoot,
    });
    const body = JSON.stringify({
      keyId: fixture.keyIdBase64,
      attestation: fixture.attestationBase64,
      challenge,
    });
    await app.request("/v1/auth/attest", { method: "POST", body });
    const second = await app.request("/v1/auth/attest", { method: "POST", body });
    expect(second.status).toBe(401);
    expect((await second.json()) as { code: string }).toMatchObject({ code: "challenge_replayed" });
  });

  it("attestation_invalid on attest, for a tampered attestation", async () => {
    const { app, trustedRoot } = setup();
    const challenge = await getChallenge(app);
    const fixture = buildAttestationFixture({
      challenge,
      appId: baseEnv.gatewayAppId,
      trustedRoot,
      untrustedChain: true,
    });
    const response = await app.request("/v1/auth/attest", {
      method: "POST",
      body: JSON.stringify({
        keyId: fixture.keyIdBase64,
        attestation: fixture.attestationBase64,
        challenge,
      }),
    });
    expect(response.status).toBe(401);
    expect((await response.json()) as { code: string }).toMatchObject({
      code: "attestation_invalid",
    });
  });

  it("challenge_invalid on refresh too, for an expired (never-consumed) challenge", async () => {
    const { logger } = capturingLogger();
    const trustedRoot = generateTestTrustedRoot();
    let nowMs = 1_700_000_000_000;
    const app = createApp({
      env: baseEnv,
      version: "0",
      runDeps: noopRunDeps(),
      logger,
      authNow: () => nowMs,
      authTrustedRootPem: trustedRoot.pem,
      authIpRateLimit: PERMISSIVE_IP_RATE_LIMIT,
    });
    const attestChallenge = await getChallenge(app);
    const fixture = buildAttestationFixture({
      challenge: attestChallenge,
      appId: baseEnv.gatewayAppId,
      trustedRoot,
    });
    const attestResponse = await app.request("/v1/auth/attest", {
      method: "POST",
      body: JSON.stringify({
        keyId: fixture.keyIdBase64,
        attestation: fixture.attestationBase64,
        challenge: attestChallenge,
      }),
    });
    const credentials = (await attestResponse.json()) as { refreshCredential: string };

    const refreshChallenge = await getChallenge(app); // fresh, never consumed yet
    nowMs += 5 * 60 * 1000 + 1; // ...but now past its own 5-minute expiry
    const assertion = buildAssertionBase64({
      privateKey: fixture.leafPrivateKey,
      challenge: refreshChallenge,
      appId: baseEnv.gatewayAppId,
      counter: 1,
    });
    const response = await app.request("/v1/auth/refresh", {
      method: "POST",
      body: JSON.stringify({
        refreshCredential: credentials.refreshCredential,
        assertion,
        challenge: refreshChallenge,
      }),
    });
    expect(response.status).toBe(401);
    expect((await response.json()) as { code: string }).toMatchObject({
      code: "challenge_invalid",
    });
  });

  it("credential_invalid on refresh, for a tampered refresh credential", async () => {
    const setupResult = setup();
    const challenge = await getChallenge(setupResult.app);
    const fixture = buildAttestationFixture({
      challenge,
      appId: baseEnv.gatewayAppId,
      trustedRoot: setupResult.trustedRoot,
    });
    const attestResponse = await setupResult.app.request("/v1/auth/attest", {
      method: "POST",
      body: JSON.stringify({
        keyId: fixture.keyIdBase64,
        attestation: fixture.attestationBase64,
        challenge,
      }),
    });
    const credentials = (await attestResponse.json()) as { refreshCredential: string };
    const refreshChallenge = await getChallenge(setupResult.app);
    const assertion = buildAssertionBase64({
      privateKey: fixture.leafPrivateKey,
      challenge: refreshChallenge,
      appId: baseEnv.gatewayAppId,
      counter: 1,
    });
    const response = await setupResult.app.request("/v1/auth/refresh", {
      method: "POST",
      body: JSON.stringify({
        refreshCredential: `${credentials.refreshCredential}tampered`,
        assertion,
        challenge: refreshChallenge,
      }),
    });
    expect(response.status).toBe(401);
    expect((await response.json()) as { code: string }).toMatchObject({
      code: "credential_invalid",
    });
  });

  it("assertion_invalid on refresh, for an assertion signed by the wrong key", async () => {
    const setupResult = setup();
    const challenge = await getChallenge(setupResult.app);
    const fixture = buildAttestationFixture({
      challenge,
      appId: baseEnv.gatewayAppId,
      trustedRoot: setupResult.trustedRoot,
    });
    const attestResponse = await setupResult.app.request("/v1/auth/attest", {
      method: "POST",
      body: JSON.stringify({
        keyId: fixture.keyIdBase64,
        attestation: fixture.attestationBase64,
        challenge,
      }),
    });
    const credentials = (await attestResponse.json()) as { refreshCredential: string };
    const refreshChallenge = await getChallenge(setupResult.app);
    const otherFixture = buildAttestationFixture({
      challenge: "irrelevant",
      trustedRoot: setupResult.trustedRoot,
    });
    const assertion = buildAssertionBase64({
      privateKey: otherFixture.leafPrivateKey,
      challenge: refreshChallenge,
      appId: baseEnv.gatewayAppId,
      counter: 1,
    });
    const response = await setupResult.app.request("/v1/auth/refresh", {
      method: "POST",
      body: JSON.stringify({
        refreshCredential: credentials.refreshCredential,
        assertion,
        challenge: refreshChallenge,
      }),
    });
    expect(response.status).toBe(401);
    expect((await response.json()) as { code: string }).toMatchObject({
      code: "assertion_invalid",
    });
  });
});
