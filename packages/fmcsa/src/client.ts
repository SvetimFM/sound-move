/**
 * The FMCSA QCMobile API client (docs/briefs/phase-1d-fmcsa-lookup.md). Base URL and endpoint
 * paths are confirmed against the official developer documentation (mapping.ts's module note
 * has the full confirmed-vs-assumed breakdown). No model, no router - this is a deterministic,
 * cached proxy onto a public government API.
 *
 * Follows the same shape as packages/ai/src/anthropic-adapter.ts for the pieces that generalize:
 * dependency-injected transport (`fetchImpl`) and clock (`now`) for deterministic, networkless
 * tests; a timeout combined with the caller's own AbortSignal via `AbortSignal.any` (the same
 * pattern packages/ai/src/run-task.ts uses); and a typed, most-specific-first error mapping from
 * HTTP status to FmcsaNotFoundError or FmcsaUpstreamError.
 *
 * Fix round 1 (security review items M1, L2, L3, L6, L7): a response size cap read off the
 * stream before `JSON.parse`, `redirect: "error"` on every request, validating the mapped result
 * (and the upstream dotNumber reused in two more request paths) before caching, no retry on 429
 * plus a cached not-found result and a per-instance upstream GET budget, and rounding the cached
 * `checkedAt` down to the hour.
 */

import type { FmcsaLookupInput, VendorRegistration } from "@homer/contracts";
import { validate } from "@homer/contracts";
import { LruCache } from "./cache";
import { FmcsaNotFoundError, FmcsaUpstreamError } from "./errors";
import {
  buildVendorRegistration,
  isHouseholdGoodsShapeUnrecognized,
  unwrapCarrierRecord,
  unwrapEntryList,
} from "./mapping";
import { discardBody, readCappedJson, roundDownToHour } from "./transport";

const DEFAULT_BASE_URL = "https://mobile.fmcsa.dot.gov/qc/services";
// docs/briefs/phase-1d-fmcsa-lookup.md: "5 s timeout, at most 1 retry on transient errors".
const DEFAULT_REQUEST_TIMEOUT_MS = 5_000;
const DEFAULT_MAX_RETRIES = 1;
const DEFAULT_MAX_CACHE_ENTRIES = 1_000;
const DEFAULT_CACHE_TTL_MS = 24 * 60 * 60 * 1000;
// Security review L6 (fix round 1): a "not found" is cached too, just for much less time than a
// resolved registration - FMCSA not having a given USDOT/MC number on file is itself stable
// enough, for long enough, to be worth not re-fetching on every retry of a typo'd or stale
// identifier, without holding onto it as long as a real registration (which can change less
// often than a caller might retry a bad input).
const DEFAULT_NOT_FOUND_CACHE_TTL_MS = 10 * 60 * 1000;
// Security review M1 (fix round 1): the most decoded/decompressed response bytes this client will
// read from any single upstream call before giving up - counted off the actual byte stream
// (readCappedJson below), not trusted from a possibly-absent or dishonest Content-Length header,
// so a response that merely *declares* a small size but keeps sending bytes (or, over a real
// network, a small gzip stream that expands well past this while decompressing - Node's fetch
// decompresses transparently before handing this client a stream to read) is still caught.
const DEFAULT_MAX_RESPONSE_BYTES = 256 * 1024;
// Security review L6 (fix round 1): a per-*instance* ceiling on upstream GETs (every actual call
// to FMCSA - the carrier, authority and cargo-carried endpoints, and every retry of each) in any
// rolling one-minute window, independent of the gateway's own per-token rate limiter
// (services/gateway/src/rate-limit.ts, which bounds caller requests, not upstream calls one
// request can fan out into). Once exhausted, a lookup fails fast with a retryable upstream error
// rather than adding to whatever is already straining FMCSA (or this instance's own retry
// budget) - the same "fail safe, don't pile on" reasoning as the daily spend cap
// (services/gateway/src/spend-cap.ts) for model-provider calls.
const DEFAULT_MAX_UPSTREAM_GETS_PER_MINUTE = 30;
const UPSTREAM_GET_BUDGET_WINDOW_MS = 60_000;

// Security review L3 (fix round 1): schemas/common/VendorRegistration.schema.json's own `usdot`
// pattern - checked here, before this value (sourced from the upstream response, not from our own
// validated input) is reused to build two more outbound request paths. encodeURIComponent already
// keeps an arbitrary string from escaping the path structurally, but a dotNumber that doesn't even
// look like one is not a value this client should trust further at all.
const DOT_NUMBER_PATTERN = /^[0-9]{1,8}$/;

export interface FmcsaClientOptions {
  /** FMCSA_WEB_KEY. Never logged, never embedded in a thrown error's message - every message
   * built in this file is a fixed string plus an HTTP status code, never the request URL. */
  readonly webKey: string;
  readonly baseUrl?: string;
  /** Dependency-injected transport, for networkless tests. Defaults to the global `fetch`. */
  readonly fetchImpl?: typeof fetch;
  /** Injectable clock, for deterministic cache-expiry tests. Defaults to Date.now. */
  readonly now?: () => number;
  readonly requestTimeoutMs?: number;
  readonly maxRetries?: number;
  readonly maxCacheEntries?: number;
  readonly cacheTtlMs?: number;
  /** Security review L6 (fix round 1): how long a "not found" result is cached. Default 10
   * minutes - see the module-level constant's own comment. */
  readonly notFoundCacheTtlMs?: number;
  /** Security review M1 (fix round 1): the most decoded response bytes this client reads from a
   * single upstream call. Default 256 KB - see the module-level constant's own comment. */
  readonly maxResponseBytes?: number;
  /** Security review L6 (fix round 1): the per-instance upstream GET ceiling per rolling minute.
   * Default 30 - see the module-level constant's own comment. */
  readonly maxUpstreamGetsPerMinute?: number;
}

/** Security review L6 (fix round 1): 429 is deliberately excluded here and handled on its own,
 * closer to where it's thrown - see fetchResource's own comment on why it's never retried. */
function isRetryableServerErrorStatus(status: number): boolean {
  return status >= 500;
}

/** True when `error` is the caller's own AbortSignal firing (a client disconnect, or the
 * gateway's own request-level abort) rather than this request's per-attempt 5s timeout -
 * distinguishing the two matters because only the latter should ever be retried. Node's fetch
 * (undici) surfaces either as a DOMException named "AbortError"; the only way to tell them apart
 * is asking the signal that was actually passed to this attempt whether *it* is what fired. */
function isCallerAbort(outerSignal: AbortSignal | undefined): boolean {
  return outerSignal?.aborted ?? false;
}

export class FmcsaClient {
  private readonly webKey: string;
  private readonly baseUrl: string;
  private readonly fetchImpl: typeof fetch;
  private readonly now: () => number;
  private readonly requestTimeoutMs: number;
  private readonly maxRetries: number;
  private readonly maxResponseBytes: number;
  private readonly maxUpstreamGetsPerMinute: number;
  private readonly cache: LruCache<string, VendorRegistration>;
  private readonly notFoundCache: LruCache<string, true>;
  // Security review L6 (fix round 1): a fixed one-minute window, mirroring
  // services/gateway/src/spend-cap.ts's own UTC-midnight window shape at a smaller scale -
  // simpler than a continuous token-bucket refill, and "at most N per minute" doesn't call for
  // more precision than that.
  private upstreamGetBudgetRemaining: number;
  private upstreamGetBudgetResetAt: number;

  constructor(options: FmcsaClientOptions) {
    this.webKey = options.webKey;
    this.baseUrl = options.baseUrl ?? DEFAULT_BASE_URL;
    this.fetchImpl = options.fetchImpl ?? fetch;
    this.now = options.now ?? Date.now;
    this.requestTimeoutMs = options.requestTimeoutMs ?? DEFAULT_REQUEST_TIMEOUT_MS;
    this.maxRetries = options.maxRetries ?? DEFAULT_MAX_RETRIES;
    this.maxResponseBytes = options.maxResponseBytes ?? DEFAULT_MAX_RESPONSE_BYTES;
    this.maxUpstreamGetsPerMinute =
      options.maxUpstreamGetsPerMinute ?? DEFAULT_MAX_UPSTREAM_GETS_PER_MINUTE;
    this.cache = new LruCache({
      maxEntries: options.maxCacheEntries ?? DEFAULT_MAX_CACHE_ENTRIES,
      ttlMs: options.cacheTtlMs ?? DEFAULT_CACHE_TTL_MS,
      now: this.now,
    });
    this.notFoundCache = new LruCache({
      maxEntries: options.maxCacheEntries ?? DEFAULT_MAX_CACHE_ENTRIES,
      ttlMs: options.notFoundCacheTtlMs ?? DEFAULT_NOT_FOUND_CACHE_TTL_MS,
      now: this.now,
    });
    this.upstreamGetBudgetRemaining = this.maxUpstreamGetsPerMinute;
    this.upstreamGetBudgetResetAt = this.now() + UPSTREAM_GET_BUDGET_WINDOW_MS;
  }

  /**
   * Looks up one carrier or broker by USDOT or MC number. Throws FmcsaNotFoundError when FMCSA
   * has no match (fresh or cached - security review L6), or FmcsaUpstreamError for anything else
   * that keeps this from completing. The caller (services/gateway/src/fmcsa-route.ts) is expected
   * to have already validated that exactly one of `input.usdot`/`input.mcNumber` is set - this
   * trusts that invariant rather than re-checking it, since both callers in this repo (the route,
   * and this file's own tests) share the same generated FmcsaLookupInput type.
   *
   * `onUnrecognizedShape`, when given, is called at most once, synchronously, with the name of
   * every VendorRegistration field this lookup had to resolve as "unknown" because the upstream
   * value didn't match any shape this client recognizes (lead principle, fix round 1: log *which*
   * field, never the values) - never called at all when nothing was unrecognized, or when the
   * result came from either cache (the signal was already raised, if at all, the first time this
   * identifier was actually fetched).
   */
  async lookup(
    input: FmcsaLookupInput,
    signal?: AbortSignal,
    onUnrecognizedShape?: (fields: readonly string[]) => void,
  ): Promise<VendorRegistration> {
    const cacheKey = input.usdot !== null ? `usdot:${input.usdot}` : `mc:${input.mcNumber}`;
    const cached = this.cache.get(cacheKey);
    if (cached) return cached;
    if (this.notFoundCache.get(cacheKey)) throw new FmcsaNotFoundError();

    const carrierPath =
      input.usdot !== null
        ? `carriers/${encodeURIComponent(input.usdot)}`
        : `carriers/docket-number/${encodeURIComponent(input.mcNumber as string)}`;

    let carrierBody: unknown;
    try {
      carrierBody = await this.fetchResource(carrierPath, signal, false);
    } catch (error) {
      if (error instanceof FmcsaNotFoundError) this.notFoundCache.set(cacheKey, true);
      throw error;
    }
    const carrier = unwrapCarrierRecord(carrierBody);
    if (!carrier) {
      this.notFoundCache.set(cacheKey, true);
      throw new FmcsaNotFoundError();
    }

    const dotNumberRaw = carrier.dotNumber;
    const dotNumber =
      typeof dotNumberRaw === "number" ? String(dotNumberRaw) : String(dotNumberRaw ?? "").trim();
    // Security review L3 (fix round 1): a dotNumber that doesn't look like one is never reused to
    // build the two requests below, and is never cached either way (this is neither a resolved
    // registration nor a genuine "not found" - it's an upstream response this client can't trust).
    if (!DOT_NUMBER_PATTERN.test(dotNumber)) {
      throw new FmcsaUpstreamError("fmcsa carrier response had an unusable dotNumber", false);
    }

    const [authorityBody, cargoBody] = await Promise.all([
      this.fetchResource(`carriers/${encodeURIComponent(dotNumber)}/authority`, signal, true),
      this.fetchResource(`carriers/${encodeURIComponent(dotNumber)}/cargo-carried`, signal, true),
    ]);
    const authority = authorityBody === null ? null : unwrapCarrierRecord(authorityBody);
    const cargoDataAvailable = cargoBody !== null;
    const cargoEntries = cargoBody === null ? [] : unwrapEntryList(cargoBody);

    const registration = buildVendorRegistration({
      carrier,
      authority,
      cargoEntries,
      cargoDataAvailable,
      // Security review L7 (fix round 1): rounded down to the hour - see roundDownToHour's own
      // comment.
      checkedAt: new Date(roundDownToHour(this.now())).toISOString(),
    });

    // Security review L3 (fix round 1): validated against Homer's own generated contract before
    // this is ever cached or returned - catches a missing legalName (schemas/common/
    // VendorRegistration.schema.json requires minLength 1, so mapping.ts's own `?? ""` default
    // fails here rather than ever reaching a caller as "") and anything else about this response
    // that doesn't actually match the contract this client promises. Never cached on failure.
    const validation = validate<VendorRegistration>("VendorRegistration", registration);
    if (!validation.valid) {
      throw new FmcsaUpstreamError(
        "fmcsa produced a registration that failed Homer's own contract validation",
        false,
      );
    }

    if (onUnrecognizedShape) {
      const unrecognizedShapeFields: string[] = [];
      if (registration.authorities.some((authority_) => authority_.status === "unknown")) {
        unrecognizedShapeFields.push("authorityStatus");
      }
      if (isHouseholdGoodsShapeUnrecognized(cargoEntries, cargoDataAvailable)) {
        unrecognizedShapeFields.push("householdGoods");
      }
      if (unrecognizedShapeFields.length > 0) onUnrecognizedShape(unrecognizedShapeFields);
    }

    this.cache.set(cacheKey, registration);
    return registration;
  }

  /** Security review L6 (fix round 1): rolls the one-minute upstream-GET budget window and
   * reports whether one more upstream GET may be made right now, spending it if so. */
  private acquireUpstreamGetBudget(): boolean {
    const nowMs = this.now();
    if (nowMs >= this.upstreamGetBudgetResetAt) {
      this.upstreamGetBudgetRemaining = this.maxUpstreamGetsPerMinute;
      this.upstreamGetBudgetResetAt = nowMs + UPSTREAM_GET_BUDGET_WINDOW_MS;
    }
    if (this.upstreamGetBudgetRemaining <= 0) return false;
    this.upstreamGetBudgetRemaining -= 1;
    return true;
  }

  /**
   * Fetches one FMCSA endpoint, retrying once on a transient failure (a per-attempt timeout, a
   * network error, or any 5xx - never a 429, security review L6 below), and maps the result to a
   * typed outcome: the parsed JSON body (size-capped, security review M1), `null` when
   * `treatNotFoundAsNull` and the response was a 404 (the /authority and /cargo-carried
   * sub-lookups use this - "no data for an otherwise-real carrier" isn't a failure), or a thrown
   * FmcsaNotFoundError/FmcsaUpstreamError otherwise.
   */
  private async fetchResource(
    path: string,
    outerSignal: AbortSignal | undefined,
    treatNotFoundAsNull: boolean,
  ): Promise<unknown> {
    const url = `${this.baseUrl}/${path}?webKey=${encodeURIComponent(this.webKey)}`;

    let lastNetworkError: unknown;
    for (let attempt = 0; attempt <= this.maxRetries; attempt += 1) {
      // Security review L6 (fix round 1): checked on every attempt, including retries - a retry
      // is itself another upstream GET and must count against the same per-instance ceiling.
      if (!this.acquireUpstreamGetBudget()) {
        throw new FmcsaUpstreamError(
          "fmcsa upstream GET budget exhausted for this gateway instance",
          true,
        );
      }

      const timeoutSignal = AbortSignal.timeout(this.requestTimeoutMs);
      const attemptSignal = outerSignal
        ? AbortSignal.any([timeoutSignal, outerSignal])
        : timeoutSignal;

      let response: Response;
      try {
        // Security review L2 (fix round 1): never follow a redirect - FMCSA's own documented
        // endpoints don't redirect, and silently following one (to another origin, or even
        // within the same one) would resend this request - webKey query parameter included - to
        // a URL this client never chose. `redirect: "error"` makes fetch itself refuse instead.
        response = await this.fetchImpl(url, {
          method: "GET",
          signal: attemptSignal,
          redirect: "error",
        });
      } catch (error) {
        lastNetworkError = error;
        if (isCallerAbort(outerSignal) || attempt >= this.maxRetries) {
          // Either the caller's own signal fired (never retry that - there is no more time
          // budget to retry into) or the retry budget is exhausted. Fixed message: never
          // interpolates the caught error, the url, or the key (module note above).
          throw new FmcsaUpstreamError("fmcsa request failed (network error or timeout)", true);
        }
        continue;
      }

      if (response.status === 200) {
        return await readCappedJson(response, this.maxResponseBytes);
      }
      // Every other status is decided from the status line alone; release the socket now.
      await discardBody(response);
      if (response.status === 404) {
        if (treatNotFoundAsNull) return null;
        throw new FmcsaNotFoundError();
      }
      if (response.status === 401 || response.status === 403) {
        throw new FmcsaUpstreamError(
          `fmcsa rejected the configured web key (status ${response.status})`,
          false,
        );
      }
      if (response.status === 429) {
        // Security review L6 (fix round 1): never retried - retrying immediately into an
        // upstream that just told us to slow down only makes the rate limiting worse. Still
        // retryable from *our own caller's* point of view (a 503, like any other transient
        // upstream condition - services/gateway/src/fmcsa-route.ts maps `retryable` the same way
        // regardless of which upstream condition set it) - just not retried by this client.
        throw new FmcsaUpstreamError("fmcsa rate-limited this gateway instance (429)", true);
      }
      if (isRetryableServerErrorStatus(response.status)) {
        if (attempt < this.maxRetries) continue;
        throw new FmcsaUpstreamError(
          `fmcsa upstream server error (status ${response.status})`,
          true,
        );
      }
      throw new FmcsaUpstreamError(`unexpected fmcsa response (status ${response.status})`, false);
    }

    // Unreachable (the loop above always returns or throws before exhausting its iterations),
    // but keeps this function's return type honest for the compiler.
    throw lastNetworkError instanceof Error
      ? new FmcsaUpstreamError("fmcsa request failed (network error or timeout)", true)
      : new FmcsaUpstreamError("fmcsa request failed for an unknown reason", true);
  }
}
