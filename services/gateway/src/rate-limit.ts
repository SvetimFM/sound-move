/**
 * In-memory per-token abuse limits (security review M2): a token bucket for request rate, plus a
 * concurrency cap for simultaneous in-flight requests, both keyed by the caller's bearer token.
 * Holds counters only - a token string and a few numbers per entry - never request content, and
 * never persisted; it resets on process restart, which is fine for a stateless gateway (ADR-0007)
 * running as a single instance.
 */

export interface RateLimiterOptions {
  /** Maximum requests a single token can have "saved up" at once. */
  readonly bucketCapacity: number;
  /** Bucket refill rate, in tokens per millisecond (e.g. 1/1000 is one request per second). */
  readonly refillPerMs: number;
  /** Maximum requests from one token in flight at the same time. */
  readonly maxConcurrent: number;
  /**
   * Security review M1: bounds this limiter's own memory against a flood of distinct keys.
   * `undefined` (the default) means unbounded - safe only when every key this instance will
   * ever see already had to pass an expensive check to exist in the first place (the task
   * routes' own limiter, keyed by an attested install's `installId`). The auth routes' per-IP
   * limiter (`./auth/routes.ts`) is keyed by caller-controlled input *before* any auth check, so
   * it always sets this.
   *
   * When set, the oldest-inserted entry is evicted once the map would grow past this size
   * (`Map` preserves insertion order) - a named, bounded gap (SECURITY_BAR 3), not a silent
   * one: a legitimate caller evicted this way just gets a fresh bucket next time (indistinguishable
   * from its first-ever request), and an attacker who floods fast enough to force evictions is
   * already bounded by how fast this same map can be made to grow.
   */
  readonly maxEntries?: number;
}

interface TokenState {
  tokens: number;
  lastRefillAt: number;
  inFlight: number;
}

export type Release = () => void;

export class RateLimiter {
  private readonly options: RateLimiterOptions;
  private readonly state = new Map<string, TokenState>();

  constructor(options: RateLimiterOptions) {
    this.options = options;
  }

  private stateFor(key: string): TokenState {
    const existing = this.state.get(key);
    if (existing) return existing;
    if (this.options.maxEntries !== undefined && this.state.size >= this.options.maxEntries) {
      const oldest = this.state.keys().next().value;
      if (oldest !== undefined) this.state.delete(oldest);
    }
    const created: TokenState = {
      tokens: this.options.bucketCapacity,
      lastRefillAt: Date.now(),
      inFlight: 0,
    };
    this.state.set(key, created);
    return created;
  }

  /** Test/diagnostic only - how many distinct keys this instance currently holds state for. */
  size(): number {
    return this.state.size;
  }

  private refill(entry: TokenState): void {
    const now = Date.now();
    const elapsedMs = now - entry.lastRefillAt;
    if (elapsedMs <= 0) return;
    entry.tokens = Math.min(
      this.options.bucketCapacity,
      entry.tokens + elapsedMs * this.options.refillPerMs,
    );
    entry.lastRefillAt = now;
  }

  /**
   * Attempts to admit one request for `key` (the caller's bearer token). On success, spends one
   * bucket token and one concurrency slot, returning a `Release` the caller must call exactly
   * once (success or failure) when the request finishes. Returns `null` to mean "reject this
   * request" - the bucket is empty, or the token already has `maxConcurrent` requests in flight.
   */
  tryAcquire(key: string): Release | null {
    const entry = this.stateFor(key);
    this.refill(entry);

    if (entry.inFlight >= this.options.maxConcurrent || entry.tokens < 1) {
      return null;
    }

    entry.tokens -= 1;
    entry.inFlight += 1;
    let released = false;
    return () => {
      if (released) return;
      released = true;
      entry.inFlight = Math.max(0, entry.inFlight - 1);
    };
  }
}

/**
 * Samples failed-auth log lines (security review N7: "failed-auth flooding"). A caller sending no
 * token, a malformed header or the wrong token has no valid identity to key a per-token bucket by
 * - `RateLimiter` above runs *after* auth and never even sees that traffic - so an unbounded
 * flood of invalid-token requests would otherwise still produce one log line per request. This is
 * a single *global* bucket (not keyed at all) of capacity 1: "logged" is a yes/no per event, not a
 * quantity to save up, so capacity beyond 1 would let a burst through at the start of every
 * window. Every suppressed attempt between two logged ones is still counted, and the next line
 * that does get through reports exactly how many were suppressed since the last one - so the
 * total failed-auth volume is still visible, just not at one log line per request.
 */
export interface FailedAuthLogSamplerOptions {
  /** Minimum real-world ms between two logged failed-auth lines (default 1000 - "at most 1 per
   * second plus a count"). */
  readonly minIntervalMs?: number;
  /** Injectable clock, for deterministic tests. Defaults to `Date.now`. */
  readonly now?: () => number;
}

export interface FailedAuthLogSample {
  /** True when this event should produce its own log line. */
  readonly shouldLog: boolean;
  /** Failed-auth events since (and not including) the last logged one - 0 on the very first
   * event, and on every logged event that immediately follows another logged event. */
  readonly suppressedSinceLast: number;
}

const DEFAULT_FAILED_AUTH_MIN_INTERVAL_MS = 1_000;

export class FailedAuthLogSampler {
  private readonly minIntervalMs: number;
  private readonly now: () => number;
  private lastLoggedAt: number | null = null;
  private suppressedSinceLast = 0;

  constructor(options: FailedAuthLogSamplerOptions = {}) {
    this.minIntervalMs = options.minIntervalMs ?? DEFAULT_FAILED_AUTH_MIN_INTERVAL_MS;
    this.now = options.now ?? Date.now;
  }

  /** Records one failed-auth event and reports whether it should produce a log line. */
  record(): FailedAuthLogSample {
    const now = this.now();
    if (this.lastLoggedAt === null || now - this.lastLoggedAt >= this.minIntervalMs) {
      const suppressedSinceLast = this.suppressedSinceLast;
      this.lastLoggedAt = now;
      this.suppressedSinceLast = 0;
      return { shouldLog: true, suppressedSinceLast };
    }
    this.suppressedSinceLast += 1;
    return { shouldLog: false, suppressedSinceLast: this.suppressedSinceLast };
  }
}
