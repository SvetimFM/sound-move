/**
 * POST /v1/lookups/fmcsa (docs/briefs/phase-1d-fmcsa-lookup.md). Reuses the shared auth and
 * rate-limit middleware app.test.ts already exercises exhaustively for every other route, so
 * this file focuses on what's new here: the no-key-configured 503, the FmcsaClient error
 * mapping (not found, bad key, 5xx, timeout), input validation, and the key never appearing in
 * logs. FmcsaClient's own retry/cache/mapping behavior has its own exhaustive, networkless test
 * suite in packages/fmcsa/test/ - this file only proves the *route* wires it correctly.
 */
import { validate } from "@homer/contracts";
import { FmcsaClient, FmcsaOpenData } from "@homer/fmcsa";
import { describe, expect, it, vi } from "vitest";
import { createApp } from "../src/app";
import type { Env } from "../src/env";
import type { LogFields, Logger } from "../src/logger";

const TOKEN = "test-dev-token-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"; // >= 32 chars
const fakeEnv: Env = {
  adaptionApiKey: "fake-provider-key",
  anthropicApiKey: null,
  gatewayDevToken: [TOKEN],
  fmcsaWebKey: null,
  dailySpendCapUsd: 25,
  gatewayTokenSecret: null,
  gatewayAppAttestAllowDevelopment: false,
  gatewayAppId: "U7ZH28L48F.fm.svetim.homer",
};

function capturingLogger(): { logger: Logger; entries: LogFields[] } {
  const entries: LogFields[] = [];
  return { logger: { log: (fields) => entries.push(fields) }, entries };
}

function authHeaders(token: string = TOKEN): Record<string, string> {
  return { Authorization: `Bearer ${token}`, "Content-Type": "application/json" };
}

const FMCSA_PATH = "/v1/lookups/fmcsa";

type BucketResult = { status: number; body?: unknown } | "hang" | "network-error";

/** A fixed-per-endpoint fake `fetch` (no queue): every call to a given endpoint gets the same
 * scripted result, which is enough here since the app layer only needs to prove each terminal
 * outcome maps to the right response/log - FmcsaClient's own retry counting is proven in
 * packages/fmcsa/test/client.test.ts, not re-proven here. */
function fakeFmcsaFetch(buckets: {
  carrier?: BucketResult;
  authority?: BucketResult;
  cargo?: BucketResult;
}): typeof fetch {
  return (async (input: unknown, init?: RequestInit): Promise<Response> => {
    const url = String(input);
    const bucket = url.includes("/authority")
      ? "authority"
      : url.includes("/cargo-carried")
        ? "cargo"
        : "carrier";
    const result = buckets[bucket] ?? { status: 200, body: {} };
    if (result === "network-error") throw new TypeError("fetch failed");
    if (result === "hang") {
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
    return new Response(JSON.stringify(result.body ?? {}), { status: result.status });
  }) as typeof fetch;
}

const RAW_CARRIER = {
  dotNumber: 44110,
  mcNumber: "1515",
  legalName: "GREYHOUND LINES INC",
  dbaName: null,
  allowToOperate: "Y",
  outOfService: "N",
  outOfServiceDate: null,
  safetyRating: "Satisfactory",
};
const RAW_AUTHORITY = {
  commonAuthorityStatus: "A",
  contractAuthorityStatus: "N",
  brokerAuthorityStatus: "N",
};
const RAW_CARGO = [{ cargoClassDesc: "Household Goods" }];

function appWithClient(
  buckets: Parameters<typeof fakeFmcsaFetch>[0],
  options: { webKey?: string; requestTimeoutMs?: number; logger?: Logger } = {},
) {
  const client = new FmcsaClient({
    webKey: options.webKey ?? "fake-fmcsa-web-key",
    fetchImpl: fakeFmcsaFetch(buckets),
    requestTimeoutMs: options.requestTimeoutMs ?? 20,
  });
  const { logger, entries } = options.logger
    ? { logger: options.logger, entries: [] as LogFields[] }
    : capturingLogger();
  const app = createApp({
    env: fakeEnv,
    version: "0",
    runDeps: { adapters: {}, router: {} },
    fmcsaClient: client,
    logger,
  });
  return { app, entries };
}

describe("POST /v1/lookups/fmcsa - unavailable", () => {
  it("returns 503 and logs lookup_unavailable when no FmcsaClient is configured (FMCSA_WEB_KEY unset)", async () => {
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: {}, router: {} },
      logger,
      // fmcsaClient omitted entirely, like every pre-existing test in app.test.ts/app-inventory.test.ts
    });

    const res = await app.request(FMCSA_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ usdot: "44110", mcNumber: null }),
    });

    expect(res.status).toBe(503);
    expect(await res.json()).toEqual({ error: "lookup unavailable" });
    expect(entries).toHaveLength(1);
    expect(entries[0]).toMatchObject({ outcome: "lookup_unavailable", task: "fmcsa_lookup" });
  });

  it("returns 503 when fmcsaClient is explicitly null", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: {}, router: {} },
      fmcsaClient: null,
      logger,
    });

    const res = await app.request(FMCSA_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ usdot: "44110", mcNumber: null }),
    });

    expect(res.status).toBe(503);
  });
});

describe("POST /v1/lookups/fmcsa - from FMCSA's open data, without a key", () => {
  const ask = async (answer: (url: string) => Response) => {
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: {}, router: {} },
      fmcsaClient: new FmcsaOpenData({ fetchImpl: async (url) => answer(String(url)) }),
      logger,
    });
    const res = await app.request(FMCSA_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ usdot: "44110", mcNumber: null }),
    });
    return { status: res.status, body: await res.json(), outcome: entries[0]?.outcome };
  };

  it("answers in the same shape, and says which source it was", async () => {
    const row = { dot_number: "44110", status_code: "A", legal_name: "GREYHOUND LINES INC" };
    const { status, body, outcome } = await ask((url) =>
      Response.json(url.includes("az4n-8mr2") ? [row] : []),
    );
    expect(status).toBe(200);
    expect(validate("VendorRegistration", body)).toMatchObject({ valid: true });
    expect(body).toMatchObject({ source: "fmcsa_open_data", usdot: "44110" });
    expect(outcome).toBe("success");
  });

  it("keeps not found and not reachable apart", async () => {
    expect(await ask(() => Response.json([]))).toMatchObject({ status: 404, outcome: "not_found" });
    const down = await ask(() => new Response("", { status: 503 }));
    expect(down.status).toBeGreaterThanOrEqual(500);
    expect(down.outcome).toBe("provider_error");
  });
});

describe("POST /v1/lookups/fmcsa - auth (reuses the shared middleware)", () => {
  it("rejects a request with no Authorization header with 401", async () => {
    const { app } = appWithClient({ carrier: { status: 200, body: RAW_CARRIER } });

    const res = await app.request(FMCSA_PATH, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ usdot: "44110", mcNumber: null }),
    });

    expect(res.status).toBe(401);
  });
});

describe("POST /v1/lookups/fmcsa - input validation", () => {
  it("rejects a body with both usdot and mcNumber set", async () => {
    const { app } = appWithClient({});
    const res = await app.request(FMCSA_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ usdot: "44110", mcNumber: "1515" }),
    });
    expect(res.status).toBe(400);
    const body = (await res.json()) as { error: string };
    expect(body.error).toMatch(/exactly one/);
  });

  it("rejects a body with neither usdot nor mcNumber set", async () => {
    const { app } = appWithClient({});
    const res = await app.request(FMCSA_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ usdot: null, mcNumber: null }),
    });
    expect(res.status).toBe(400);
    const body = (await res.json()) as { error: string };
    expect(body.error).toMatch(/exactly one/);
  });

  it("rejects malformed JSON with 400", async () => {
    const { app } = appWithClient({});
    const res = await app.request(FMCSA_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: "{ not json",
    });
    expect(res.status).toBe(400);
  });

  it("rejects a usdot that fails the schema's digit pattern, with Ajv error details", async () => {
    const { app } = appWithClient({});
    const res = await app.request(FMCSA_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ usdot: "DOT-44110", mcNumber: null }),
    });
    expect(res.status).toBe(400);
    const body = (await res.json()) as { error: string; details: unknown[] };
    expect(body.error).toMatch(/validation/);
    expect(body.details.length).toBeGreaterThan(0);
  });

  it("rejects an unknown extra property", async () => {
    const { app } = appWithClient({});
    const res = await app.request(FMCSA_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ usdot: "44110", mcNumber: null, extra: "nope" }),
    });
    expect(res.status).toBe(400);
  });
});

describe("POST /v1/lookups/fmcsa - success", () => {
  it("returns 200 with the mapped VendorRegistration and logs success", async () => {
    const { app, entries } = appWithClient({
      carrier: { status: 200, body: RAW_CARRIER },
      authority: { status: 200, body: RAW_AUTHORITY },
      cargo: { status: 200, body: RAW_CARGO },
    });

    const res = await app.request(FMCSA_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ usdot: "44110", mcNumber: null }),
    });

    expect(res.status).toBe(200);
    const body = (await res.json()) as {
      source: string;
      usdot: string;
      legalName: string;
      authorities: unknown[];
      householdGoods: boolean | null;
    };
    expect(body.source).toBe("fmcsa_qcmobile");
    expect(body.usdot).toBe("44110");
    expect(body.legalName).toBe("GREYHOUND LINES INC");
    expect(body.householdGoods).toBe(true);
    expect(entries.at(-1)).toMatchObject({ outcome: "success", task: "fmcsa_lookup" });
  });
});

describe("POST /v1/lookups/fmcsa - not found", () => {
  it("returns 404 with a typed body and logs not_found", async () => {
    const { app, entries } = appWithClient({ carrier: { status: 404 } });

    const res = await app.request(FMCSA_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ usdot: "99999999", mcNumber: null }),
    });

    expect(res.status).toBe(404);
    expect(await res.json()).toEqual({ error: "carrier not found" });
    expect(entries.at(-1)).toMatchObject({ outcome: "not_found", task: "fmcsa_lookup" });
  });
});

describe("POST /v1/lookups/fmcsa - bad key", () => {
  it("returns 502 when FMCSA rejects the configured web key (401), and logs provider_error", async () => {
    const { app, entries } = appWithClient({ carrier: { status: 401 } });

    const res = await app.request(FMCSA_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ usdot: "44110", mcNumber: null }),
    });

    expect(res.status).toBe(502);
    expect(entries.at(-1)).toMatchObject({ outcome: "provider_error", task: "fmcsa_lookup" });
  });
});

describe("POST /v1/lookups/fmcsa - 5xx", () => {
  it("returns 503 when every attempt gets a 5xx, and logs provider_error", async () => {
    const { app, entries } = appWithClient({ carrier: { status: 500 } });

    const res = await app.request(FMCSA_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ usdot: "44110", mcNumber: null }),
    });

    expect(res.status).toBe(503);
    expect(entries.at(-1)).toMatchObject({ outcome: "provider_error", task: "fmcsa_lookup" });
  });
});

describe("POST /v1/lookups/fmcsa - timeout", () => {
  it("returns 503 when FMCSA never responds within the per-attempt timeout", async () => {
    const { app, entries } = appWithClient({ carrier: "hang" }, { requestTimeoutMs: 20 });

    const startedAt = Date.now();
    const res = await app.request(FMCSA_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ usdot: "44110", mcNumber: null }),
    });
    const elapsedMs = Date.now() - startedAt;

    expect(res.status).toBe(503);
    expect(elapsedMs).toBeLessThan(1_000);
    expect(entries.at(-1)).toMatchObject({ outcome: "provider_error", task: "fmcsa_lookup" });
  });
});

describe("POST /v1/lookups/fmcsa - unrecognized upstream shape is flagged in metadata, never the value (lead principle, fix round 1)", () => {
  it("logs fmcsaUnrecognizedShapeFields: ['authorityStatus'] when an authority status is unrecognized, and never the raw value", async () => {
    const secretUnrecognizedValue = "Z-not-a-real-fmcsa-status-route-test";
    const { app, entries } = appWithClient({
      carrier: { status: 200, body: RAW_CARRIER },
      authority: {
        status: 200,
        body: {
          commonAuthorityStatus: secretUnrecognizedValue,
          contractAuthorityStatus: "N",
          brokerAuthorityStatus: "N",
        },
      },
      cargo: { status: 200, body: RAW_CARGO },
    });

    const res = await app.request(FMCSA_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ usdot: "44110", mcNumber: null }),
    });

    expect(res.status).toBe(200);
    const body = (await res.json()) as { authorities: Array<{ kind: string; status: string }> };
    expect(body.authorities[0]).toEqual({ kind: "carrier_common", status: "unknown" });

    const successEntry = entries.at(-1);
    expect(successEntry).toMatchObject({
      outcome: "success",
      fmcsaUnrecognizedShapeFields: ["authorityStatus"],
    });
    expect(JSON.stringify(successEntry)).not.toContain(secretUnrecognizedValue);
  });

  it("omits fmcsaUnrecognizedShapeFields entirely on an ordinary successful lookup", async () => {
    const { app, entries } = appWithClient({
      carrier: { status: 200, body: RAW_CARRIER },
      authority: { status: 200, body: RAW_AUTHORITY },
      cargo: { status: 200, body: RAW_CARGO },
    });

    await app.request(FMCSA_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ usdot: "44110", mcNumber: null }),
    });

    expect(entries.at(-1)?.fmcsaUnrecognizedShapeFields).toBeUndefined();
  });
});

describe("POST /v1/lookups/fmcsa - the web key never reaches a log or the console", () => {
  it("across not-found, bad-key, 5xx and success responses", async () => {
    // A distinctive, low-entropy, readable phrase rather than a random-looking token - see
    // packages/fmcsa/test/client.test.ts's identical note (GitGuardian flagged the previous,
    // more credential-shaped version of this literal as a "Generic High Entropy Secret" even
    // though it's a hardcoded test marker with no relationship to any real credential).
    const secretMarker = "fmcsa-webkey-should-never-be-logged-or-thrown-route-test";
    const consoleSpies = [
      vi.spyOn(console, "log").mockImplementation(() => undefined),
      vi.spyOn(console, "warn").mockImplementation(() => undefined),
      vi.spyOn(console, "error").mockImplementation(() => undefined),
      vi.spyOn(console, "info").mockImplementation(() => undefined),
      vi.spyOn(console, "debug").mockImplementation(() => undefined),
    ];

    try {
      const scenarios: Array<Parameters<typeof fakeFmcsaFetch>[0]> = [
        { carrier: { status: 404 } },
        { carrier: { status: 401 } },
        { carrier: { status: 500 } },
        {
          carrier: { status: 200, body: RAW_CARRIER },
          authority: { status: 200, body: RAW_AUTHORITY },
          cargo: { status: 200, body: RAW_CARGO },
        },
      ];

      for (const buckets of scenarios) {
        const { app, entries } = appWithClient(buckets, { webKey: secretMarker });
        const res = await app.request(FMCSA_PATH, {
          method: "POST",
          headers: authHeaders(),
          body: JSON.stringify({ usdot: "44110", mcNumber: null }),
        });
        await res.text();
        for (const entry of entries) {
          expect(JSON.stringify(entry)).not.toContain(secretMarker);
        }
      }

      for (const spy of consoleSpies) {
        for (const call of spy.mock.calls) {
          expect(call.map(String).join(" ")).not.toContain(secretMarker);
        }
      }
    } finally {
      for (const spy of consoleSpies) spy.mockRestore();
    }
  });
});
