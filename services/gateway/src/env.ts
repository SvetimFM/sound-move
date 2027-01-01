import { type ErrandsEnv, loadErrandsEnv } from "./errands/env";

/** The environment services/gateway needs to run. Parsed once at startup so a missing or malformed
 * value fails immediately with a clear message, not on the first request that happens to need it. */
export interface Env {
  /**
   * The model provider keys. At least one is required and neither is required alone. With both
   * set, only Adaption is used (packages/ai/src/router.ts, `buildAdapters`): the app names one
   * provider to the household before anything is sent.
   */
  readonly adaptionApiKey: string | null;
  readonly anthropicApiKey: string | null;
  /**
   * Bearer token(s) internal builds authenticate with (docs/briefs/phase-1b-gateway-quote-
   * extraction.md: "Authorization: Bearer <GATEWAY_DEV_TOKEN> ... for internal builds only, and
   * App Attest replaces it later" - ADR-0007). Compared in constant time; never logged.
   *
   * Optional (security review L1): when GATEWAY_DEV_TOKEN is unset, every task route returns 401
   * rather than the gateway refusing to start - a deployment with no dev token configured simply
   * has no working internal-build auth yet, which is a safe default, not a boot failure. When
   * set, it's a comma-separated list (supporting rotation: an old and a new token both valid
   * during rollover). Every entry must be at least 32 characters. The setup examples use
   * a reserved prefix, including the different iOS example. A misconfigured token fails at
   * startup. `null` means "no token configured" to the gateway.
   */
  readonly gatewayDevToken: readonly string[] | null;
  /**
   * The FMCSA QCMobile API key for POST /v1/lookups/fmcsa (docs/briefs/phase-1d-fmcsa-lookup.md).
   * Optional, like `gatewayDevToken`: when unset, that one route returns 503 ("lookup
   * unavailable") rather than the gateway failing to boot - the rest of the gateway is
   * unaffected. Never logged and never embedded in an error message
   * (services/gateway/src/fmcsa-route.ts, @homer/fmcsa): it is a credential for a public,
   * read-only government API, not something either file ever has a reason to echo back.
   */
  readonly fmcsaWebKey: string | null;
  /**
   * Spend cap (M2 remainder): the most this gateway *instance* will let itself spend in one UTC
   * day, in USD, before task routes start returning 503 (`services/gateway/src/spend-cap.ts`).
   * `GATEWAY_DAILY_SPEND_CAP_USD`, default 25. A per-instance ceiling, not a global one - a
   * stateless gateway (ADR-0007) may run as more than one instance, and company-wide spend still
   * comes from the metadata logs (docs/architecture/ai-layer.md, "Cost and latency accounting").
   */
  readonly dailySpendCapUsd: number;
  /**
   * TestFlight brief / ADR-0008: the secret(s) every challenge, access token and refresh
   * credential's MAC key is derived from (HKDF, one label per purpose - `./auth/tokens.ts`).
   * `null` means "App Attest is not configured" - POST /v1/auth/challenge, /v1/auth/attest and
   * /v1/auth/refresh all return 503 in that case, exactly like `gatewayDevToken`'s own "optional
   * outside production" pattern. A comma-separated list, for rotation: every entry's derived key
   * verifies a presented token; only the *first* entry's ever signs a newly issued one. Required
   * (the gateway refuses to start without it) when `NODE_ENV=production`.
   */
  readonly gatewayTokenSecret: readonly string[] | null;
  /**
   * ADR-0008: "The gateway accepts development attestations only when
   * GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT is set" - lets a Debug build's development-environment
   * App Attest key (`aaguid` "appattestdevelop") attest against a non-production gateway. Never
   * true in the deployed `homer-gateway` instance (fly.toml leaves it unset).
   */
  readonly gatewayAppAttestAllowDevelopment: boolean;
  /**
   * ADR-0008: the app id whose SHA-256 hash authData's `rpIdHash` must match -
   * `<DEVELOPMENT_TEAM>.<bundle id>` (`U7ZH28L48F.fm.svetim.homer`, `ios/project.yml`). A build
   * setting, not a secret - defaulted here so the gateway doesn't need it set at all in the
   * common case of this one app.
   */
  readonly gatewayAppId: string;
  /** ADR-0029: Swytchcode, the alerts and the website's practice route (./errands/env.ts). Left out
   * means none of the three. */
  readonly errands?: ErrandsEnv;
}

export class EnvError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "EnvError";
  }
}

const MIN_DEV_TOKEN_LENGTH = 32;

// Both .env.example and the iOS xcconfig contain public examples. A value
// copied across fields or left in a rotation list must stay an example.
function isSetupExample(value: string): boolean {
  return value.trim().startsWith("replace-with-");
}

function parseDevToken(raw: string): readonly string[] {
  const entries = raw.split(",").map((entry) => entry.trim());
  if (entries.some((entry) => entry.length === 0)) {
    throw new EnvError("GATEWAY_DEV_TOKEN has an empty entry (check for a stray comma)");
  }
  for (const entry of entries) {
    if (entry.length < MIN_DEV_TOKEN_LENGTH) {
      throw new EnvError(
        `GATEWAY_DEV_TOKEN entry is too short (${entry.length} characters; need at least ${MIN_DEV_TOKEN_LENGTH})`,
      );
    }
    if (isSetupExample(entry)) {
      throw new EnvError(
        "GATEWAY_DEV_TOKEN contains a setup placeholder. Set a real token or leave it blank.",
      );
    }
  }
  return entries;
}

/**
 * Security review N4: unlike `ANTHROPIC_BASE_URL`, `ANTHROPIC_LOG` and `ANTHROPIC_AUTH_TOKEN` -
 * which `packages/ai/src/anthropic-adapter.ts` pins to an explicit value so the SDK never reads
 * them - the installed SDK reads `ANTHROPIC_CUSTOM_HEADERS` unconditionally into every request's
 * headers, with no constructor option to override or disable it (confirmed against the installed
 * SDK's own client.ts). There is no way to neutralize it from inside the adapter, so the gateway
 * refuses to start at all when it's set, rather than silently let it inject headers into every
 * provider request.
 */
function rejectCustomHeadersEnv(source: Record<string, string | undefined>): void {
  const raw = source.ANTHROPIC_CUSTOM_HEADERS;
  if (raw !== undefined && raw.trim().length > 0) {
    throw new EnvError(
      "ANTHROPIC_CUSTOM_HEADERS is set. The Anthropic SDK reads it unconditionally into every " +
        "request's headers and has no option to override or disable it, so the gateway refuses " +
        "to start rather than silently send those headers to the model provider. Unset it before " +
        "starting the gateway.",
    );
  }
}

/**
 * Security review L4 (fix round 1): Node's `NODE_DEBUG` turns on `util.debuglog`-based tracing
 * for any namespace it matches, including Node core's `http` module and undici (which backs the
 * global `fetch` every outbound call in this gateway uses - packages/ai's adapters and
 * @homer/fmcsa's client alike). That tracing writes request/response internals, URLs included,
 * straight to stderr - and a FMCSA request's URL carries `FMCSA_WEB_KEY` as a query parameter
 * (@homer/fmcsa/src/client.ts). Same shape as `rejectCustomHeadersEnv` above: there is no
 * constructor option or adapter-level setting that neutralizes this, so the gateway refuses to
 * start at all rather than risk a secret (or any other request content) landing in a log this
 * way. Any non-empty value is refused, not just the obvious namespaces: Node's `*` wildcard (`*`,
 * `u*`, `f*`, ...) matches them too, so a namespace allow-list can't be made safe.
 */
function rejectNodeDebugEnv(source: Record<string, string | undefined>): void {
  const raw = source.NODE_DEBUG;
  if (raw !== undefined && raw.trim().length > 0) {
    throw new EnvError(
      "NODE_DEBUG is set. Node's debug logging can write request/response internals - including " +
        "URLs, which may embed a secret such as FMCSA_WEB_KEY - to stderr, with no way for the " +
        "gateway to intercept or redact it, so the gateway refuses to start rather than risk a " +
        "secret leaking this way. Unset it before starting the gateway.",
    );
  }
}

const MIN_TOKEN_SECRET_LENGTH = 32;

function parseTokenSecret(raw: string | undefined): readonly string[] | null {
  if (raw === undefined || raw.trim().length === 0) return null;
  const entries = raw.split(",").map((entry) => entry.trim());
  if (entries.some((entry) => entry.length === 0)) {
    throw new EnvError("GATEWAY_TOKEN_SECRET has an empty entry (check for a stray comma)");
  }
  for (const entry of entries) {
    if (entry.length < MIN_TOKEN_SECRET_LENGTH) {
      throw new EnvError(
        `GATEWAY_TOKEN_SECRET entry is too short (${entry.length} characters; need at least ${MIN_TOKEN_SECRET_LENGTH})`,
      );
    }
    if (isSetupExample(entry)) {
      throw new EnvError(
        "GATEWAY_TOKEN_SECRET contains a setup placeholder. Set a real secret or leave it blank outside production.",
      );
    }
  }
  return entries;
}

const DEFAULT_GATEWAY_APP_ID = "U7ZH28L48F.fm.svetim.homer";

function parseAppAttestAllowDevelopment(raw: string | undefined): boolean {
  if (raw === undefined) return false;
  const normalized = raw.trim().toLowerCase();
  return normalized === "1" || normalized === "true";
}

function parseGatewayAppId(raw: string | undefined): string {
  if (raw === undefined || raw.trim().length === 0) return DEFAULT_GATEWAY_APP_ID;
  return raw.trim();
}

function parseBooleanFlag(raw: string | undefined): boolean {
  if (raw === undefined) return false;
  const normalized = raw.trim().toLowerCase();
  return normalized === "1" || normalized === "true";
}

/** Security review M2: a static `GATEWAY_DEV_TOKEN` left set on the deployed instance would
 * bypass App Attest entirely and indefinitely - ADR-0008 says to leave it unset in production,
 * but nothing enforced that until now (the PR #20/#21 deploy only left a comment about it). This
 * refuses to start rather than silently accepting the misconfiguration, with one explicit
 * override (`GATEWAY_ALLOW_DEV_TOKEN_IN_PRODUCTION=1`) for the one legitimate reason to still
 * want it: a one-off device test against the deployed gateway, documented in `.env.example`, the
 * `fly.toml` secrets comment, and `docs/architecture/privacy-and-security.md`. */
function rejectDevTokenInProduction(
  source: Record<string, string | undefined>,
  rawDevToken: string | undefined,
): void {
  if (source.NODE_ENV !== "production") return;
  if (rawDevToken === undefined || rawDevToken.trim().length === 0) return;
  if (parseBooleanFlag(source.GATEWAY_ALLOW_DEV_TOKEN_IN_PRODUCTION)) {
    // Security review R2 informational ("no boot log for the dev-token override"): makes the
    // threat model's "a visible, intentional misconfiguration, never a silent one" claim
    // (docs/architecture/privacy-and-security.md, gap 1) actually true in Fly's own logs - one
    // line, metadata only (that the override is active; never the token itself, which this
    // function never even reads the value of beyond "is it non-empty").
    console.warn(
      "GATEWAY_ALLOW_DEV_TOKEN_IN_PRODUCTION is set: GATEWAY_DEV_TOKEN bypasses App Attest on " +
        "this deployment. This must only ever be a deliberate, temporary override - never left " +
        "set on a long-running deploy.",
    );
    return;
  }
  throw new EnvError(
    "GATEWAY_DEV_TOKEN must not be set when NODE_ENV=production - App Attest replaces it, and " +
      "leaving it set lets a static bearer token bypass attestation indefinitely. Unset it, or " +
      "set GATEWAY_ALLOW_DEV_TOKEN_IN_PRODUCTION=1 if this is a deliberate, temporary override " +
      "(for example testing against the deployed gateway).",
  );
}

const DEFAULT_DAILY_SPEND_CAP_USD = 25;

function parseDailySpendCapUsd(raw: string | undefined): number {
  if (raw === undefined || raw.trim().length === 0) return DEFAULT_DAILY_SPEND_CAP_USD;
  const parsed = Number(raw);
  if (!Number.isFinite(parsed) || parsed <= 0) {
    throw new EnvError(`GATEWAY_DAILY_SPEND_CAP_USD must be a positive number (got "${raw}")`);
  }
  return parsed;
}

// The optional FMCSA route stays unavailable when a key is absent
// or contains a setup example, including the former QCMobile example.
function parseFmcsaWebKey(raw: string | undefined): string | null {
  if (raw === undefined || raw.trim().length === 0) return null;
  const trimmed = raw.trim();
  if (isSetupExample(trimmed)) return null;
  return trimmed;
}

export function loadEnv(source: Record<string, string | undefined> = process.env): Env {
  rejectCustomHeadersEnv(source);
  rejectNodeDebugEnv(source);
  const rawDevToken = source.GATEWAY_DEV_TOKEN;
  rejectDevTokenInProduction(source, rawDevToken);
  const gatewayDevToken =
    rawDevToken === undefined || rawDevToken.trim().length === 0
      ? null
      : parseDevToken(rawDevToken);
  const gatewayTokenSecret = parseTokenSecret(source.GATEWAY_TOKEN_SECRET);
  // TestFlight brief: "With NODE_ENV=production, refuse to start without GATEWAY_TOKEN_SECRET."
  if (source.NODE_ENV === "production" && gatewayTokenSecret === null) {
    throw new EnvError(
      "GATEWAY_TOKEN_SECRET is required when NODE_ENV=production (App Attest tokens and " +
        "challenges can't be issued or verified without it).",
    );
  }
  // Security review L3: a copy-paste mistake could make a dev token (which can ship in a
  // configured Debug bundle) also the root MAC secret every challenge/access
  // token/refresh credential is derived from - anyone holding that dev token could then mint
  // their own tokens and credentials. Checked as plain string equality (both are already-public
  // once-they-exist-anywhere values, not secrets being compared against untrusted input), not
  // `timingSafeEqual` - SECURITY_BAR 4's constant-time requirement is for comparing a *presented*
  // credential against a stored secret, not for this one-time startup self-check between two
  // values this process already has read access to either way.
  if (gatewayDevToken && gatewayTokenSecret) {
    for (const devToken of gatewayDevToken) {
      if (gatewayTokenSecret.includes(devToken)) {
        throw new EnvError(
          "GATEWAY_TOKEN_SECRET must not equal any GATEWAY_DEV_TOKEN entry - the dev token ships " +
            "in Debug builds and developer xcconfigs, so anyone holding it could mint their own " +
            "access tokens and refresh credentials if it were also the MAC secret.",
        );
      }
    }
  }
  const adaptionApiKey = parseModelKey(source, "ADAPTION_API_KEY");
  const anthropicApiKey = parseModelKey(source, "ANTHROPIC_API_KEY");
  if (adaptionApiKey === null && anthropicApiKey === null) {
    throw new EnvError(
      "Missing a model provider key: set ADAPTION_API_KEY (or ANTHROPIC_API_KEY to use Anthropic instead)",
    );
  }
  return {
    adaptionApiKey,
    anthropicApiKey,
    gatewayDevToken,
    fmcsaWebKey: parseFmcsaWebKey(source.FMCSA_WEB_KEY),
    dailySpendCapUsd: parseDailySpendCapUsd(source.GATEWAY_DAILY_SPEND_CAP_USD),
    gatewayTokenSecret,
    gatewayAppAttestAllowDevelopment: parseAppAttestAllowDevelopment(
      source.GATEWAY_APP_ATTEST_ALLOW_DEVELOPMENT,
    ),
    gatewayAppId: parseGatewayAppId(source.GATEWAY_APP_ID),
    errands: loadErrandsEnv(source, (message) => {
      throw new EnvError(message);
    }),
  };
}

/** A key that is set has to be usable: a setup placeholder, or a value that can't be sent in a
 * header, stops the gateway at startup. The value itself is never part of the message. */
function parseModelKey(
  source: Record<string, string | undefined>,
  name: "ADAPTION_API_KEY" | "ANTHROPIC_API_KEY",
): string | null {
  const value = source[name]?.trim();
  if (!value) return null;
  if (isSetupExample(value)) {
    throw new EnvError(`${name} contains a setup placeholder. Supply a configured value.`);
  }
  if (!/^[\x21-\x7e]+$/.test(value)) {
    throw new EnvError(`${name} contains a space or a character a key can't have.`);
  }
  return value;
}
