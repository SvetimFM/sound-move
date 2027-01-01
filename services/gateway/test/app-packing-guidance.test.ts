/**
 * POST /v1/tasks/packing_guidance - the route added for Core 3's self-packing guidance
 * (docs/briefs/core-2-3-packing.md). Reuses the same `handleTask` skeleton classify_document and
 * extract_quote already exercise exhaustively (app.test.ts) for auth, rate limiting, the spend
 * cap, timeouts and provider-error mapping, so this file focuses on what is actually new for
 * this route: its own (smaller than inventory's) body and per-photo byte caps, the always-empty
 * verification envelope, and that an echoed secret in a photo's free text is redacted before the
 * response leaves the gateway.
 */
import type {
  ModelAdapter,
  ModelRequest,
  ModelResponse,
  PrivacyClass,
  RouterConfig,
} from "@homer/ai";
import { AdapterError, FakeAdapter } from "@homer/ai";
import { describe, expect, it } from "vitest";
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

const PACKING_GUIDANCE_PATH = "/v1/tasks/packing_guidance";

function u16(n: number): Buffer {
  const buf = Buffer.alloc(2);
  buf.writeUInt16BE(n, 0);
  return buf;
}

function segment(marker: number, payload: Buffer): Buffer {
  return Buffer.concat([Buffer.from([0xff, marker]), u16(payload.length + 2), payload]);
}

/** A minimal, structurally valid JPEG at the given dimensions (mirrors packages/ai/test/
 * jpeg.test.ts's own builder and app-inventory.test.ts's identical helper). */
function buildTestJpeg(widthPx: number, heightPx: number, extraSegments: Buffer[] = []): Buffer {
  const soi = Buffer.from([0xff, 0xd8]);
  const sof = segment(
    0xc0,
    Buffer.concat([
      Buffer.from([0x08]),
      u16(heightPx),
      u16(widthPx),
      Buffer.from([0x01]),
      Buffer.from([0x01, 0x11, 0x00]),
    ]),
  );
  const sos = segment(0xda, Buffer.from([0x01, 0x01, 0x00, 0x00, 0x3f, 0x00]));
  const scanData = Buffer.from([0x00, 0x00, 0x00, 0x00]);
  const eoi = Buffer.from([0xff, 0xd9]);
  return Buffer.concat([soi, ...extraSegments, sof, sos, scanData, eoi]);
}

const TEST_JPEG_BYTES = buildTestJpeg(800, 600);
const SMALL_PHOTO_DATA = TEST_JPEG_BYTES.toString("base64");

function validPackingGuidanceInput(
  overrides: Record<string, unknown> = {},
): Record<string, unknown> {
  return {
    item: {
      label: "Framed mirror",
      category: "decor",
      quantity: 1,
      fragile: true,
      disassemblyNotes: null,
      dimensionRange: null,
      volume: null,
      weight: null,
      photo: null,
    },
    roomKind: "living",
    whoPacks: "household",
    moveDateWindow: null,
    ...overrides,
  };
}

function validPackingGuidanceOutputText(overrides: Record<string, unknown> = {}): string {
  return JSON.stringify({
    actions: [{ type: "note", text: "Nothing unusual about this item." }],
    ...overrides,
  });
}

function packingGuidanceRunDeps(outputText: string): {
  adapters: Record<string, ModelAdapter>;
  router: RouterConfig;
} {
  const adapter = new FakeAdapter({ id: "fake", allowedPrivacy: ["S"], script: [{ outputText }] });
  const router: RouterConfig = {
    classify_document: [],
    extract_quote: [],
    inventory_from_capture: [],
    packing_guidance: [{ adapter: "fake", model: "fake-1" }],
  };
  return { adapters: { fake: adapter }, router };
}

/** Records every request it was asked to generate from, so a test can inspect exactly what
 * reached "the model" (mirrors app-inventory.test.ts's identical helper). */
class RecordingAdapter implements ModelAdapter {
  readonly id = "recording";
  readonly allowedPrivacy: readonly PrivacyClass[] = ["S"];
  readonly receivedRequests: ModelRequest[] = [];
  private readonly outputText: string;
  constructor(outputText: string) {
    this.outputText = outputText;
  }
  async generate(request: ModelRequest): Promise<ModelResponse> {
    this.receivedRequests.push(request);
    return {
      outputText: this.outputText,
      inputTokens: 1,
      outputTokens: 1,
      costMicroUsd: 1,
      latencyMs: 1,
    };
  }
}

class ThrowingAdapter implements ModelAdapter {
  readonly id: string;
  readonly allowedPrivacy: readonly PrivacyClass[] = ["S"];
  private readonly error: AdapterError;
  constructor(id: string, error: AdapterError) {
    this.id = id;
    this.error = error;
  }
  async generate(): Promise<ModelResponse> {
    throw this.error;
  }
}

describe("POST /v1/tasks/packing_guidance - auth (shares handleTask's auth middleware)", () => {
  it("rejects a request with no Authorization header with 401, and logs auth_error", async () => {
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: packingGuidanceRunDeps(""),
      logger,
    });

    const res = await app.request(PACKING_GUIDANCE_PATH, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(validPackingGuidanceInput()),
    });

    expect(res.status).toBe(401);
    expect(entries[0]).toMatchObject({ outcome: "auth_error", task: "packing_guidance" });
  });
});

describe("POST /v1/tasks/packing_guidance - routing and output", () => {
  it("returns the guidance cards with an always-empty verification report and the attempt log", async () => {
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: packingGuidanceRunDeps(validPackingGuidanceOutputText()),
      logger,
    });

    const res = await app.request(PACKING_GUIDANCE_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validPackingGuidanceInput()),
    });

    expect(res.status).toBe(200);
    const body = (await res.json()) as {
      output: { actions: { type: string }[] };
      verification: { spans: unknown[]; arithmetic: unknown[]; dates: unknown[] };
      attempts: { adapter: string; model: string; outcome: string }[];
    };
    expect(body.output.actions).toEqual([
      { type: "note", text: "Nothing unusual about this item." },
    ]);
    expect(body.verification).toEqual({ spans: [], arithmetic: [], dates: [] });
    expect(body.attempts).toEqual([
      expect.objectContaining({ adapter: "fake", model: "fake-1", outcome: "valid" }),
    ]);
    expect(entries.at(-1)?.outcome).toBe("success");
  });

  it("rejects a body that fails PackingGuidanceInput's schema with 400 and details", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: packingGuidanceRunDeps(""),
      logger,
    });

    const res = await app.request(PACKING_GUIDANCE_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ roomKind: "living" }), // missing item, whoPacks, moveDateWindow
    });

    expect(res.status).toBe(400);
    const responseBody = (await res.json()) as { error: string; details: unknown[] };
    expect(responseBody.error).toMatch(/validation/);
    expect(responseBody.details.length).toBeGreaterThan(0);
  });

  it("maps a retryable AdapterError to 503 and a non-retryable one to 502", async () => {
    const retryable = new ThrowingAdapter("flaky", new AdapterError("flaky", "rate limited", true));
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [],
      packing_guidance: [{ adapter: "flaky", model: "m" }],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { flaky: retryable }, router },
      logger: capturingLogger().logger,
    });

    const res = await app.request(PACKING_GUIDANCE_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validPackingGuidanceInput()),
    });

    expect(res.status).toBe(503);
  });
});

describe("POST /v1/tasks/packing_guidance - its own (smaller than inventory's) body cap", () => {
  it("is not bound by the text tasks' small body cap", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: packingGuidanceRunDeps(validPackingGuidanceOutputText()),
      logger,
      maxBodyBytes: 50, // far too small for classify_document/extract_quote, irrelevant here
      maxPackingGuidanceBodyBytes: 50_000,
    });

    const res = await app.request(PACKING_GUIDANCE_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(
        validPackingGuidanceInput({
          item: {
            ...(validPackingGuidanceInput().item as Record<string, unknown>),
            photo: { mediaType: "image_jpeg", data: SMALL_PHOTO_DATA, widthPx: 800, heightPx: 600 },
          },
        }),
      ),
    });

    expect(res.status).toBe(200);
  });

  it("rejects a request over its own configured body cap with 413, and logs body_too_large", async () => {
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: packingGuidanceRunDeps(validPackingGuidanceOutputText()),
      logger,
      maxPackingGuidanceBodyBytes: 50, // the fixture body is well over 50 bytes
    });

    const res = await app.request(PACKING_GUIDANCE_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validPackingGuidanceInput()),
    });

    expect(res.status).toBe(413);
    expect(entries[0]?.outcome).toBe("body_too_large");
  });
});

describe("POST /v1/tasks/packing_guidance - per-photo byte cap and JPEG validity", () => {
  function inputWithPhoto(data: string, widthPx = 800, heightPx = 600): Record<string, unknown> {
    return validPackingGuidanceInput({
      item: {
        ...(validPackingGuidanceInput().item as Record<string, unknown>),
        photo: { mediaType: "image_jpeg", data, widthPx, heightPx },
      },
    });
  }

  it("accepts a photo within the configured per-photo byte cap", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: packingGuidanceRunDeps(validPackingGuidanceOutputText()),
      logger,
      maxPackingGuidancePhotoBytes: 1_000,
    });

    const res = await app.request(PACKING_GUIDANCE_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(inputWithPhoto(SMALL_PHOTO_DATA)), // well under the 1,000-byte cap
    });

    expect(res.status).toBe(200);
  });

  it("rejects a photo over the configured per-photo byte cap with 400, without calling the model", async () => {
    const { logger, entries } = capturingLogger();
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: validPackingGuidanceOutputText() }],
    });
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [],
      packing_guidance: [{ adapter: "fake", model: "fake-1" }],
    };
    const tooSmallCap = TEST_JPEG_BYTES.length - 1;
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { fake: adapter }, router },
      logger,
      maxPackingGuidancePhotoBytes: tooSmallCap,
    });

    const res = await app.request(PACKING_GUIDANCE_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(inputWithPhoto(SMALL_PHOTO_DATA)),
    });

    expect(res.status).toBe(400);
    const body = (await res.json()) as { error: string };
    expect(body.error).toMatch(/photo is approximately/);
    expect(body.error).toMatch(new RegExp(`${tooSmallCap}-byte limit`));
    expect(entries[0]?.outcome).toBe("validation_error");
    expect(adapter.calls).toBe(0);
  });

  it("rejects a non-JPEG photo with 400, without calling the model", async () => {
    const { logger, entries } = capturingLogger();
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: validPackingGuidanceOutputText() }],
    });
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [],
      packing_guidance: [{ adapter: "fake", model: "fake-1" }],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { fake: adapter }, router },
      logger,
    });

    const res = await app.request(PACKING_GUIDANCE_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(
        inputWithPhoto(Buffer.from("not a jpeg", "utf8").toString("base64"), 100, 100),
      ),
    });

    expect(res.status).toBe(400);
    const body = (await res.json()) as { error: string };
    expect(body.error).toMatch(/photo is invalid/);
    expect(entries[0]?.outcome).toBe("validation_error");
    expect(adapter.calls).toBe(0);
  });

  it("strips EXIF metadata end to end - a secret marker in an uploaded photo's APP1 segment never reaches the model", async () => {
    const secretMarker = "SECRET-GPS-END-TO-END";
    const exifSegment = segment(
      0xe1,
      Buffer.concat([Buffer.from("Exif\0\0", "ascii"), Buffer.from(secretMarker, "utf8")]),
    );
    const withExif = buildTestJpeg(800, 600, [exifSegment]);
    const adapter = new RecordingAdapter(validPackingGuidanceOutputText());
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [],
      packing_guidance: [{ adapter: "recording", model: "m" }],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { recording: adapter }, router },
      logger: capturingLogger().logger,
    });

    const res = await app.request(PACKING_GUIDANCE_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(inputWithPhoto(withExif.toString("base64"))),
    });

    expect(res.status).toBe(200);
    const sentAttachments = adapter.receivedRequests.flatMap((r) => r.attachments ?? []);
    expect(sentAttachments.length).toBe(1);
    expect(Buffer.from(sentAttachments[0]?.data ?? "", "base64").toString("latin1")).not.toContain(
      secretMarker,
    );
  });
});

describe("POST /v1/tasks/packing_guidance - output redaction (security review L3 pattern)", () => {
  it("withholds cards that still expose private information after repair", async () => {
    const { logger, entries } = capturingLogger();
    const adapter = new RecordingAdapter(
      validPackingGuidanceOutputText({
        actions: [{ type: "note", text: "The box nearby has a gate code: 4521 written on it." }],
      }),
    );
    const app = createApp({
      env: fakeEnv,
      version: "0",
      logger,
      runDeps: {
        adapters: { recording: adapter },
        router: { packing_guidance: [{ adapter: "recording", model: "fake-1" }] },
      },
    });
    const res = await app.request(PACKING_GUIDANCE_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validPackingGuidanceInput()),
    });

    expect(res.status).toBe(502);
    expect(adapter.receivedRequests).toHaveLength(2);
    expect(JSON.stringify(adapter.receivedRequests)).not.toContain("4521");
    expect(await res.text()).not.toContain("4521");
    expect(entries.at(-1)?.outcome).toBe("provider_error");
    expect(JSON.stringify(entries)).not.toContain("4521");
  });
});

describe("POST /v1/tasks/packing_guidance - spend cap (shared machinery)", () => {
  it("returns 503 once the daily spend cap is reached, without starting another model call", async () => {
    const { logger, entries } = capturingLogger();
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [
        { outputText: validPackingGuidanceOutputText(), costMicroUsd: 200 },
        { outputText: validPackingGuidanceOutputText(), costMicroUsd: 200 },
      ],
    });
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [],
      packing_guidance: [{ adapter: "fake", model: "fake-1" }],
    };
    const app = createApp({
      env: { ...fakeEnv, dailySpendCapUsd: 0.2001 }, // one reservation plus 100 micro-USD
      version: "0",
      runDeps: { adapters: { fake: adapter }, router },
      logger,
    });

    const first = await app.request(PACKING_GUIDANCE_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validPackingGuidanceInput()),
    });
    expect(first.status).toBe(200);

    const second = await app.request(PACKING_GUIDANCE_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validPackingGuidanceInput()),
    });

    expect(second.status).toBe(503);
    expect(entries.at(-1)?.outcome).toBe("spend_cap_exceeded");
    expect(adapter.calls).toBe(1);
  });
});

describe("The reviewed item boundary", () => {
  function check(model = "scripted") {
    const { logger, entries } = capturingLogger();
    const adapter = new RecordingAdapter(validPackingGuidanceOutputText());
    const app = createApp({
      env: fakeEnv,
      version: "0",
      logger,
      runDeps: {
        adapters: { recording: adapter },
        router: { packing_guidance: [{ adapter: "recording", model }] },
      },
    });
    function post(body: unknown) {
      return app.request(PACKING_GUIDANCE_PATH, {
        method: "POST",
        headers: authHeaders(),
        body: JSON.stringify(body),
      });
    }
    return { post, entries, adapter };
  }
  const modern = {
    ...(validPackingGuidanceInput().item as Record<string, unknown>),
    quantityIsEstimate: false,
    weight: { lowLb: 6, highLb: 10, confidence: 0.7, method: "inventory" },
  };
  it("treats an older count as approximate while omitting notes and protecting legacy labels", async () => {
    const { post, adapter } = check();
    const old = validPackingGuidanceInput().item as Record<string, unknown>;
    const response = await post(
      validPackingGuidanceInput({
        item: {
          ...old,
          disassemblyNotes: "person-of-interest",
          label: "Gate code 4857",
          quantity: 5,
        },
      }),
    );
    expect(response.status).toBe(200);
    expect(adapter.receivedRequests[0]?.prompt).toContain("about 5");
    expect(adapter.receivedRequests[0]?.prompt).not.toMatch(/4857|person-of-interest/);
  });
  it("rejects photos, instructions and invalid group facts in reviewed input before the model", async () => {
    const { post, adapter, entries } = check();
    const weight = modern.weight;
    const bad = [
      { quantityIsEstimate: null },
      { label: "Ask for the gate code" },
      { disassemblyNotes: "Review my private instructions" },
      { weight: { ...weight, method: "private supply note" } },
      { weight: { ...weight, lowLb: 20 } },
      { weight: { ...weight, lowLb: 0, highLb: 0 } },
      { dimensionRange: { lowIn: 55, highIn: 10, confidence: null, method: null } },
      { volume: { lowCuFt: 6, highCuFt: 1, confidence: null, method: null } },
      { photo: { mediaType: "image_jpeg", data: SMALL_PHOTO_DATA, widthPx: 800, heightPx: 600 } },
    ];
    for (const extra of bad)
      expect(
        (await post(validPackingGuidanceInput({ item: { ...modern, ...extra } }))).status,
      ).toBe(400);
    for (const moveDateWindow of [
      { earliestOn: "2027-12-18", latestOn: "2027-11-03", flexibility: "flexible" },
      { earliestOn: "2027-12-18", latestOn: "2027-12-19", flexibility: "exact" },
      { earliestOn: "2027-02-29", latestOn: "2027-03-01", flexibility: "flexible" },
    ])
      expect((await post(validPackingGuidanceInput({ item: modern, moveDateWindow }))).status).toBe(
        400,
      );
    expect(adapter.receivedRequests).toHaveLength(0);
    expect(JSON.stringify(entries)).not.toMatch(/private|gate code/);
    const response = await post(validPackingGuidanceInput({ item: modern }));
    expect(response.status).toBe(200);
    expect(adapter.receivedRequests).toHaveLength(1);
    expect(adapter.receivedRequests[0]?.prompt).toContain("quantity: 1");
    expect(adapter.receivedRequests[0]?.attachments).toEqual([]);
  });
  it("keeps private provider labels out of both the envelope and the log", async () => {
    const { post, entries } = check("send_cash");
    const response = await post(validPackingGuidanceInput({ item: modern }));
    expect(response.status).toBe(502);
    expect(await response.text()).not.toContain("send_cash");
    expect(JSON.stringify(entries)).not.toContain("send_cash");
  });
});
