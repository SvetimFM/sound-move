import { describe, expect, it } from "vitest";
import { LruCache } from "../src/cache";

describe("LruCache", () => {
  it("returns undefined for a key that was never set", () => {
    const cache = new LruCache<string, number>({ maxEntries: 10, ttlMs: 1_000 });
    expect(cache.get("missing")).toBeUndefined();
  });

  it("returns a stored value before it expires", () => {
    let now = 0;
    const cache = new LruCache<string, number>({ maxEntries: 10, ttlMs: 1_000, now: () => now });
    cache.set("a", 1);
    now = 999;
    expect(cache.get("a")).toBe(1);
  });

  it("treats a value as absent once its TTL has elapsed, and evicts it", () => {
    let now = 0;
    const cache = new LruCache<string, number>({ maxEntries: 10, ttlMs: 1_000, now: () => now });
    cache.set("a", 1);
    now = 1_000; // expiresAt (0 + 1000) <= now (1000): expired
    expect(cache.get("a")).toBeUndefined();
    expect(cache.size).toBe(0);
  });

  it("evicts the least-recently-used entry once at capacity", () => {
    const cache = new LruCache<string, number>({ maxEntries: 2, ttlMs: 1_000 });
    cache.set("a", 1);
    cache.set("b", 2);
    cache.set("c", 3); // "a" is least-recently-used (never read) - evicted
    expect(cache.get("a")).toBeUndefined();
    expect(cache.get("b")).toBe(2);
    expect(cache.get("c")).toBe(3);
    expect(cache.size).toBe(2);
  });

  it("a get bumps recency, protecting a key from eviction that would otherwise be oldest", () => {
    const cache = new LruCache<string, number>({ maxEntries: 2, ttlMs: 1_000 });
    cache.set("a", 1);
    cache.set("b", 2);
    cache.get("a"); // "a" is now more recently used than "b"
    cache.set("c", 3); // "b" is now the least-recently-used - evicted instead of "a"
    expect(cache.get("b")).toBeUndefined();
    expect(cache.get("a")).toBe(1);
    expect(cache.get("c")).toBe(3);
  });

  it("re-setting an existing key refreshes its TTL and does not grow size", () => {
    let now = 0;
    const cache = new LruCache<string, number>({ maxEntries: 10, ttlMs: 1_000, now: () => now });
    cache.set("a", 1);
    now = 900;
    cache.set("a", 2); // refreshes expiresAt to 900 + 1000 = 1900
    now = 1_500;
    expect(cache.get("a")).toBe(2); // would be expired under the original 0+1000 TTL
    expect(cache.size).toBe(1);
  });

  it("never exceeds maxEntries even after many sets", () => {
    const cache = new LruCache<string, number>({ maxEntries: 3, ttlMs: 1_000 });
    for (let i = 0; i < 100; i += 1) cache.set(`key-${i}`, i);
    expect(cache.size).toBe(3);
  });
});
