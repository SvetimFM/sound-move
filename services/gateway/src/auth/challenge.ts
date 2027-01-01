/**
 * Challenges (ADR-0008: "Challenges are stateless and short-lived"). A challenge is a random
 * nonce plus its own expiry, MACed so the gateway never has to store it to later prove it issued
 * it - `ChallengeIssuer` creates and signs one; `verifyChallenge` checks a presented one's MAC and
 * expiry; `UsedChallengeTracker` is the one genuinely stateful (but bounded, per-instance,
 * expiry-bounded) piece: "the single instance also remembers used challenges until they expire,
 * so a challenge works once".
 */
import { randomBytes } from "node:crypto";
import { decodeToken, deriveTokenKeys, encodeToken } from "./tokens";

export interface ChallengePayload {
  /** 16 random bytes, base64url-encoded - both the source of this challenge's unguessability and
   * (via `UsedChallengeTracker`) the key its single use is tracked by. */
  readonly nonce: string;
  /** Epoch milliseconds this challenge stops being accepted. */
  readonly exp: number;
}

const CHALLENGE_LIFETIME_MS = 5 * 60 * 1000;
const NONCE_BYTES = 16;

export class ChallengeIssuer {
  private readonly signingKey: Buffer;
  private readonly now: () => number;

  constructor(secrets: readonly string[], now: () => number = Date.now) {
    // ADR-0008: "the first entry signs" - secrets[0]'s derived key, for this purpose only.
    this.signingKey = deriveTokenKeys(secrets, "challenge")[0] as Buffer;
    this.now = now;
  }

  issue(): { challenge: string; expiresAtMs: number } {
    const nonce = randomBytes(NONCE_BYTES).toString("base64url");
    const exp = this.now() + CHALLENGE_LIFETIME_MS;
    const payload: ChallengePayload = { nonce, exp };
    return { challenge: encodeToken(payload, this.signingKey), expiresAtMs: exp };
  }
}

/** Verifies `token`'s MAC (against any of `secrets`' derived challenge keys) and that it has not
 * expired as of `nowMs`. Returns the decoded payload, or `null` for any reason it's not
 * acceptable - malformed, wrong MAC, or expired - never throwing (SECURITY_BAR 6: "fail closed").
 * Does not check or record single use; call `UsedChallengeTracker.consume` with the result's
 * `nonce` for that. */
export function verifyChallenge(
  token: string,
  secrets: readonly string[],
  nowMs: number,
): ChallengePayload | null {
  const keys = deriveTokenKeys(secrets, "challenge");
  const payload = decodeToken<ChallengePayload>(token, keys);
  if (!payload) return null;
  if (typeof payload.nonce !== "string" || payload.nonce.length === 0) return null;
  if (typeof payload.exp !== "number" || !Number.isFinite(payload.exp)) return null;
  if (payload.exp <= nowMs) return null;
  return payload;
}

/**
 * Tracks which challenge nonces have already been spent (ADR-0008: "a challenge works once"; the
 * consequences section's own named gap: "per instance and lost on restart... the 5-minute expiry
 * bounds that gap" - this is exactly that per-instance memory, nothing more).
 *
 * Bounded two ways: `purgeExpired()` drops any entry whose challenge has already expired (run on
 * every `consume` call, so the set never holds more than "every challenge issued and not yet
 * expired" at once - the per-IP auth-route limiter already bounds how many that can be within one
 * 5-minute window), and `maxEntries` is a hard backstop against a flood of distinct challenges
 * arriving faster than this instance is being asked to verify-and-consume them to trigger that
 * purge: once at capacity, the oldest-inserted entry is evicted to make room for the new one
 * (`Map` preserves insertion order) - a false "not replayed" in that one pathological case is a
 * named, bounded gap (SECURITY_BAR 3), not a silent one, and strictly better than the gateway
 * itself falling over.
 */
export class UsedChallengeTracker {
  private readonly usedByNonce = new Map<string, number>();
  private readonly now: () => number;
  private readonly maxEntries: number;

  constructor(now: () => number = Date.now, maxEntries = 100_000) {
    this.now = now;
    this.maxEntries = maxEntries;
  }

  /** Returns `true` and records `nonce` as used (expiring at `expiresAtMs`) if it has not been
   * seen before; returns `false` - the challenge was already spent - without recording anything
   * again, if it has. */
  consume(nonce: string, expiresAtMs: number): boolean {
    this.purgeExpired();
    if (this.usedByNonce.has(nonce)) return false;
    if (this.usedByNonce.size >= this.maxEntries) {
      const oldest = this.usedByNonce.keys().next().value;
      if (oldest !== undefined) this.usedByNonce.delete(oldest);
    }
    this.usedByNonce.set(nonce, expiresAtMs);
    return true;
  }

  /** Security review L5: purges from the front of the map (`Map` preserves insertion order) and
   * stops at the first unexpired entry, instead of scanning every entry on every `consume` call
   * - insertion order roughly tracks expiry order (every challenge has the same fixed lifetime),
   * so this is normally exactly equivalent to scanning the whole map, at a fraction of the cost.
   *
   * Named, bounded gap (SECURITY_BAR 3), not a silent one: if a later-expiring challenge happens
   * to be *consumed* (and so inserted) before an earlier-expiring one - consumption order can
   * differ from issuance order - that earlier entry sits behind an unexpired one and stops the
   * scan before reaching it, so it is not purged this time even though it has itself expired.
   * This never weakens replay protection (a lookup by a *specific* nonce is unaffected by
   * whether some *other* nonce was purged yet, and `maxEntries`'s own eviction still bounds the
   * map's worst-case size) - the only cost is holding a few stale entries slightly longer than
   * the minimum possible. */
  private purgeExpired(): void {
    const nowMs = this.now();
    for (const [nonce, expiresAtMs] of this.usedByNonce) {
      if (expiresAtMs > nowMs) break;
      this.usedByNonce.delete(nonce);
    }
  }

  /** Test/diagnostic only - how many not-yet-expired challenges this instance currently
   * remembers as spent. */
  size(): number {
    this.purgeExpired();
    return this.usedByNonce.size;
  }
}
