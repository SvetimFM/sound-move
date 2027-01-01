import { describe, expect, it } from "vitest";
import { ChallengeIssuer, UsedChallengeTracker, verifyChallenge } from "../../src/auth/challenge";

const SECRET_A = "a".repeat(32);
const SECRET_B = "b".repeat(40);

describe("ChallengeIssuer / verifyChallenge", () => {
  it("issues a challenge that verifies with the same secret", () => {
    const now = 1_000_000;
    const issuer = new ChallengeIssuer([SECRET_A], () => now);
    const { challenge, expiresAtMs } = issuer.issue();
    expect(expiresAtMs).toBe(now + 5 * 60 * 1000);
    expect(verifyChallenge(challenge, [SECRET_A], now)).toMatchObject({ exp: expiresAtMs });
  });

  it("expires after 5 minutes", () => {
    let now = 1_000_000;
    const issuer = new ChallengeIssuer([SECRET_A], () => now);
    const { challenge } = issuer.issue();
    now += 5 * 60 * 1000 + 1;
    expect(verifyChallenge(challenge, [SECRET_A], now)).toBeNull();
  });

  it("is valid up to, but not including, its own expiry instant", () => {
    const now = 1_000_000;
    const issuer = new ChallengeIssuer([SECRET_A], () => now);
    const { challenge, expiresAtMs } = issuer.issue();
    expect(verifyChallenge(challenge, [SECRET_A], expiresAtMs - 1)).not.toBeNull();
    expect(verifyChallenge(challenge, [SECRET_A], expiresAtMs)).toBeNull();
  });

  it("rejects a challenge verified against a different secret", () => {
    const issuer = new ChallengeIssuer([SECRET_A], () => 0);
    const { challenge } = issuer.issue();
    expect(verifyChallenge(challenge, [SECRET_B], 0)).toBeNull();
  });

  it("verifies against a rotated secret list (old secret still verifies)", () => {
    const issuer = new ChallengeIssuer([SECRET_A], () => 0);
    const { challenge } = issuer.issue();
    expect(verifyChallenge(challenge, [SECRET_B, SECRET_A], 0)).not.toBeNull();
  });

  it("rejects a tampered challenge", () => {
    const issuer = new ChallengeIssuer([SECRET_A], () => 0);
    const { challenge } = issuer.issue();
    expect(verifyChallenge(`${challenge}x`, [SECRET_A], 0)).toBeNull();
  });

  it("rejects garbage input without throwing", () => {
    expect(() => verifyChallenge("garbage", [SECRET_A], 0)).not.toThrow();
    expect(verifyChallenge("garbage", [SECRET_A], 0)).toBeNull();
  });

  it("issues a different nonce each time", () => {
    const issuer = new ChallengeIssuer([SECRET_A], () => 0);
    const a = issuer.issue();
    const b = issuer.issue();
    expect(a.challenge).not.toBe(b.challenge);
  });
});

describe("UsedChallengeTracker", () => {
  it("accepts the first use and rejects a replay of the same nonce", () => {
    const tracker = new UsedChallengeTracker(() => 0);
    expect(tracker.consume("nonce-1", 1000)).toBe(true);
    expect(tracker.consume("nonce-1", 1000)).toBe(false);
  });

  it("tracks distinct nonces independently", () => {
    const tracker = new UsedChallengeTracker(() => 0);
    expect(tracker.consume("nonce-1", 1000)).toBe(true);
    expect(tracker.consume("nonce-2", 1000)).toBe(true);
  });

  it("allows reuse of a nonce once its own expiry has passed and been purged", () => {
    let now = 0;
    const tracker = new UsedChallengeTracker(() => now);
    expect(tracker.consume("nonce-1", 1000)).toBe(true);
    now = 1001;
    // The purge runs on the next consume() call (for any nonce) - a later call for the *same*
    // nonce past its own expiry is treated as fresh, since nothing still remembers it as used.
    expect(tracker.consume("nonce-1", 2000)).toBe(true);
  });

  it("evicts the oldest entry once at capacity, rather than growing unbounded", () => {
    const tracker = new UsedChallengeTracker(() => 0, 2);
    expect(tracker.consume("a", 1_000_000)).toBe(true);
    expect(tracker.consume("b", 1_000_000)).toBe(true);
    expect(tracker.size()).toBe(2);
    expect(tracker.consume("c", 1_000_000)).toBe(true);
    expect(tracker.size()).toBe(2);
    // "a" was evicted to make room for "c" - consuming it again looks like a fresh nonce, a
    // named, bounded gap (SECURITY_BAR 3), not a crash or unbounded growth.
    expect(tracker.consume("a", 1_000_000)).toBe(true);
  });

  // Security review L5: purging from the front and stopping at the first unexpired entry.
  describe("purge order (security review L5)", () => {
    it("purges every expired entry when insertion order matches expiry order (the common case)", () => {
      let now = 0;
      const tracker = new UsedChallengeTracker(() => now);
      tracker.consume("expires-100", 100);
      tracker.consume("expires-200", 200);
      tracker.consume("expires-300", 300);
      expect(tracker.size()).toBe(3);

      now = 250; // past "expires-100" and "expires-200", not yet past "expires-300"
      tracker.consume("trigger-purge", 1000); // any consume() call runs the purge first
      // Both expired entries were purged; the unexpired one and the new one remain.
      expect(tracker.size()).toBe(2);
      // The purged nonces are "fresh" again - nothing remembers them as used any more.
      expect(tracker.consume("expires-100", 2000)).toBe(true);
      expect(tracker.consume("expires-200", 2000)).toBe(true);
    });

    it("stops at the first unexpired entry - a later-expiring challenge inserted before an earlier-expiring one shields it from purging this time (the named eviction gap)", () => {
      let now = 0;
      const tracker = new UsedChallengeTracker(() => now);
      // Consumption order can differ from issuance order: this challenge expires *late* but is
      // consumed (and so inserted) *first*.
      tracker.consume("late-expiry", 1000);
      // This one expires *early* but is consumed (inserted) *second*.
      tracker.consume("early-expiry", 100);

      now = 500; // "early-expiry" has expired; "late-expiry" has not.
      tracker.consume("trigger-purge", 2000);

      // The scan starts at "late-expiry" (not yet expired at t=500) and stops immediately, so
      // "early-expiry" - already expired - is never reached this time. Nothing was purged.
      expect(tracker.size()).toBe(3);
      // This never weakens replay protection: "early-expiry" is still correctly remembered as
      // used (a `Map.has` lookup doesn't care whether an entry is stale), so a replay of it is
      // still rejected.
      expect(tracker.consume("early-expiry", 100)).toBe(false);
    });
  });
});
