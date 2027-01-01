import { describe, expect, it } from "vitest";
import { FailedAuthLogSampler, RateLimiter } from "../src/rate-limit";

/** security review M1: the auth per-IP limiter is keyed by caller-controlled input before any
 * auth check runs, so its own map must be bounded - unlike the per-token limiter the task routes
 * use, which is keyed by an already-attested install. */
describe("RateLimiter.maxEntries (security review M1)", () => {
  it("is unbounded by default - a flood of distinct keys all get their own bucket", () => {
    const limiter = new RateLimiter({ bucketCapacity: 1, refillPerMs: 0, maxConcurrent: 1 });
    for (let i = 0; i < 1_000; i += 1) limiter.tryAcquire(`key-${i}`);
    expect(limiter.size()).toBe(1_000);
  });

  it("never grows past maxEntries, evicting the oldest key first", () => {
    const limiter = new RateLimiter({
      bucketCapacity: 1,
      refillPerMs: 0,
      maxConcurrent: 1,
      maxEntries: 3,
    });
    limiter.tryAcquire("a");
    limiter.tryAcquire("b");
    limiter.tryAcquire("c");
    expect(limiter.size()).toBe(3);

    limiter.tryAcquire("d"); // forces "a" (oldest) out
    expect(limiter.size()).toBe(3);

    // "a" is gone - it gets a brand-new bucket (capacity 1, so this still succeeds once).
    const reAcquired = limiter.tryAcquire("a");
    expect(reAcquired).not.toBeNull();
    expect(limiter.size()).toBe(3); // "b" (now oldest) was evicted to make room
  });

  it("a sustained flood of distinct keys never exceeds maxEntries, however many requests arrive", () => {
    const limiter = new RateLimiter({
      bucketCapacity: 1,
      refillPerMs: 0,
      maxConcurrent: 1,
      maxEntries: 100,
    });
    for (let i = 0; i < 50_000; i += 1) limiter.tryAcquire(`attacker-key-${i}`);
    expect(limiter.size()).toBeLessThanOrEqual(100);
  });
});

/** security review N7: "failed-auth flooding" - a small global token bucket for failed auth,
 * sampling those log lines at most 1 per second plus a count of how many were suppressed. An
 * injectable clock makes this deterministic - no real timers, no flakiness. */
describe("FailedAuthLogSampler", () => {
  it("logs the very first event, with nothing suppressed", () => {
    const now = 0;
    const sampler = new FailedAuthLogSampler({ now: () => now });

    expect(sampler.record()).toEqual({ shouldLog: true, suppressedSinceLast: 0 });
  });

  it("suppresses subsequent events within the same window, without logging", () => {
    let now = 0;
    const sampler = new FailedAuthLogSampler({ minIntervalMs: 1_000, now: () => now });
    sampler.record(); // logged, t=0

    now = 100;
    expect(sampler.record()).toEqual({ shouldLog: false, suppressedSinceLast: 1 });
    now = 200;
    expect(sampler.record()).toEqual({ shouldLog: false, suppressedSinceLast: 2 });
    now = 999;
    expect(sampler.record()).toEqual({ shouldLog: false, suppressedSinceLast: 3 });
  });

  it("logs again once the interval elapses, reporting how many were suppressed since the last logged line", () => {
    let now = 0;
    const sampler = new FailedAuthLogSampler({ minIntervalMs: 1_000, now: () => now });
    sampler.record(); // logged, t=0
    now = 100;
    sampler.record(); // suppressed (1st)
    now = 500;
    sampler.record(); // suppressed (2nd)

    now = 1_000;
    expect(sampler.record()).toEqual({ shouldLog: true, suppressedSinceLast: 2 });
  });

  it("resets the suppressed count to 0 after a line is logged", () => {
    let now = 0;
    const sampler = new FailedAuthLogSampler({ minIntervalMs: 1_000, now: () => now });
    sampler.record(); // logged, t=0
    now = 1_000;
    sampler.record(); // logged again, nothing suppressed in between

    now = 1_001;
    expect(sampler.record()).toEqual({ shouldLog: false, suppressedSinceLast: 1 });
  });

  it("defaults to at most one logged line per second when no options are given", () => {
    const sampler = new FailedAuthLogSampler();
    const first = sampler.record();
    const second = sampler.record();

    expect(first.shouldLog).toBe(true);
    // Called back-to-back with the real clock, well under 1s apart - must be suppressed.
    expect(second.shouldLog).toBe(false);
  });

  it("a flood of 1,000 failed-auth events in one instant produces far fewer than 1,000 logged lines", () => {
    const now = 0;
    const sampler = new FailedAuthLogSampler({ minIntervalMs: 1_000, now: () => now });

    const samples = Array.from({ length: 1_000 }, () => sampler.record());

    const logged = samples.filter((s) => s.shouldLog);
    expect(logged).toHaveLength(1);
    expect(samples.at(-1)).toEqual({ shouldLog: false, suppressedSinceLast: 999 });
  });
});
