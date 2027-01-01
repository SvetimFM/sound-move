/**
 * A tiny in-memory LRU cache with time-based expiry (docs/briefs/phase-1d-fmcsa-lookup.md: "An
 * in-memory LRU cache (at most 1,000 entries, 24 h TTL) is fine: this is public registration
 * data, not user data"). Built on a plain Map, which iterates in insertion order: a hit
 * deletes-and-reinserts its key to move it to the most-recently-used end, and `set` evicts the
 * least-recently-used (first) entry once the map is already at capacity. Not persisted - it
 * resets on process restart, which is fine for a stateless gateway (ADR-0007).
 */

export interface LruCacheOptions {
  /** Evict the least-recently-used entry once the cache holds this many. */
  readonly maxEntries: number;
  /** How long a stored entry stays valid, in milliseconds, before a `get` treats it as absent. */
  readonly ttlMs: number;
  /** Injectable clock, for deterministic expiry tests. Defaults to Date.now. */
  readonly now?: () => number;
}

interface Entry<V> {
  readonly value: V;
  readonly expiresAt: number;
}

export class LruCache<K, V> {
  private readonly maxEntries: number;
  private readonly ttlMs: number;
  private readonly now: () => number;
  private readonly map = new Map<K, Entry<V>>();

  constructor(options: LruCacheOptions) {
    this.maxEntries = options.maxEntries;
    this.ttlMs = options.ttlMs;
    this.now = options.now ?? Date.now;
  }

  /** Returns the cached value for `key`, or undefined when absent or expired. A hit bumps the
   * entry to most-recently-used; an expired entry is evicted immediately, not left for `set` to
   * find later. */
  get(key: K): V | undefined {
    const entry = this.map.get(key);
    if (!entry) return undefined;
    if (entry.expiresAt <= this.now()) {
      this.map.delete(key);
      return undefined;
    }
    this.map.delete(key);
    this.map.set(key, entry);
    return entry.value;
  }

  /** Stores `value` for `key` with a fresh TTL, evicting the least-recently-used entry first if
   * the cache is already at `maxEntries` (and `key` isn't itself already the one being
   * replaced). */
  set(key: K, value: V): void {
    this.map.delete(key);
    if (this.map.size >= this.maxEntries) {
      const oldestKey = this.map.keys().next().value;
      if (oldestKey !== undefined) this.map.delete(oldestKey);
    }
    this.map.set(key, { value, expiresAt: this.now() + this.ttlMs });
  }

  /** The number of entries currently held, including any not yet lazily expired - for tests. */
  get size(): number {
    return this.map.size;
  }
}
