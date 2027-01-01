import type { FmcsaLookupInput } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { FmcsaClient } from "../src/client";
import { FmcsaNotFoundError, FmcsaUpstreamError } from "../src/errors";
import {
  RAW_AUTHORITY_CARRIER_ONLY,
  RAW_CARGO_WITH_HOUSEHOLD_GOODS,
  RAW_CARRIER_ACTIVE,
} from "./raw-fixtures";

type ScriptEntry = { status: number; body?: unknown } | "network-error";

/** A scripted, dependency-injected replacement for the global `fetch` (mirrors packages/ai's
 * FakeAdapter): routes each call to a per-endpoint queue by matching the URL's path, so a test
 * can script the carrier, authority and cargo-carried calls independently and assert exactly how
 * many times each was actually called (proving retries and cache hits). An exhausted queue
 * repeats its last entry rather than throwing a test-harness error, so a test only needs to
 * script as many responses as it cares to distinguish. */
function makeScriptedFetch(script: {
  carrier?: readonly ScriptEntry[];
  authority?: readonly ScriptEntry[];
  cargo?: readonly ScriptEntry[];
  /** Called instead of resolving/rejecting normally, for endpoints that should "hang" until the
   * caller's AbortSignal fires - used to test the per-attempt timeout and caller-abort paths
   * without waiting out a real 5s default. */
  hang?: "carrier" | "authority" | "cargo";
}): { fetchImpl: typeof fetch; calls: string[] } {
  const calls: string[] = [];
  const cursors = { carrier: 0, authority: 0, cargo: 0 };

  const bucketFor = (url: string): "carrier" | "authority" | "cargo" => {
    if (url.includes("/authority")) return "authority";
    if (url.includes("/cargo-carried")) return "cargo";
    return "carrier";
  };

  const fetchImpl = (async (input: unknown, init?: RequestInit): Promise<Response> => {
    const url = String(input);
    calls.push(url);
    const bucket = bucketFor(url);

    if (script.hang === bucket) {
      const signal = init?.signal;
      return new Promise<Response>((_resolve, reject) => {
        const abort = () => reject(new DOMException("The operation was aborted.", "AbortError"));
        if (signal?.aborted) {
          abort();
          return;
        }
        signal?.addEventListener("abort", abort);
      });
    }

    const queue = script[bucket] ?? [];
    const index = cursors[bucket];
    cursors[bucket] += 1;
    const entry: ScriptEntry | undefined = queue[index] ?? queue[queue.length - 1];
    if (!entry) throw new Error(`no scripted response for "${bucket}" call #${index + 1}`);
    if (entry === "network-error") throw new TypeError("fetch failed");
    return new Response(JSON.stringify(entry.body ?? {}), { status: entry.status });
  }) as typeof fetch;

  return { fetchImpl, calls };
}

const BY_USDOT: FmcsaLookupInput = { usdot: "44110", mcNumber: null };
const BY_MC: FmcsaLookupInput = { usdot: null, mcNumber: "1515" };

const OK_AUTHORITY: ScriptEntry = { status: 200, body: RAW_AUTHORITY_CARRIER_ONLY };
const OK_CARGO: ScriptEntry = { status: 200, body: RAW_CARGO_WITH_HOUSEHOLD_GOODS };
const OK_CARRIER: ScriptEntry = { status: 200, body: RAW_CARRIER_ACTIVE };

function clientWith(
  script: Parameters<typeof makeScriptedFetch>[0],
  overrides: Partial<ConstructorParameters<typeof FmcsaClient>[0]> = {},
): { client: FmcsaClient; calls: string[] } {
  const { fetchImpl, calls } = makeScriptedFetch(script);
  const client = new FmcsaClient({
    webKey: "test-web-key",
    fetchImpl,
    requestTimeoutMs: 20,
    ...overrides,
  });
  return { client, calls };
}

describe("FmcsaClient.lookup - happy path", () => {
  it("resolves a lookup by usdot, calling the carrier, authority and cargo-carried endpoints once each", async () => {
    const { client, calls } = clientWith({
      carrier: [OK_CARRIER],
      authority: [OK_AUTHORITY],
      cargo: [OK_CARGO],
    });

    const result = await client.lookup(BY_USDOT);

    expect(result.usdot).toBe("44110");
    expect(result.legalName).toBe("GREYHOUND LINES INC");
    expect(result.authorities).toEqual([
      { kind: "carrier_common", status: "active" },
      { kind: "carrier_contract", status: "none" },
      { kind: "broker", status: "none" },
    ]);
    expect(result.householdGoods).toBe(true);
    expect(calls).toHaveLength(3);
    expect(calls[0]).toContain("/carriers/44110");
    expect(calls.some((c) => c.includes("/carriers/44110/authority"))).toBe(true);
    expect(calls.some((c) => c.includes("/carriers/44110/cargo-carried"))).toBe(true);
  });

  it("resolves a lookup by mcNumber via the docket-number endpoint", async () => {
    const { client, calls } = clientWith({
      carrier: [OK_CARRIER],
      authority: [OK_AUTHORITY],
      cargo: [OK_CARGO],
    });

    const result = await client.lookup(BY_MC);

    expect(result.usdot).toBe("44110"); // resolved from the carrier record's own dotNumber
    expect(calls[0]).toContain("/carriers/docket-number/1515");
  });
});

describe("FmcsaClient.lookup - not found", () => {
  it("throws FmcsaNotFoundError on a 404 from the main carrier lookup, without calling authority or cargo-carried", async () => {
    const { client, calls } = clientWith({ carrier: [{ status: 404 }] });

    await expect(client.lookup(BY_USDOT)).rejects.toBeInstanceOf(FmcsaNotFoundError);
    expect(calls).toHaveLength(1);
  });
});

describe("FmcsaClient.lookup - bad key", () => {
  it("throws a non-retryable FmcsaUpstreamError on a 401, with no retry", async () => {
    const { client, calls } = clientWith({ carrier: [{ status: 401 }] });

    const error = await client.lookup(BY_USDOT).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(FmcsaUpstreamError);
    expect((error as FmcsaUpstreamError).retryable).toBe(false);
    expect(calls).toHaveLength(1);
  });

  it("throws a non-retryable FmcsaUpstreamError on a 403 too", async () => {
    const { client } = clientWith({ carrier: [{ status: 403 }] });
    const error = await client.lookup(BY_USDOT).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(FmcsaUpstreamError);
    expect((error as FmcsaUpstreamError).retryable).toBe(false);
  });
});

describe("FmcsaClient.lookup - 5xx", () => {
  it("retries once on a 500 and still fails with a retryable FmcsaUpstreamError once the retry is exhausted", async () => {
    const { client, calls } = clientWith({ carrier: [{ status: 500 }, { status: 500 }] });

    const error = await client.lookup(BY_USDOT).catch((e: unknown) => e);

    expect(error).toBeInstanceOf(FmcsaUpstreamError);
    expect((error as FmcsaUpstreamError).retryable).toBe(true);
    expect(calls).toHaveLength(2); // the original attempt plus exactly one retry
  });

  it("succeeds when the retry recovers from a transient 500", async () => {
    const { client, calls } = clientWith({
      carrier: [{ status: 500 }, OK_CARRIER],
      authority: [OK_AUTHORITY],
      cargo: [OK_CARGO],
    });

    const result = await client.lookup(BY_USDOT);

    expect(result.legalName).toBe("GREYHOUND LINES INC");
    expect(
      calls.filter((c) => !c.includes("/authority") && !c.includes("/cargo-carried")),
    ).toHaveLength(2);
  });

  it("also retries on a plain network error, not just an HTTP 5xx", async () => {
    const { client, calls } = clientWith({ carrier: ["network-error", "network-error"] });

    const error = await client.lookup(BY_USDOT).catch((e: unknown) => e);

    expect(error).toBeInstanceOf(FmcsaUpstreamError);
    expect((error as FmcsaUpstreamError).retryable).toBe(true);
    expect(calls).toHaveLength(2);
  });
});

describe("FmcsaClient.lookup - timeout", () => {
  it("fails with a retryable FmcsaUpstreamError once both attempts exceed the per-attempt timeout", async () => {
    const { client, calls } = clientWith({ hang: "carrier" }, { requestTimeoutMs: 20 });

    const startedAt = Date.now();
    const error = await client.lookup(BY_USDOT).catch((e: unknown) => e);
    const elapsedMs = Date.now() - startedAt;

    expect(error).toBeInstanceOf(FmcsaUpstreamError);
    expect((error as FmcsaUpstreamError).retryable).toBe(true);
    expect(calls).toHaveLength(2); // one attempt, one retry, each with its own 20ms timeout
    expect(elapsedMs).toBeLessThan(1_000); // proves it didn't fall back to a real 5s default
  });

  it("stops at one attempt (no retry) when the caller's own AbortSignal fires, not the per-attempt timeout", async () => {
    const { client, calls } = clientWith(
      { hang: "carrier" },
      { requestTimeoutMs: 5_000 }, // large enough that only the external abort can end this
    );
    const controller = new AbortController();
    setTimeout(() => controller.abort(), 10);

    const startedAt = Date.now();
    const error = await client.lookup(BY_USDOT, controller.signal).catch((e: unknown) => e);
    const elapsedMs = Date.now() - startedAt;

    expect(error).toBeInstanceOf(FmcsaUpstreamError);
    expect(calls).toHaveLength(1); // the caller walked away - no point retrying
    expect(elapsedMs).toBeLessThan(1_000);
  });
});

describe("FmcsaClient.lookup - authority/cargo-carried sub-lookups degrade independently", () => {
  it("treats a 404 on /authority as 'no authority data' rather than failing the whole lookup", async () => {
    const { client } = clientWith({
      carrier: [OK_CARRIER],
      authority: [{ status: 404 }],
      cargo: [OK_CARGO],
    });

    const result = await client.lookup(BY_USDOT);

    expect(result.authorities).toEqual([
      { kind: "carrier_common", status: "none" },
      { kind: "carrier_contract", status: "none" },
      { kind: "broker", status: "none" },
    ]);
    expect(result.householdGoods).toBe(true);
  });

  it("treats a 404 on /cargo-carried as unknown household goods rather than failing the whole lookup", async () => {
    const { client } = clientWith({
      carrier: [OK_CARRIER],
      authority: [OK_AUTHORITY],
      cargo: [{ status: 404 }],
    });

    const result = await client.lookup(BY_USDOT);

    expect(result.householdGoods).toBeNull();
    expect(result.authorities[0]).toEqual({ kind: "carrier_common", status: "active" });
  });

  it("still fails the whole lookup when /authority has a non-404 upstream failure", async () => {
    const { client } = clientWith({
      carrier: [OK_CARRIER],
      authority: [{ status: 500 }, { status: 500 }],
      cargo: [OK_CARGO],
    });

    await expect(client.lookup(BY_USDOT)).rejects.toBeInstanceOf(FmcsaUpstreamError);
  });
});

describe("FmcsaClient.lookup - cache", () => {
  it("serves a second lookup for the same identifier from cache, without calling fetch again", async () => {
    const { client, calls } = clientWith({
      carrier: [OK_CARRIER],
      authority: [OK_AUTHORITY],
      cargo: [OK_CARGO],
    });

    const first = await client.lookup(BY_USDOT);
    const second = await client.lookup(BY_USDOT);

    expect(second).toEqual(first);
    expect(calls).toHaveLength(3); // not 6 - the second lookup never touched fetchImpl
  });

  it("fix round 1, item 9 (L6): caches a not-found result - a repeat lookup within the TTL does not call fetch again", async () => {
    const { client, calls } = clientWith({ carrier: [{ status: 404 }] });

    await expect(client.lookup(BY_USDOT)).rejects.toBeInstanceOf(FmcsaNotFoundError);
    await expect(client.lookup(BY_USDOT)).rejects.toBeInstanceOf(FmcsaNotFoundError);

    expect(calls).toHaveLength(1); // 0d831f8 called fetch twice here - not-found wasn't cached yet
  });

  it("fix round 1, item 9 (L6): expires a cached not-found result after 10 minutes, issuing a fresh request", async () => {
    let now = 0;
    const { fetchImpl, calls } = makeScriptedFetch({ carrier: [{ status: 404 }, { status: 404 }] });
    const client = new FmcsaClient({ webKey: "test-web-key", fetchImpl, now: () => now });

    await expect(client.lookup(BY_USDOT)).rejects.toBeInstanceOf(FmcsaNotFoundError);
    now = 10 * 60 * 1000; // exactly the default not-found TTL
    await expect(client.lookup(BY_USDOT)).rejects.toBeInstanceOf(FmcsaNotFoundError);

    expect(calls).toHaveLength(2);
  });

  it("fix round 1, item 9 (L6): a not-found result from unwrapCarrierRecord returning null on a 200 is also cached", async () => {
    const { client, calls } = clientWith({ carrier: [{ status: 200, body: [] }] }); // unwraps to null
    await expect(client.lookup(BY_USDOT)).rejects.toBeInstanceOf(FmcsaNotFoundError);
    await expect(client.lookup(BY_USDOT)).rejects.toBeInstanceOf(FmcsaNotFoundError);
    expect(calls).toHaveLength(1);
  });

  it("expires a cached entry once its TTL elapses, issuing fresh calls", async () => {
    let now = 0;
    const { fetchImpl, calls } = makeScriptedFetch({
      carrier: [OK_CARRIER, OK_CARRIER],
      authority: [OK_AUTHORITY, OK_AUTHORITY],
      cargo: [OK_CARGO, OK_CARGO],
    });
    const client = new FmcsaClient({
      webKey: "test-web-key",
      fetchImpl,
      now: () => now,
      cacheTtlMs: 1_000,
    });

    await client.lookup(BY_USDOT);
    now = 1_000; // TTL elapsed
    await client.lookup(BY_USDOT);

    expect(calls).toHaveLength(6); // 3 calls per lookup, cache missed both times
  });

  it("keys usdot and mcNumber lookups separately, even with the same digits", async () => {
    const { client, calls } = clientWith({
      carrier: [OK_CARRIER, OK_CARRIER],
      authority: [OK_AUTHORITY, OK_AUTHORITY],
      cargo: [OK_CARGO, OK_CARGO],
    });

    await client.lookup({ usdot: "1515", mcNumber: null });
    await client.lookup({ usdot: null, mcNumber: "1515" });

    expect(calls).toHaveLength(6); // two distinct cache keys - neither lookup was a cache hit
  });
});

describe("FmcsaClient.lookup - the web key never appears in a thrown error or the result", () => {
  // A distinctive, low-entropy, readable phrase rather than a random-looking token - a string
  // that merely *resembles* a credential (e.g. a "SECRET-..." label plus a hex-looking suffix)
  // is exactly the shape automated secret scanners (GitGuardian, on this repo's PRs) flag as a
  // likely real one, even though this is a hardcoded test literal with no relationship to any
  // actual credential.
  const secretKey = "fmcsa-webkey-should-never-be-logged-or-thrown-client-test";

  async function errorFor(script: Parameters<typeof makeScriptedFetch>[0]): Promise<unknown> {
    const { fetchImpl } = makeScriptedFetch(script);
    const client = new FmcsaClient({ webKey: secretKey, fetchImpl, requestTimeoutMs: 20 });
    return client.lookup(BY_USDOT).catch((e: unknown) => e);
  }

  it("is absent from a not-found error's message", async () => {
    const error = await errorFor({ carrier: [{ status: 404 }] });
    expect(String((error as Error).message)).not.toContain(secretKey);
  });

  it("is absent from a bad-key (401) error's message", async () => {
    const error = await errorFor({ carrier: [{ status: 401 }] });
    expect(String((error as Error).message)).not.toContain(secretKey);
  });

  it("is absent from a 5xx error's message", async () => {
    const error = await errorFor({ carrier: [{ status: 500 }, { status: 500 }] });
    expect(String((error as Error).message)).not.toContain(secretKey);
  });

  it("is absent from a network-error/timeout error's message", async () => {
    const error = await errorFor({ carrier: ["network-error", "network-error"] });
    expect(String((error as Error).message)).not.toContain(secretKey);
  });

  it("is absent from a successful result's JSON (it would never legitimately appear there anyway)", async () => {
    const { fetchImpl } = makeScriptedFetch({
      carrier: [OK_CARRIER],
      authority: [OK_AUTHORITY],
      cargo: [OK_CARGO],
    });
    const client = new FmcsaClient({ webKey: secretKey, fetchImpl });
    const result = await client.lookup(BY_USDOT);
    expect(JSON.stringify(result)).not.toContain(secretKey);
  });
});

describe("FmcsaClient.lookup - upstream response size cap (security review M1, fix round 1)", () => {
  /** A genuinely valid, parseable JSON document padded to `totalBytes`, streamed out in small
   * chunks with an independently-settable (possibly dishonest) Content-Length - so an old,
   * uncapped client successfully parses and resolves regardless of size, and the only thing that
   * can make a capped client differ is the cap itself. */
  function streamedJsonResponse(totalBytes: number, declaredContentLength: number): Response {
    const prefix = '{"dotNumber":44110,"legalName":"X","padding":"';
    const suffix = '"}';
    const paddingLength = Math.max(0, totalBytes - prefix.length - suffix.length);
    const bytes = new TextEncoder().encode(prefix + "a".repeat(paddingLength) + suffix);

    const chunkSize = 256;
    let offset = 0;
    const stream = new ReadableStream<Uint8Array>({
      pull(controller) {
        if (offset >= bytes.length) {
          controller.close();
          return;
        }
        const end = Math.min(offset + chunkSize, bytes.length);
        controller.enqueue(bytes.slice(offset, end));
        offset = end;
      },
    });
    return new Response(stream, {
      status: 200,
      headers: { "content-length": String(declaredContentLength) },
    });
  }

  it("rejects an oversized plain body using the declared Content-Length, with a non-retryable error", async () => {
    const fetchImpl = (async () => streamedJsonResponse(5_000, 5_000)) as typeof fetch;
    const client = new FmcsaClient({ webKey: "test-web-key", fetchImpl, maxResponseBytes: 1_000 });

    const error = await client.lookup(BY_USDOT).catch((e: unknown) => e);

    expect(error).toBeInstanceOf(FmcsaUpstreamError);
    expect((error as FmcsaUpstreamError).retryable).toBe(false);
  });

  it("rejects a response that expands past the cap while streaming, even though its declared Content-Length is small (a small gzip that decompresses large)", async () => {
    const fetchImpl = (async () => streamedJsonResponse(5_000, 50)) as typeof fetch;
    const client = new FmcsaClient({ webKey: "test-web-key", fetchImpl, maxResponseBytes: 1_000 });

    const error = await client.lookup(BY_USDOT).catch((e: unknown) => e);

    expect(error).toBeInstanceOf(FmcsaUpstreamError);
    expect((error as FmcsaUpstreamError).retryable).toBe(false);
  });

  it("still succeeds for a response within the cap", async () => {
    const { client } = clientWith(
      { carrier: [OK_CARRIER], authority: [OK_AUTHORITY], cargo: [OK_CARGO] },
      { maxResponseBytes: 1_000 },
    );
    const result = await client.lookup(BY_USDOT);
    expect(result.legalName).toBe("GREYHOUND LINES INC");
  });
});

describe("FmcsaClient.lookup - redirects are never followed (security review L2, fix round 1)", () => {
  it("passes redirect: 'error' on every upstream request", async () => {
    const seenRedirectOptions: Array<string | undefined> = [];
    const fetchImpl = (async (_input: unknown, init?: RequestInit) => {
      seenRedirectOptions.push(init?.redirect);
      // A minimal but valid carrier record, so the lookup runs all three calls (carrier,
      // authority, cargo-carried) to completion instead of throwing early on an unrelated check.
      return new Response(JSON.stringify({ dotNumber: 44110, legalName: "X" }), { status: 200 });
    }) as typeof fetch;

    const client = new FmcsaClient({ webKey: "test-web-key", fetchImpl });
    await client.lookup(BY_USDOT);

    // 0d831f8 never set this option at all, so every entry here would be `undefined`.
    expect(seenRedirectOptions.length).toBe(3);
    expect(seenRedirectOptions.every((r) => r === "error")).toBe(true);
  });
});

describe("FmcsaClient.lookup - dotNumber must look like one before reuse (security review L3, fix round 1)", () => {
  it("throws a non-retryable upstream error when the carrier record's dotNumber isn't digits-only, without calling authority or cargo-carried", async () => {
    const { client, calls } = clientWith({
      carrier: [{ status: 200, body: { ...RAW_CARRIER_ACTIVE, dotNumber: "4411/0/evil" } }],
    });

    const error = await client.lookup(BY_USDOT).catch((e: unknown) => e);

    expect(error).toBeInstanceOf(FmcsaUpstreamError);
    expect((error as FmcsaUpstreamError).retryable).toBe(false);
    expect(calls).toHaveLength(1); // never reused the bad value to build another request
  });

  it("accepts a numeric dotNumber up to 8 digits", async () => {
    const { client } = clientWith({
      carrier: [{ status: 200, body: { ...RAW_CARRIER_ACTIVE, dotNumber: 12345678 } }],
      authority: [OK_AUTHORITY],
      cargo: [OK_CARGO],
    });
    const result = await client.lookup(BY_USDOT);
    expect(result.usdot).toBe("12345678");
  });
});

describe("FmcsaClient.lookup - the mapped result is validated before caching (security review L3, fix round 1)", () => {
  it("throws a non-retryable upstream error, and does not cache, when the carrier has no legalName", async () => {
    const noLegalName = { dotNumber: 44110, allowToOperate: "Y", outOfService: "N" };
    const { client, calls } = clientWith({
      carrier: [
        { status: 200, body: noLegalName },
        { status: 200, body: noLegalName },
      ],
      authority: [OK_AUTHORITY],
      cargo: [OK_CARGO],
    });

    const first = await client.lookup(BY_USDOT).catch((e: unknown) => e);
    expect(first).toBeInstanceOf(FmcsaUpstreamError);
    expect((first as FmcsaUpstreamError).retryable).toBe(false);

    const second = await client.lookup(BY_USDOT).catch((e: unknown) => e);
    expect(second).toBeInstanceOf(FmcsaUpstreamError);

    // Not cached: the second lookup issued a fresh carrier request rather than reusing a cached
    // (or cached-error) outcome from the first.
    const carrierCalls = calls.filter(
      (c) => !c.includes("/authority") && !c.includes("/cargo-carried"),
    );
    expect(carrierCalls).toHaveLength(2);
  });
});

describe("FmcsaClient.lookup - 429 is never retried (security review L6, fix round 1)", () => {
  it("fails immediately on a 429 with a retryable upstream error, issuing exactly one request", async () => {
    const { client, calls } = clientWith({ carrier: [{ status: 429 }, { status: 429 }] });

    const error = await client.lookup(BY_USDOT).catch((e: unknown) => e);

    expect(error).toBeInstanceOf(FmcsaUpstreamError);
    expect((error as FmcsaUpstreamError).retryable).toBe(true);
    expect(calls).toHaveLength(1); // 0d831f8 retried a 429 once, same as a 5xx
  });
});

describe("FmcsaClient.lookup - per-instance upstream GET budget (security review L6, fix round 1)", () => {
  it("returns a retryable upstream error, without calling fetch, once the per-minute budget is exhausted", async () => {
    const { client, calls } = clientWith(
      { carrier: [{ status: 404 }] },
      { maxUpstreamGetsPerMinute: 1 },
    );

    await expect(client.lookup({ usdot: "11111111", mcNumber: null })).rejects.toBeInstanceOf(
      FmcsaNotFoundError,
    );
    expect(calls).toHaveLength(1);

    const error = await client
      .lookup({ usdot: "22222222", mcNumber: null })
      .catch((e: unknown) => e);
    expect(error).toBeInstanceOf(FmcsaUpstreamError);
    expect((error as FmcsaUpstreamError).retryable).toBe(true);
    expect(calls).toHaveLength(1); // the second lookup never reached fetchImpl at all
  });

  it("refills the budget on the next one-minute window", async () => {
    let now = 0;
    const { fetchImpl, calls } = makeScriptedFetch({
      carrier: [{ status: 404 }, { status: 404 }],
    });
    const client = new FmcsaClient({
      webKey: "test-web-key",
      fetchImpl,
      now: () => now,
      maxUpstreamGetsPerMinute: 1,
    });

    await expect(client.lookup({ usdot: "11111111", mcNumber: null })).rejects.toBeInstanceOf(
      FmcsaNotFoundError,
    );
    now = 60_000;
    await expect(client.lookup({ usdot: "22222222", mcNumber: null })).rejects.toBeInstanceOf(
      FmcsaNotFoundError,
    );

    expect(calls).toHaveLength(2);
  });
});

describe("FmcsaClient.lookup - checkedAt is rounded down to the hour (security review L7, fix round 1)", () => {
  it("rounds checkedAt down to the top of the hour", async () => {
    const fixedNow = new Date("2026-10-09T12:47:33.918Z").getTime();
    const { client } = clientWith(
      { carrier: [OK_CARRIER], authority: [OK_AUTHORITY], cargo: [OK_CARGO] },
      { now: () => fixedNow },
    );

    const result = await client.lookup(BY_USDOT);

    expect(result.checkedAt).toBe("2026-10-09T12:00:00.000Z");
  });
});

describe("FmcsaClient.lookup - unrecognized-shape signal (lead principle, fix round 1)", () => {
  it("calls onUnrecognizedShape with ['authorityStatus'] when an authority status is unrecognized", async () => {
    const { client } = clientWith({
      carrier: [OK_CARRIER],
      authority: [
        {
          status: 200,
          body: {
            commonAuthorityStatus: "Z",
            contractAuthorityStatus: "N",
            brokerAuthorityStatus: "N",
          },
        },
      ],
      cargo: [OK_CARGO],
    });

    const seen: Array<readonly string[]> = [];
    const result = await client.lookup(BY_USDOT, undefined, (fields) => seen.push(fields));

    expect(result.authorities[0]).toEqual({ kind: "carrier_common", status: "unknown" });
    expect(seen).toEqual([["authorityStatus"]]);
  });

  it("calls onUnrecognizedShape with ['householdGoods'] when cargo entries exist but none parse", async () => {
    const { client } = clientWith({
      carrier: [OK_CARRIER],
      authority: [OK_AUTHORITY],
      cargo: [{ status: 200, body: [{ someOtherField: "x" }] }],
    });

    const seen: Array<readonly string[]> = [];
    await client.lookup(BY_USDOT, undefined, (fields) => seen.push(fields));

    expect(seen).toEqual([["householdGoods"]]);
  });

  it("never calls onUnrecognizedShape on an ordinary successful lookup", async () => {
    const { client } = clientWith({
      carrier: [OK_CARRIER],
      authority: [OK_AUTHORITY],
      cargo: [OK_CARGO],
    });

    const seen: Array<readonly string[]> = [];
    await client.lookup(BY_USDOT, undefined, (fields) => seen.push(fields));

    expect(seen).toEqual([]);
  });
});

describe("FmcsaClient.lookup - body handling after the security re-check (N1, N2, lead fix)", () => {
  /** A 200 body that sends one chunk and then fails, like a dropped socket mid-read. */
  function failingMidBodyResponse(): Response {
    let sent = false;
    const stream = new ReadableStream<Uint8Array>({
      pull(controller) {
        if (!sent) {
          sent = true;
          controller.enqueue(new TextEncoder().encode('{"content":'));
          return;
        }
        controller.error(new Error("socket hang up"));
      },
    });
    return new Response(stream, { status: 200 });
  }

  /** A body that records whether the client cancelled it. */
  function trackedResponse(status: number, headers: Record<string, string>) {
    const state = { cancelled: false };
    const stream = new ReadableStream<Uint8Array>({
      pull() {
        // Never produces data: a client that tried to read it would hang until the test times out.
      },
      cancel() {
        state.cancelled = true;
      },
    });
    return { response: new Response(stream, { status, headers }), state };
  }

  it("types a body that fails mid-read as a retryable upstream error, not an untyped one", async () => {
    const fetchImpl = (async () => failingMidBodyResponse()) as typeof fetch;
    const client = new FmcsaClient({ webKey: "test-web-key", fetchImpl, maxRetries: 0 });

    const error = await client.lookup(BY_USDOT).catch((e: unknown) => e);

    expect(error).toBeInstanceOf(FmcsaUpstreamError);
    expect((error as FmcsaUpstreamError).retryable).toBe(true);
    expect((error as Error).message).not.toContain("socket hang up");
  });

  it("cancels the body when the declared Content-Length is over the cap", async () => {
    const { response, state } = trackedResponse(200, { "content-length": "5000" });
    const fetchImpl = (async () => response) as typeof fetch;
    const client = new FmcsaClient({ webKey: "test-web-key", fetchImpl, maxResponseBytes: 1_000 });

    const error = await client.lookup(BY_USDOT).catch((e: unknown) => e);

    expect(error).toBeInstanceOf(FmcsaUpstreamError);
    expect(state.cancelled).toBe(true);
  });

  it("cancels the body of a non-200 response instead of leaving the socket open", async () => {
    const { response, state } = trackedResponse(404, {});
    const fetchImpl = (async () => response) as typeof fetch;
    const client = new FmcsaClient({ webKey: "test-web-key", fetchImpl });

    const error = await client.lookup(BY_USDOT).catch((e: unknown) => e);

    expect(error).toBeInstanceOf(FmcsaNotFoundError);
    expect(state.cancelled).toBe(true);
  });
});
