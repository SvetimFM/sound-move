/**
 * POST /v1/auth/challenge, /v1/auth/attest and /v1/auth/refresh (ADR-0008): the only three routes
 * a request can reach with no access token or dev token at all - everything else
 * (`../app.ts`'s task and lookup routes) requires one. `registerAuthRoutes` mounts all three on a
 * shared `Hono` app, with their own small per-client-IP limiter (never the per-token one
 * `../rate-limit.ts`'s `RateLimiter` already gives the task routes, since there is no token yet
 * to key by) and a bounded in-process challenge issuer/replay tracker.
 */
import { randomUUID } from "node:crypto";
import { isIP } from "node:net";
import type {
  AuthAttestRequest,
  AuthChallengeResponse,
  AuthCredentials,
  AuthError,
  AuthErrorCode,
  AuthRefreshRequest,
} from "@homer/contracts";
import { validateFirstError } from "@homer/contracts";
import { getConnInfo } from "@hono/node-server/conninfo";
import type { Context, Hono, MiddlewareHandler } from "hono";
import { bodyLimit } from "hono/body-limit";
import type { Env } from "../env";
import type { LogFields, Logger, RequestOutcome } from "../logger";
import { FailedAuthLogSampler, RateLimiter, type RateLimiterOptions } from "../rate-limit";
import {
  APPLE_APP_ATTEST_ROOT_PEM,
  AttestationError,
  type AttestationRejectionReason,
  verifyAttestation,
} from "./app-attest";
import { AssertionError, type AssertionRejectionReason, verifyAssertion } from "./assertion";
import { ChallengeIssuer, UsedChallengeTracker, verifyChallenge } from "./challenge";
import {
  decodeRefreshCredential,
  encodeAccessToken,
  encodeRefreshCredential,
  installIdForKeyId,
} from "./credentials";
import { deriveTokenKeys } from "./tokens";

export const CHALLENGE_PATH = "/v1/auth/challenge";
export const ATTEST_PATH = "/v1/auth/attest";
export const REFRESH_PATH = "/v1/auth/refresh";

const MAX_AJV_ERROR_DETAILS = 10;
// Every field in AuthAttestRequest/AuthRefreshRequest is capped by its own schema maxLength
// (schemas/gateway/*.schema.json - the largest is attestation's 20,000 characters); this is a
// generous outer bound on the whole JSON body (keys, punctuation, three base64 fields) well
// under what a genuine request could ever need, checked before `c.req.text()` ever has to hold
// anything bigger in memory.
const MAX_AUTH_BODY_BYTES = 64 * 1024;

const DEFAULT_AUTH_IP_RATE_LIMIT: RateLimiterOptions = {
  bucketCapacity: 20,
  // One request every two seconds, sustained - generous for a real device's own retry/backoff
  // behavior, tight enough that one IP can't cheaply hammer attestation/assertion verification
  // (both do real certificate/ECDSA cryptography) or the challenge-replay tracker.
  refillPerMs: 1 / 2000,
  maxConcurrent: 4,
  // Security review M1: this limiter is keyed by caller-controlled input (an IP address, or a
  // collapsed-to-/64 one) before any auth check runs, unlike the task routes' own per-installId
  // limiter - so, unlike that one, it must bound its own memory. At ~150 bytes/entry (the
  // review's own estimate), 50,000 entries is ~7.5MB, far under the 512MB VM (fly.toml) and far
  // above the number of distinct legitimate clients this gateway will ever see at once.
  maxEntries: 50_000,
};

export interface AuthRoutesDeps {
  readonly env: Env;
  readonly logger: Logger;
  /** Injectable clock, for deterministic tests (challenge/token expiry). */
  readonly now?: () => number;
  /** The trust anchor attestation chains verify against - defaults to the real Apple root;
   * tests pass a CA chain they generate themselves (TestFlight brief: "tests can use a
   * generated CA chain"). */
  readonly trustedRootPem?: string;
  readonly ipRateLimit?: RateLimiterOptions;
  /** Security review M1: whether to trust the `Fly-Client-IP` header as this request's real
   * address at all. Defaults to `process.env.FLY_APP_NAME` being set - true only when actually
   * running on Fly, where the edge sets this header itself and a direct client can't inject it
   * (fly.toml's own `[http_service]` always routes through that edge). Overridable for tests,
   * which otherwise run with no such environment variable at all. */
  readonly trustFlyClientIpHeader?: boolean;
}

function logAuthOutcome(
  logger: Logger,
  task: string,
  outcome: RequestOutcome,
  latencyMs: number,
): void {
  const fields: LogFields = {
    requestId: randomUUID(),
    task,
    adapter: null,
    model: null,
    inputTokens: 0,
    outputTokens: 0,
    costMicroUsd: 0,
    latencyMs,
    outcome,
  };
  logger.log(fields);
}

/** Security review R2-L3: an IPv4-mapped IPv6 address (`::ffff:a.b.c.d`, RFC 4291 §2.5.5.2) is
 * really one IPv4 client wearing an IPv6 wrapper - the mapped IPv4 bytes live in the address's
 * last 32 bits, past the first 64 bits `collapseIpv6ToSlash64` keeps, so every such address
 * collapses to the *same* `::/64` bucket (`0000:0000:0000:0000::/64`) regardless of which IPv4
 * address it wraps. On a dual-stack listener (`HOST=::`), that would put every IPv4 client
 * behind this limiter in one shared bucket - a cheap way to deny attestation to everyone else.
 * Returns the embedded IPv4 literal (e.g. `"1.2.3.4"`) when `address` is in that form, so the
 * caller keys on it directly instead of collapsing it as if it were a genuine IPv6 address. */
function ipv4MappedAddress(address: string): string | undefined {
  const withoutZone = (address.split("%")[0] ?? address).trim();
  const match = /^::ffff:(\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3})$/i.exec(withoutZone);
  if (!match) return undefined;
  const embedded = match[1] as string;
  return isIP(embedded) === 4 ? embedded : undefined;
}

/** Collapses a validated IPv6 literal to its /64 network prefix (security review M1): an
 * attacker can cheaply rotate addresses within one /64 (every residential/mobile ISP hands out
 * at least that much), so keying the limiter by the full address would let that rotation bypass
 * it for free, and also grow the limiter's own map per rotated address. Expands "::" shorthand
 * to 8 groups first, then keeps only the first 4 (the /64 prefix) - the result is a stable,
 * distinct string per /64, not a re-rendered address, so nothing downstream needs it to be
 * "pretty." Security review R2-L3: callers check `ipv4MappedAddress` first, so an IPv4-mapped
 * address never reaches this function at all. */
function collapseIpv6ToSlash64(address: string): string {
  const withoutZone = (address.split("%")[0] ?? address).toLowerCase();
  const [headPart, tailPart] = withoutZone.includes("::")
    ? withoutZone.split("::")
    : [withoutZone, ""];
  const headGroups = headPart && headPart.length > 0 ? headPart.split(":") : [];
  const tailGroups = tailPart && tailPart.length > 0 ? tailPart.split(":") : [];
  const missing = Math.max(8 - headGroups.length - tailGroups.length, 0);
  const groups = [...headGroups, ...Array.from({ length: missing }, () => "0"), ...tailGroups];
  const prefixGroups = groups.slice(0, 4).map((g) => g.padStart(4, "0"));
  return `${prefixGroups.join(":")}::/64`;
}

/** ADR-0008 / brief: "Use Fly-Client-IP when present, otherwise the socket address." Security
 * review M1: the header is only ever trusted when `trustFlyClientIpHeader` says this instance is
 * actually running behind Fly's edge (which sets the header itself and strips any client-sent
 * copy - a direct caller can't inject it), and only when it's a syntactically valid IP literal -
 * an arbitrary string here would otherwise let a caller mint one limiter-map entry per request
 * for free, unbounded by anything except `maxEntries`. A valid IPv6 literal is collapsed to its
 * /64. Never throws: `getConnInfo` has no socket to read from a bare `app.request()` call (every
 * test in this package, and nothing in production - the real server always has one), in which
 * case every such caller shares one fallback bucket rather than crashing the route. */
export function clientIp(c: Context, trustFlyClientIpHeader: boolean): string {
  if (trustFlyClientIpHeader) {
    const flyClientIp = c.req.header("Fly-Client-IP");
    if (flyClientIp && flyClientIp.trim().length > 0) {
      const trimmed = flyClientIp.trim();
      const version = isIP(trimmed);
      if (version === 4) return trimmed;
      // Security review R2-L3: an IPv4-mapped IPv6 literal keys on its embedded IPv4 address,
      // never the collapsed-to-/64 IPv6 form (see `ipv4MappedAddress`'s own doc comment).
      if (version === 6) return ipv4MappedAddress(trimmed) ?? collapseIpv6ToSlash64(trimmed);
      // Not a valid IP literal at all - fall through exactly as if the header were absent,
      // rather than trusting an attacker-chosen string as a limiter key.
    }
  }
  try {
    const info = getConnInfo(c);
    if (info.remote.address) {
      if (isIP(info.remote.address) !== 6) return info.remote.address;
      return ipv4MappedAddress(info.remote.address) ?? collapseIpv6ToSlash64(info.remote.address);
    }
  } catch {
    // No connection info available - fall through to the shared fallback bucket below.
  }
  return "unknown";
}

function attestOutcome(reason: AttestationRejectionReason): RequestOutcome {
  switch (reason) {
    case "malformed":
      return "attest_malformed";
    case "chain_invalid":
      return "attest_chain_invalid";
    case "nonce_invalid":
      return "attest_nonce_invalid";
    case "key_id_invalid":
      return "attest_key_id_invalid";
    case "app_id_invalid":
      return "attest_app_id_invalid";
    case "counter_invalid":
      return "attest_counter_invalid";
    case "environment_invalid":
      return "attest_environment_invalid";
    case "credential_id_invalid":
      return "attest_credential_id_invalid";
  }
}

function assertionOutcome(reason: AssertionRejectionReason): RequestOutcome {
  switch (reason) {
    case "malformed":
      return "assertion_malformed";
    case "signature_invalid":
      return "assertion_signature_invalid";
    case "app_id_invalid":
      return "assertion_app_id_invalid";
    case "counter_invalid":
      return "assertion_counter_invalid";
  }
}

/** Correctness review (finding 1): every 401 `AuthError` body from these three routes carries a
 * machine-readable `code` (`AuthErrorCode`), so `GatewayAuthenticator.swift` can tell "the
 * challenge was stale or replayed - fetch a new one and retry once" apart from "the attested
 * key/credential itself is no good - discard it and attest again", instead of every 401
 * collapsing into the same "invalid key" handling. */
function authError(error: string, code: AuthErrorCode): AuthError {
  return { error, code };
}

async function handleChallenge(
  c: Context,
  deps: AuthRoutesDeps,
  challengeIssuer: ChallengeIssuer,
): Promise<Response> {
  const startedAt = Date.now();
  const { challenge, expiresAtMs } = challengeIssuer.issue();
  const body: AuthChallengeResponse = { challenge, expiresAt: new Date(expiresAtMs).toISOString() };
  logAuthOutcome(deps.logger, "auth_challenge", "success", Date.now() - startedAt);
  return c.json(body);
}

async function handleAttest(
  c: Context,
  deps: AuthRoutesDeps,
  secrets: readonly string[],
  usedChallenges: UsedChallengeTracker,
  trustedRootPem: string,
  now: () => number,
): Promise<Response> {
  const startedAt = Date.now();
  const log = (outcome: RequestOutcome) =>
    logAuthOutcome(deps.logger, "auth_attest", outcome, Date.now() - startedAt);

  const rawText = await c.req.text();
  let parsed: unknown;
  try {
    parsed = JSON.parse(rawText);
  } catch {
    log("validation_error");
    return c.json({ error: "request body is not valid JSON" }, 400);
  }
  const validation = validateFirstError<AuthAttestRequest>("AuthAttestRequest", parsed);
  if (!validation.valid) {
    log("validation_error");
    return c.json(
      {
        error: "request body failed validation",
        details: (validation.errors ?? []).slice(0, MAX_AJV_ERROR_DETAILS).map((e) => ({
          path: e.instancePath,
          message: e.message,
        })),
      },
      400,
    );
  }
  const input = validation.data;

  const nowMs = now();
  const challengePayload = verifyChallenge(input.challenge, secrets, nowMs);
  if (!challengePayload) {
    log("challenge_invalid");
    return c.json(authError("challenge is invalid or expired", "challenge_invalid"), 401);
  }
  if (!usedChallenges.consume(challengePayload.nonce, challengePayload.exp)) {
    log("challenge_replayed");
    return c.json(authError("challenge has already been used", "challenge_replayed"), 401);
  }

  let result: ReturnType<typeof verifyAttestation>;
  try {
    result = verifyAttestation({
      attestationBase64: input.attestation,
      keyIdBase64: input.keyId,
      challenge: input.challenge,
      appId: deps.env.gatewayAppId,
      allowDevelopment: deps.env.gatewayAppAttestAllowDevelopment,
      trustedRootPem,
    });
  } catch (error) {
    if (error instanceof AttestationError) {
      log(attestOutcome(error.reason));
      return c.json(authError("attestation is invalid", "attestation_invalid"), 401);
    }
    throw error;
  }

  const installId = installIdForKeyId(result.keyId);
  const accessSigningKey = deriveTokenKeys(secrets, "access-token")[0] as Buffer;
  const { token: accessToken, expiresAtMs } = encodeAccessToken(installId, accessSigningKey, nowMs);
  const refreshSigningKey = deriveTokenKeys(secrets, "refresh-credential")[0] as Buffer;
  const refreshCredential = encodeRefreshCredential(
    {
      keyId: input.keyId,
      publicKey: result.publicKeySpkiDer.toString("base64"),
      counter: 0,
      env: result.environment,
    },
    refreshSigningKey,
  );

  const body: AuthCredentials = {
    accessToken,
    accessExpiresAt: new Date(expiresAtMs).toISOString(),
    refreshCredential,
  };
  log("success");
  return c.json(body);
}

async function handleRefresh(
  c: Context,
  deps: AuthRoutesDeps,
  secrets: readonly string[],
  usedChallenges: UsedChallengeTracker,
  now: () => number,
): Promise<Response> {
  const startedAt = Date.now();
  const log = (outcome: RequestOutcome) =>
    logAuthOutcome(deps.logger, "auth_refresh", outcome, Date.now() - startedAt);

  const rawText = await c.req.text();
  let parsed: unknown;
  try {
    parsed = JSON.parse(rawText);
  } catch {
    log("validation_error");
    return c.json({ error: "request body is not valid JSON" }, 400);
  }
  const validation = validateFirstError<AuthRefreshRequest>("AuthRefreshRequest", parsed);
  if (!validation.valid) {
    log("validation_error");
    return c.json(
      {
        error: "request body failed validation",
        details: (validation.errors ?? []).slice(0, MAX_AJV_ERROR_DETAILS).map((e) => ({
          path: e.instancePath,
          message: e.message,
        })),
      },
      400,
    );
  }
  const input = validation.data;

  const nowMs = now();
  const challengePayload = verifyChallenge(input.challenge, secrets, nowMs);
  if (!challengePayload) {
    log("challenge_invalid");
    return c.json(authError("challenge is invalid or expired", "challenge_invalid"), 401);
  }
  if (!usedChallenges.consume(challengePayload.nonce, challengePayload.exp)) {
    log("challenge_replayed");
    return c.json(authError("challenge has already been used", "challenge_replayed"), 401);
  }

  const credentialPayload = decodeRefreshCredential(input.refreshCredential, secrets);
  if (!credentialPayload) {
    log("refresh_credential_invalid");
    return c.json(authError("refresh credential is invalid", "credential_invalid"), 401);
  }
  // Security review L2: a refresh credential never expires on its own (`./credentials.ts`'s own
  // doc comment) - without this, a development-environment credential attested while
  // GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT was on would keep refreshing forever after the flag was
  // turned back off. Rejected the same way as any other bad credential (SECURITY_BAR 6: fail
  // closed, no distinct outcome that would tell an attacker which check actually failed).
  if (credentialPayload.env === "development" && !deps.env.gatewayAppAttestAllowDevelopment) {
    log("refresh_credential_invalid");
    return c.json(authError("refresh credential is invalid", "credential_invalid"), 401);
  }

  let assertionResult: ReturnType<typeof verifyAssertion>;
  try {
    assertionResult = verifyAssertion({
      assertionBase64: input.assertion,
      challenge: input.challenge,
      appId: deps.env.gatewayAppId,
      publicKeySpkiDer: Buffer.from(credentialPayload.publicKey, "base64"),
      previousCounter: credentialPayload.counter,
    });
  } catch (error) {
    if (error instanceof AssertionError) {
      log(assertionOutcome(error.reason));
      return c.json(authError("assertion is invalid", "assertion_invalid"), 401);
    }
    throw error;
  }

  const keyIdBytes = Buffer.from(credentialPayload.keyId, "base64");
  const installId = installIdForKeyId(keyIdBytes);
  const accessSigningKey = deriveTokenKeys(secrets, "access-token")[0] as Buffer;
  const { token: accessToken, expiresAtMs } = encodeAccessToken(installId, accessSigningKey, nowMs);
  const refreshSigningKey = deriveTokenKeys(secrets, "refresh-credential")[0] as Buffer;
  const refreshCredential = encodeRefreshCredential(
    {
      keyId: credentialPayload.keyId,
      publicKey: credentialPayload.publicKey,
      counter: assertionResult.counter,
      env: credentialPayload.env,
    },
    refreshSigningKey,
  );

  const body: AuthCredentials = {
    accessToken,
    accessExpiresAt: new Date(expiresAtMs).toISOString(),
    refreshCredential,
  };
  log("success");
  return c.json(body);
}

/** Mounts all three auth routes on `app`. Call exactly once per `createApp()` - the challenge
 * issuer and used-challenge tracker this creates are shared, in-process state for the lifetime
 * of that one `Hono` instance (ADR-0008: "the single instance also remembers used challenges"). */
export function registerAuthRoutes(app: Hono, deps: AuthRoutesDeps): void {
  const now = deps.now ?? Date.now;
  const trustedRootPem = deps.trustedRootPem ?? APPLE_APP_ATTEST_ROOT_PEM;
  const secrets = deps.env.gatewayTokenSecret;

  const limiter = new RateLimiter(deps.ipRateLimit ?? DEFAULT_AUTH_IP_RATE_LIMIT);
  const trustFlyClientIpHeader =
    deps.trustFlyClientIpHeader ?? Boolean(process.env.FLY_APP_NAME?.trim());
  // Security review M1: "sample auth_rate_limited logs the way auth_error is sampled" - a flood
  // that's already hitting this limiter would otherwise produce one log line per rejected
  // request, same amplification problem N7 (`../rate-limit.ts`) fixed for failed auth.
  const rateLimitedLogSampler = new FailedAuthLogSampler();
  const ipLimit: MiddlewareHandler = async (c, next) => {
    const release = limiter.tryAcquire(clientIp(c, trustFlyClientIpHeader));
    if (!release) {
      const sample = rateLimitedLogSampler.record();
      if (sample.shouldLog) {
        logAuthOutcome(deps.logger, "auth_rate_limited", "rate_limited", 0);
      }
      return c.json({ error: "rate limit exceeded" }, 429);
    }
    try {
      await next();
    } finally {
      release();
    }
  };
  const bodySizeLimit = bodyLimit({
    maxSize: MAX_AUTH_BODY_BYTES,
    onError: (c) => {
      logAuthOutcome(deps.logger, "auth_body_too_large", "body_too_large", 0);
      return c.json({ error: "request body exceeds the size limit" }, 413);
    },
  });

  // Unavailable outside production until GATEWAY_TOKEN_SECRET is configured (brief: "When
  // unset outside production, the auth routes return 503") - mirrors env.ts's own
  // gatewayDevToken/fmcsaWebKey "optional, 503 until configured" pattern. `loadEnv` already
  // refuses to start at all with NODE_ENV=production and no secret, so this branch is only ever
  // live in a non-production deployment that hasn't configured App Attest yet.
  if (!secrets) {
    const unavailable: MiddlewareHandler = async (c) => {
      logAuthOutcome(deps.logger, "auth_unavailable", "auth_unavailable", 0);
      return c.json({ error: "App Attest is not configured on this gateway" }, 503);
    };
    app.post(CHALLENGE_PATH, ipLimit, bodySizeLimit, unavailable);
    app.post(ATTEST_PATH, ipLimit, bodySizeLimit, unavailable);
    app.post(REFRESH_PATH, ipLimit, bodySizeLimit, unavailable);
    return;
  }

  const challengeIssuer = new ChallengeIssuer(secrets, now);
  const usedChallenges = new UsedChallengeTracker(now);

  app.post(CHALLENGE_PATH, ipLimit, bodySizeLimit, (c) =>
    handleChallenge(c, deps, challengeIssuer),
  );
  app.post(ATTEST_PATH, ipLimit, bodySizeLimit, (c) =>
    handleAttest(c, deps, secrets, usedChallenges, trustedRootPem, now),
  );
  app.post(REFRESH_PATH, ipLimit, bodySizeLimit, (c) =>
    handleRefresh(c, deps, secrets, usedChallenges, now),
  );
}
