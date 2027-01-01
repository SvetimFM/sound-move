/**
 * POST /v1/tasks/inventory_from_capture - the route added for inventory_from_capture
 * (docs/briefs/phase-1c-inventory-task.md). Reuses the same `handleTask` skeleton
 * classify_document and extract_quote already exercise exhaustively (app.test.ts) for auth,
 * rate limiting, the spend cap, timeouts and provider-error mapping, so this file focuses on
 * what is actually new for this route: its own (larger) body cap, its own per-image byte cap,
 * the InventoryVerificationReport envelope shape, and the no-image-bytes-in-logs rule.
 */

import { once } from "node:events";
import http from "node:http";
import net from "node:net";
import type {
  ModelAdapter,
  ModelRequest,
  ModelResponse,
  PrivacyClass,
  RouterConfig,
  RunDeps,
} from "@homer/ai";
import { AdapterError, FakeAdapter } from "@homer/ai";
import { serve } from "@hono/node-server";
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

const INVENTORY_PATH = "/v1/tasks/inventory_from_capture";

function u16(n: number): Buffer {
  const buf = Buffer.alloc(2);
  buf.writeUInt16BE(n, 0);
  return buf;
}

function segment(marker: number, payload: Buffer): Buffer {
  return Buffer.concat([Buffer.from([0xff, marker]), u16(payload.length + 2), payload]);
}

/** A minimal, structurally valid JPEG at the given dimensions (mirrors packages/ai/test/
 * jpeg.test.ts's own builder) - security review M1/L1 means a real JPEG matching its declared
 * widthPx/heightPx is now required for *any* request this route is meant to actually admit. */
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
const SMALL_IMAGE_DATA = TEST_JPEG_BYTES.toString("base64");

function validInventoryInput(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    roomKind: "living",
    images: [
      { index: 0, mediaType: "image_jpeg", data: SMALL_IMAGE_DATA, widthPx: 800, heightPx: 600 },
    ],
    roomPlanSummary: null,
    ...overrides,
  };
}

function validInventoryOutputText(overrides: Record<string, unknown> = {}): string {
  return JSON.stringify({
    items: [
      {
        label: "Blue sofa",
        category: "furniture",
        quantity: 1,
        quantityIsEstimate: false,
        volume: { lowCuFt: 30, highCuFt: 45, confidence: 0.6, method: "category_prior" },
        weight: { lowLb: 100, highLb: 180, confidence: 0.6, method: "category_prior" },
        dimensionRange: null,
        seenInImageIndex: 0,
        boundingBox: null,
        fragile: false,
        disassemblyNotes: null,
        confidence: 0.8,
      },
    ],
    roomNotes: null,
    ...overrides,
  });
}

function inventoryRunDeps(outputText: string): RunDeps {
  const adapter = new FakeAdapter({ id: "fake", allowedPrivacy: ["S"], script: [{ outputText }] });
  const router: RouterConfig = {
    classify_document: [],
    extract_quote: [],
    inventory_from_capture: [{ adapter: "fake", model: "fake-1" }],
  };
  return { adapters: { fake: adapter }, router };
}

/** Records every request it was asked to generate from, so a test can inspect exactly what
 * attachments reached "the model" (FakeAdapter itself ignores the request entirely). */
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

/** Resolves after `delayMs` unless aborted first (mirrors app.test.ts's SlowAdapter) - proves a
 * timeout actually cancels the in-flight call rather than merely racing an uncancelled timer. */
class SlowAdapter implements ModelAdapter {
  readonly id = "slow";
  readonly allowedPrivacy: readonly PrivacyClass[] = ["S"];
  private readonly delayMs: number;
  private readonly outputText: string;
  constructor(delayMs: number, outputText: string) {
    this.delayMs = delayMs;
    this.outputText = outputText;
  }
  async generate(request: { signal?: AbortSignal }): Promise<ModelResponse> {
    return new Promise((resolve, reject) => {
      const timer = setTimeout(
        () =>
          resolve({
            outputText: this.outputText,
            inputTokens: 1,
            outputTokens: 1,
            costMicroUsd: 1,
            latencyMs: this.delayMs,
          }),
        this.delayMs,
      );
      request.signal?.addEventListener("abort", () => {
        clearTimeout(timer);
        reject(new Error("the provider call was aborted"));
      });
    });
  }
}

describe("POST /v1/tasks/inventory_from_capture - auth (shares handleTask's auth middleware)", () => {
  it("rejects a request with no Authorization header with 401, and logs auth_error", async () => {
    const { logger, entries } = capturingLogger();
    const app = createApp({ env: fakeEnv, version: "0", runDeps: inventoryRunDeps(""), logger });

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(validInventoryInput()),
    });

    expect(res.status).toBe(401);
    expect(entries[0]).toMatchObject({ outcome: "auth_error", task: "inventory_from_capture" });
  });
});

describe("POST /v1/tasks/inventory_from_capture - routing and output", () => {
  it("returns the candidate items with an InventoryVerificationReport and the attempt log", async () => {
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: inventoryRunDeps(validInventoryOutputText()),
      logger,
    });

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput()),
    });

    expect(res.status).toBe(200);
    const body = (await res.json()) as {
      output: { items: unknown[]; roomNotes: null };
      verification: {
        structuralChecks: unknown[];
        plausibilityChecks: unknown[];
        duplicateFlags: unknown[];
      };
      attempts: { adapter: string; model: string; outcome: string }[];
    };
    expect(body.output.items).toHaveLength(1);
    expect(body.verification.structuralChecks.length).toBeGreaterThan(0);
    expect(body.verification.plausibilityChecks).toHaveLength(1);
    expect(body.verification.duplicateFlags).toEqual([]);
    expect(body.attempts).toEqual([
      expect.objectContaining({ adapter: "fake", model: "fake-1", outcome: "valid" }),
    ]);
    expect(entries.at(-1)?.outcome).toBe("success");
  });

  it("rejects a body that fails InventoryFromCaptureInput's schema with 400 and details", async () => {
    const { logger } = capturingLogger();
    const app = createApp({ env: fakeEnv, version: "0", runDeps: inventoryRunDeps(""), logger });

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ roomKind: "living" }), // missing images and roomPlanSummary
    });

    expect(res.status).toBe(400);
    const responseBody = (await res.json()) as { error: string; details: unknown[] };
    expect(responseBody.error).toMatch(/validation/);
    expect(responseBody.details.length).toBeGreaterThan(0);
  });
});

describe("POST /v1/tasks/inventory_from_capture - its own (larger) body cap", () => {
  it("is not bound by the text tasks' small body cap", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: inventoryRunDeps(validInventoryOutputText()),
      logger,
      maxBodyBytes: 50, // far too small for classify_document/extract_quote, irrelevant here
      maxInventoryBodyBytes: 50_000,
    });

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput()),
    });

    expect(res.status).toBe(200);
  });

  it("rejects a request over its own configured body cap with 413, and logs body_too_large", async () => {
    const { logger, entries } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: inventoryRunDeps(validInventoryOutputText()),
      logger,
      maxInventoryBodyBytes: 50, // the fixture body is well over 50 bytes
    });

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput()),
    });

    expect(res.status).toBe(413);
    expect(entries[0]?.outcome).toBe("body_too_large");
  });
});

describe("POST /v1/tasks/inventory_from_capture - per-image byte cap", () => {
  it("accepts an image within the configured per-image byte cap", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: inventoryRunDeps(validInventoryOutputText()),
      logger,
      maxInventoryImageBytes: 1_000,
    });

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput()), // well under the 1,000-byte cap
    });

    expect(res.status).toBe(200);
  });

  it("rejects an image over the configured per-image byte cap with 400, naming the image index", async () => {
    const { logger, entries } = capturingLogger();
    const tooSmallCap = TEST_JPEG_BYTES.length - 1; // one byte under the fixture image's real size
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: inventoryRunDeps(validInventoryOutputText()),
      logger,
      maxInventoryImageBytes: tooSmallCap,
    });

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput()),
    });

    expect(res.status).toBe(400);
    const body = (await res.json()) as { error: string };
    expect(body.error).toMatch(/image 0/);
    expect(body.error).toMatch(new RegExp(`${tooSmallCap}-byte per-image limit`));
    expect(entries[0]?.outcome).toBe("validation_error");
  });

  it("never reaches the model when an image is over the per-image cap", async () => {
    const { logger } = capturingLogger();
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: validInventoryOutputText() }],
    });
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [{ adapter: "fake", model: "fake-1" }],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { fake: adapter }, router },
      logger,
      maxInventoryImageBytes: TEST_JPEG_BYTES.length - 1,
    });

    await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput()),
    });

    expect(adapter.calls).toBe(0);
  });
});

describe("POST /v1/tasks/inventory_from_capture - valid-JPEG and real-dimension checks (security review M1/L1)", () => {
  it("rejects a non-JPEG image with 400, without starting a model call", async () => {
    const { logger, entries } = capturingLogger();
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: validInventoryOutputText() }],
    });
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [{ adapter: "fake", model: "fake-1" }],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { fake: adapter }, router },
      logger,
    });

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(
        validInventoryInput({
          images: [
            {
              index: 0,
              mediaType: "image_jpeg",
              data: Buffer.from("not a jpeg at all", "utf8").toString("base64"),
              widthPx: 100,
              heightPx: 100,
            },
          ],
        }),
      ),
    });

    expect(res.status).toBe(400);
    const body = (await res.json()) as { error: string };
    expect(body.error).toMatch(/image 0/);
    expect(body.error).toMatch(/not a JPEG/);
    expect(entries[0]?.outcome).toBe("validation_error");
    expect(adapter.calls).toBe(0);
  });

  it("rejects an image whose declared widthPx/heightPx don't match its real dimensions", async () => {
    const { logger } = capturingLogger();
    const app = createApp({ env: fakeEnv, version: "0", runDeps: inventoryRunDeps(""), logger });

    const mismatched = buildTestJpeg(800, 600);
    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(
        validInventoryInput({
          images: [
            {
              index: 0,
              mediaType: "image_jpeg",
              data: mismatched.toString("base64"),
              widthPx: 640, // does not match the real 800x600 encoded above
              heightPx: 480,
            },
          ],
        }),
      ),
    });

    expect(res.status).toBe(400);
    const body = (await res.json()) as { error: string };
    expect(body.error).toMatch(/do not match/);
  });

  it("strips EXIF metadata end to end - a secret marker in an uploaded image's APP1 segment never reaches the model", async () => {
    const secretMarker = "SECRET-GPS-END-TO-END";
    const exifSegment = segment(
      0xe1,
      Buffer.concat([Buffer.from("Exif\0\0", "ascii"), Buffer.from(secretMarker, "utf8")]),
    );
    const withExif = buildTestJpeg(800, 600, [exifSegment]);
    const adapter = new RecordingAdapter(validInventoryOutputText());
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [{ adapter: "recording", model: "m" }],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { recording: adapter }, router },
      logger: capturingLogger().logger,
    });

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(
        validInventoryInput({
          images: [
            {
              index: 0,
              mediaType: "image_jpeg",
              data: withExif.toString("base64"),
              widthPx: 800,
              heightPx: 600,
            },
          ],
        }),
      ),
    });

    expect(res.status).toBe(200);
    const sentAttachments = adapter.receivedRequests.flatMap((r) => r.attachments ?? []);
    expect(sentAttachments.length).toBeGreaterThan(0);
    for (const attachment of sentAttachments) {
      expect(Buffer.from(attachment.data, "base64").toString("latin1")).not.toContain(secretMarker);
    }
  });
});

describe("POST /v1/tasks/inventory_from_capture - spend cap and timeouts (shared machinery)", () => {
  it("returns 503 once the daily spend cap is reached, without starting another model call", async () => {
    const { logger, entries } = capturingLogger();
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [
        { outputText: validInventoryOutputText(), costMicroUsd: 200 },
        { outputText: validInventoryOutputText(), costMicroUsd: 200 },
      ],
    });
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [{ adapter: "fake", model: "fake-1" }],
    };
    const app = createApp({
      env: { ...fakeEnv, dailySpendCapUsd: 2.0001 }, // one reservation plus 100 micro-USD
      version: "0",
      runDeps: { adapters: { fake: adapter }, router },
      logger,
    });

    const first = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput()),
    });
    expect(first.status).toBe(200);

    const second = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput()),
    });

    expect(second.status).toBe(503);
    expect(entries.at(-1)?.outcome).toBe("spend_cap_exceeded");
    expect(adapter.calls).toBe(1);
  });

  it("maps a retryable AdapterError to 503 and a non-retryable one to 502", async () => {
    const retryable = new ThrowingAdapter("flaky", new AdapterError("flaky", "rate limited", true));
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [{ adapter: "flaky", model: "m" }],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { flaky: retryable }, router },
      logger: capturingLogger().logger,
    });

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput()),
    });

    expect(res.status).toBe(503);
  });

  it("actually cancels the in-flight provider call once inventory_from_capture's time budget expires, returning 504", async () => {
    process.env.TASK_BUDGET_MS_INVENTORY_FROM_CAPTURE = "15";
    try {
      const { logger, entries } = capturingLogger();
      const slow = new SlowAdapter(2_000, validInventoryOutputText());
      const router: RouterConfig = {
        classify_document: [],
        extract_quote: [],
        inventory_from_capture: [{ adapter: "slow", model: "slow-1" }],
      };
      const app = createApp({
        env: fakeEnv,
        version: "0",
        runDeps: { adapters: { slow }, router },
        logger,
      });

      const startedAt = Date.now();
      const res = await app.request(INVENTORY_PATH, {
        method: "POST",
        headers: authHeaders(),
        body: JSON.stringify(validInventoryInput()),
      });
      const elapsedMs = Date.now() - startedAt;

      expect(res.status).toBe(504);
      expect(elapsedMs).toBeLessThan(1_000);
      expect(entries.at(-1)?.outcome).toBe("timeout");
    } finally {
      delete process.env.TASK_BUDGET_MS_INVENTORY_FROM_CAPTURE;
    }
  });
});

describe("the logging rule: no image bytes ever reach the logger or the console", () => {
  it("never logs an image's base64 data, on success, on a validation error, or on a provider failure", async () => {
    // Embedded in a genuinely valid JPEG's APP1 segment (security review M1/L1 now requires a
    // real, dimension-matching JPEG to reach past validation at all) so the "success" sub-case
    // below actually exercises the success path, not just another validation rejection.
    const secretMarkerPlaintext = "ZZZ-SECRET-IMAGE-BYTES-7f3a9c";
    const exifSegmentWithSecret = segment(
      0xe1,
      Buffer.concat([Buffer.from("Exif\0\0", "ascii"), Buffer.from(secretMarkerPlaintext, "utf8")]),
    );
    const jpegWithSecret = buildTestJpeg(10, 10, [exifSegmentWithSecret]);
    const secretMarkerBase64 = jpegWithSecret.toString("base64");
    const inputWithSecret = validInventoryInput({
      images: [
        { index: 0, mediaType: "image_jpeg", data: secretMarkerBase64, widthPx: 10, heightPx: 10 },
      ],
    });

    const consoleSpies = [
      vi.spyOn(console, "log").mockImplementation(() => undefined),
      vi.spyOn(console, "warn").mockImplementation(() => undefined),
      vi.spyOn(console, "error").mockImplementation(() => undefined),
      vi.spyOn(console, "info").mockImplementation(() => undefined),
      vi.spyOn(console, "debug").mockImplementation(() => undefined),
    ];

    try {
      // Success path.
      const success = capturingLogger();
      const successApp = createApp({
        env: fakeEnv,
        version: "0",
        runDeps: inventoryRunDeps(validInventoryOutputText()),
        logger: success.logger,
      });
      await successApp.request(INVENTORY_PATH, {
        method: "POST",
        headers: authHeaders(),
        body: JSON.stringify(inputWithSecret),
      });

      // Validation-error path (the per-image byte cap rejection carries the image's *index* in
      // its message, never its bytes - still worth proving directly).
      const validationFailure = capturingLogger();
      const validationApp = createApp({
        env: fakeEnv,
        version: "0",
        runDeps: inventoryRunDeps(""),
        logger: validationFailure.logger,
        maxInventoryImageBytes: 1, // forces the per-image cap rejection
      });
      await validationApp.request(INVENTORY_PATH, {
        method: "POST",
        headers: authHeaders(),
        body: JSON.stringify(inputWithSecret),
      });

      // Provider-failure path.
      const providerFailure = capturingLogger();
      const bad = new FakeAdapter({
        id: "bad",
        allowedPrivacy: ["S"],
        script: [{ outputText: "nope" }, { outputText: "still nope" }],
      });
      const providerFailureApp = createApp({
        env: fakeEnv,
        version: "0",
        runDeps: {
          adapters: { bad },
          router: {
            classify_document: [],
            extract_quote: [],
            inventory_from_capture: [{ adapter: "bad", model: "m" }],
          },
        },
        logger: providerFailure.logger,
      });
      await providerFailureApp.request(INVENTORY_PATH, {
        method: "POST",
        headers: authHeaders(),
        body: JSON.stringify(inputWithSecret),
      });

      for (const entries of [success.entries, validationFailure.entries, providerFailure.entries]) {
        expect(entries.length).toBeGreaterThan(0);
        for (const entry of entries) {
          const serialized = JSON.stringify(entry);
          expect(serialized).not.toContain(secretMarkerPlaintext);
          expect(serialized).not.toContain(secretMarkerBase64);
        }
      }

      for (const spy of consoleSpies) {
        for (const call of spy.mock.calls) {
          const rendered = call.map(String).join(" ");
          expect(rendered).not.toContain(secretMarkerPlaintext);
          expect(rendered).not.toContain(secretMarkerBase64);
        }
      }
    } finally {
      for (const spy of consoleSpies) spy.mockRestore();
    }
  });
});

describe("POST /v1/tasks/inventory_from_capture - oversized JSON body (security review M2)", () => {
  it("rejects a body with too many nested structures with 400, without ever calling JSON.parse's result through the model", async () => {
    const { logger, entries } = capturingLogger();
    const adapter = new FakeAdapter({ id: "fake", allowedPrivacy: ["S"], script: [] });
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [{ adapter: "fake", model: "fake-1" }],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { fake: adapter }, router },
      logger,
      // Comfortably under the 12 MB body cap, but with far more than 4,000 "{"/"[" characters -
      // a flat array of 5,000 empty objects, well formed JSON that JSON.parse would otherwise
      // have to walk in full.
      maxInventoryBodyBytes: 1024 * 1024,
    });

    const pathologicalBody = `[${"{},".repeat(200_000)}{}]`; // ~600 KB, ~200,001 "{"/"[" tokens
    const startedAt = Date.now();
    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: pathologicalBody,
    });
    const elapsedMs = Date.now() - startedAt;

    expect(res.status).toBe(400);
    const body = (await res.json()) as { error: string };
    expect(body.error).toMatch(/too many nested structures/);
    expect(entries[0]?.outcome).toBe("validation_error");
    expect(adapter.calls).toBe(0);
    // Rejected by the cheap pre-count, not by actually parsing and schema-validating the body.
    expect(elapsedMs).toBeLessThan(500);
  });

  it("still accepts an ordinary request with well under the structural-token limit", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: inventoryRunDeps(validInventoryOutputText()),
      logger,
    });

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput()),
    });

    expect(res.status).toBe(200);
  });
});

describe("POST /v1/tasks/inventory_from_capture - per-instance in-flight cap (security review M2)", () => {
  it("returns 503 for a 4th concurrent request once 3 are already in flight, then admits more once they finish", async () => {
    const { logger, entries } = capturingLogger();
    const deferred: { resolve: (response: ModelResponse) => void }[] = [];
    class DeferredAdapter implements ModelAdapter {
      readonly id = "deferred";
      readonly allowedPrivacy: readonly PrivacyClass[] = ["S"];
      calls = 0;
      generate(): Promise<ModelResponse> {
        this.calls += 1;
        return new Promise((resolve) => {
          deferred.push({ resolve });
        });
      }
    }
    const adapter = new DeferredAdapter();
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [{ adapter: "deferred", model: "m" }],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { deferred: adapter }, router },
      logger,
    });

    const send = () =>
      app.request(INVENTORY_PATH, {
        method: "POST",
        headers: authHeaders(),
        body: JSON.stringify(validInventoryInput()),
      });

    const first = send();
    const second = send();
    const third = send();
    // Wait until all three have actually reached the model (and so are past admission) before
    // firing a fourth - otherwise the fourth could race ahead of the others' own admission.
    while (adapter.calls < 3) {
      await new Promise((resolve) => setTimeout(resolve, 1));
    }

    const fourthResponse = await send();
    expect(fourthResponse.status).toBe(503);
    expect(entries.some((e) => e.outcome === "concurrency_limited")).toBe(true);

    for (const { resolve } of deferred) {
      resolve({
        outputText: validInventoryOutputText(),
        inputTokens: 1,
        outputTokens: 1,
        costMicroUsd: 1,
        latencyMs: 1,
      });
    }
    const [firstRes, secondRes, thirdRes] = await Promise.all([first, second, third]);
    expect(firstRes.status).toBe(200);
    expect(secondRes.status).toBe(200);
    expect(thirdRes.status).toBe(200);

    // Now that the first three have finished and released their slots, a new request is
    // admitted again rather than rejected for concurrency.
    const fifthResponse = send();
    while (adapter.calls < 4) {
      await new Promise((resolve) => setTimeout(resolve, 1));
    }
    deferred[deferred.length - 1]?.resolve({
      outputText: validInventoryOutputText(),
      inputTokens: 1,
      outputTokens: 1,
      costMicroUsd: 1,
      latencyMs: 1,
    });
    expect((await fifthResponse).status).toBe(200);
  });
});

describe("POST /v1/tasks/inventory_from_capture - spend reservation at admission (security review L2)", () => {
  it("reserves a worst-case cost at admission, so a second concurrent request sees the cap as exhausted before the first one's real cost is ever recorded", async () => {
    const { logger } = capturingLogger();
    const deferred: { resolve: (response: ModelResponse) => void }[] = [];
    class DeferredAdapter implements ModelAdapter {
      readonly id = "deferred";
      readonly allowedPrivacy: readonly PrivacyClass[] = ["S"];
      calls = 0;
      generate(): Promise<ModelResponse> {
        this.calls += 1;
        return new Promise((resolve) => {
          deferred.push({ resolve });
        });
      }
    }
    const adapter = new DeferredAdapter();
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [{ adapter: "deferred", model: "m" }],
    };
    // Room for one inventory_from_capture reservation (2,000,000 micro-USD / $2),
    // well above what either request would actually cost - so only the *reservation*, not any
    // actually-recorded cost, can be what blocks the second request.
    const app = createApp({
      env: { ...fakeEnv, dailySpendCapUsd: 2.5 },
      version: "0",
      runDeps: { adapters: { deferred: adapter }, router },
      logger,
    });

    const send = () =>
      app.request(INVENTORY_PATH, {
        method: "POST",
        headers: authHeaders(),
        body: JSON.stringify(validInventoryInput()),
      });

    const first = send();
    while (adapter.calls < 1) {
      await new Promise((resolve) => setTimeout(resolve, 1));
    }

    // The first request is still in flight - its real cost has not been recorded anywhere yet -
    // but the remaining 50 cents cannot cover another full reservation.
    const second = await send();
    expect(second.status).toBe(503);

    deferred[0]?.resolve({
      outputText: validInventoryOutputText(),
      inputTokens: 1,
      outputTokens: 1,
      costMicroUsd: 1,
      latencyMs: 1,
    });
    expect((await first).status).toBe(200);
  });
});

describe("POST /v1/tasks/inventory_from_capture - client disconnect aborts the provider call (security review L2)", () => {
  it("aborts the in-flight provider call's signal when the client's own AbortSignal fires, not only once the task's time budget expires", async () => {
    const { logger } = capturingLogger();
    let receivedSignal: AbortSignal | undefined;
    class SignalRecordingAdapter implements ModelAdapter {
      readonly id = "recorder";
      readonly allowedPrivacy: readonly PrivacyClass[] = ["S"];
      generate(request: ModelRequest & { signal?: AbortSignal }): Promise<ModelResponse> {
        receivedSignal = request.signal;
        return new Promise((_resolve, reject) => {
          request.signal?.addEventListener("abort", () => reject(new Error("aborted")));
        });
      }
    }
    const adapter = new SignalRecordingAdapter();
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [{ adapter: "recorder", model: "m" }],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { recorder: adapter }, router },
      logger,
    });

    const controller = new AbortController();
    const responsePromise = app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput()),
      signal: controller.signal,
    });

    while (!receivedSignal) {
      await new Promise((resolve) => setTimeout(resolve, 1));
    }
    expect(receivedSignal?.aborted).toBe(false);

    controller.abort(); // simulate the client disconnecting

    await new Promise((resolve) => setTimeout(resolve, 10));
    expect(receivedSignal?.aborted).toBe(true);

    // Clean up: the adapter's own promise was rejected by the abort listener above, so the
    // route's handling finishes (mapped to a timeout-shaped response) rather than hanging.
    const res = await responsePromise;
    expect(res.status).toBe(504);
  });
});

// Security review fix round 2, item 1 (M2 residual): flat.mts found that a body with only 2
// "{"/"[" characters total - one top-level object, one array - but millions of flat array
// elements sailed straight through the old bracket-only count at any size, forcing JSON.parse
// and Ajv to materialize the whole thing. Counting "," too (outside string literals) catches
// this regardless of nesting depth.
describe("POST /v1/tasks/inventory_from_capture - flat-array amplification via commas, not brackets (security review fix round 2, item 1)", () => {
  it("rejects a flat array of numbers with 400, never reaching JSON.parse's result through the model", async () => {
    const { logger, entries } = capturingLogger();
    const adapter = new FakeAdapter({ id: "fake", allowedPrivacy: ["S"], script: [] });
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [{ adapter: "fake", model: "fake-1" }],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { fake: adapter }, router },
      logger,
      // Comfortably under the 12 MB body cap, well under 1 MB even, but with a few hundred
      // thousand "," characters outside any string literal.
      maxInventoryBodyBytes: 1024 * 1024,
    });

    const n = 300_000;
    const pathologicalBody = `{"roomKind":"living","roomPlanSummary":null,"images":[${"0,".repeat(n - 1)}0]}`;

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: pathologicalBody,
    });

    expect(res.status).toBe(400);
    const body = (await res.json()) as { error: string };
    expect(body.error).toMatch(/too many nested structures/);
    expect(entries[0]?.outcome).toBe("validation_error");
    expect(adapter.calls).toBe(0);
  });

  // RoomPlan 1 (docs/briefs/roomplan-1-capture-per-room.md): roomPlanSummary is now a structured
  // object, not free text, so unlike the string it replaced (which could hold any amount of
  // prose at zero structural cost), a real one does add genuine structural JSON to the body.
  // This proves a maximally-sized, entirely legitimate summary - RoomPlanSummary's own
  // `maxItems: 64` ceiling on both `surfaces` and `objects` - still comfortably clears
  // MAX_INVENTORY_STRUCTURAL_TOKENS, so a real large room scan is never mistaken for the
  // flat-array attack this check exists for.
  it("does not reject a legitimate, fully-populated RoomPlanSummary (64 surfaces, 64 objects)", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: inventoryRunDeps(validInventoryOutputText()),
      logger,
    });
    const maximalSummary = {
      dimensions: { widthFt: 12, lengthFt: 10, wallHeightFt: 8 },
      surfaces: Array.from({ length: 64 }, () => ({ kind: "window", widthFt: 3, heightFt: 4 })),
      objects: Array.from({ length: 64 }, () => ({
        category: "television",
        widthFt: 3,
        lengthFt: 3,
        heightFt: 3,
        confidence: "medium",
      })),
    };

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput({ roomPlanSummary: maximalSummary })),
    });

    expect(res.status).toBe(200);
  });
});

// Security review fix round 1, M1: "the control that keeps transforms and identifiers out [of
// what reaches the gateway] has no negative test." `additionalProperties: false` on every
// RoomPlan schema is what actually enforces this; this proves the *route* - not just the schema
// in isolation - rejects a body carrying one, with a 400 and no model call at all.
describe("POST /v1/tasks/inventory_from_capture - RoomPlanSummary rejects extra fields (security review fix round 1, M1)", () => {
  it("rejects a surface carrying a transform, with 400 and no model call", async () => {
    const { logger, entries } = capturingLogger();
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: validInventoryOutputText() }],
    });
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [{ adapter: "fake", model: "fake-1" }],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { fake: adapter }, router },
      logger,
    });

    const summaryWithTransform = {
      dimensions: null,
      surfaces: [
        {
          kind: "wall",
          widthFt: 12,
          heightFt: 8,
          // Never a real field - exactly what RoomPlan 3 (#17, multi-room floor plans) would be
          // the natural place to add, per the security review's own scenario.
          transform: [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0.5, 0, -1.2, 1],
        },
      ],
      objects: [],
    };

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput({ roomPlanSummary: summaryWithTransform })),
    });

    expect(res.status).toBe(400);
    expect(entries[0]?.outcome).toBe("validation_error");
    expect(adapter.calls).toBe(0);
  });

  it("rejects an object carrying an identifier, with 400 and no model call", async () => {
    const { logger, entries } = capturingLogger();
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: validInventoryOutputText() }],
    });
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [{ adapter: "fake", model: "fake-1" }],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { fake: adapter }, router },
      logger,
    });

    const summaryWithIdentifier = {
      dimensions: null,
      surfaces: [],
      objects: [
        {
          category: "sofa",
          widthFt: 7,
          lengthFt: 3,
          heightFt: 3,
          confidence: "high",
          identifier: "9D1E6A3E-2B6E-4C1B-9E6E-9C9F6D2C9A10",
        },
      ],
    };

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput({ roomPlanSummary: summaryWithIdentifier })),
    });

    expect(res.status).toBe(400);
    expect(entries[0]?.outcome).toBe("validation_error");
    expect(adapter.calls).toBe(0);
  });

  // Security review L3 ("the summary is never validated... one out-of-range summary disables
  // Find items for that room"): the *route's* own side of this - an out-of-range summary
  // (`wallHeightFt` over its schema maximum) must still be rejected with an ordinary 400, never
  // crash the process or reach the model. The iOS-side fix (drop an invalid summary and send
  // photos only, rather than letting `GatewayClient.send`'s `validate()` throw and abort the
  // whole run) is covered in HomerDomain/AppEnvironment - this is the route's own fail-closed
  // behavior for the same bad input.
  it("rejects an out-of-range summary (wallHeightFt over its schema maximum), with 400 and no model call", async () => {
    const { logger, entries } = capturingLogger();
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: validInventoryOutputText() }],
    });
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [{ adapter: "fake", model: "fake-1" }],
    };
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: { adapters: { fake: adapter }, router },
      logger,
    });

    const outOfRangeSummary = {
      dimensions: { widthFt: 12, lengthFt: 10, wallHeightFt: 1000 },
      surfaces: [],
      objects: [],
    };

    const res = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput({ roomPlanSummary: outOfRangeSummary })),
    });

    expect(res.status).toBe(400);
    expect(entries[0]?.outcome).toBe("validation_error");
    expect(adapter.calls).toBe(0);
  });
});

// Security review fix round 2, item 2: abort.mts found that an aborted provider call's
// reservation was refunded in full (settle(reserved, 0) via the TaskTimeoutError branch, since
// nothing was ever billed *to this call*) even though the provider may have already billed the
// real call in full - there is no way to know, since the response never came back.
describe("POST /v1/tasks/inventory_from_capture - an aborted call's spend-cap reservation is not refunded (security review fix round 2, item 2)", () => {
  it("settles an aborted call as if the full reservation was spent, so a later request is correctly capped", async () => {
    const { logger } = capturingLogger();
    class AbortableAdapter implements ModelAdapter {
      readonly id = "abortable";
      readonly allowedPrivacy: readonly PrivacyClass[] = ["S"];
      generate(request: ModelRequest & { signal?: AbortSignal }): Promise<ModelResponse> {
        return new Promise((resolve, reject) => {
          const timer = setTimeout(
            () =>
              resolve({
                outputText: validInventoryOutputText(),
                inputTokens: 1,
                outputTokens: 1,
                costMicroUsd: 1,
                latencyMs: 1,
              }),
            20,
          );
          request.signal?.addEventListener("abort", () => {
            clearTimeout(timer);
            reject(
              new AdapterError(
                "abortable",
                "request aborted (the caller's AbortSignal fired)",
                false,
              ),
            );
          });
        });
      }
    }
    const adapter = new AbortableAdapter();
    const router: RouterConfig = {
      classify_document: [],
      extract_quote: [],
      inventory_from_capture: [{ adapter: "abortable", model: "m" }],
    };
    const app = createApp({
      // Exactly inventory_from_capture's $2.00 worst-case reservation (spend-cap.ts).
      env: { ...fakeEnv, dailySpendCapUsd: 2 },
      version: "0",
      runDeps: { adapters: { abortable: adapter }, router },
      logger,
    });

    const controller = new AbortController();
    const aborted = app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput()),
      signal: controller.signal,
    });
    await new Promise((resolve) => setTimeout(resolve, 5));
    controller.abort(); // simulate the client disconnecting mid-call
    const abortedRes = await aborted;
    expect(abortedRes.status).toBe(504);

    // Not refunded: the $2 cap should now read as exhausted, even though no real cost was ever
    // recorded for the aborted call (abort.mts: 10 aborted calls at ~$0.30 each in reality, all
    // silently refunded against a $1 cap before this fix).
    const secondRes = await app.request(INVENTORY_PATH, {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify(validInventoryInput()),
    });
    expect(secondRes.status).toBe(503);
  });
});

// Security review fix round 2, item 7: slowbody.mts found that a client who sends headers (with
// an in-cap Content-Length) and then stalls or trickles the body holds one of only
// MAX_INVENTORY_IN_FLIGHT scarce slots for as long as the stall lasts - @hono/node-server's
// `bodyLimit` trusts that header and never itself reads the stream, so nothing actually read the
// body until the old concurrency-limit middleware (which ran *before* that) had already taken
// the slot.
describe("POST /v1/tasks/inventory_from_capture - a stalled upload does not hold an in-flight slot (security review fix round 2, item 7)", () => {
  it("holds no model slot while three request streams await their final chunk", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: inventoryRunDeps(validInventoryOutputText()),
      logger,
    });
    // In-process counterpart to the socket test. No timing guess: wait for the app
    // to consume each prefix and ask for a second chunk before sending the fourth.
    const readers = Array.from({ length: 3 }, () => {
      let notifyRead!: () => void;
      const waiting = new Promise<void>((resolve) => {
        notifyRead = resolve;
      });
      let controller!: ReadableStreamDefaultController<Uint8Array>;
      const body = new ReadableStream<Uint8Array>(
        {
          start(stream) {
            controller = stream;
            stream.enqueue(new TextEncoder().encode('{"roomKind":'));
          },
          pull() {
            notifyRead();
          },
        },
        { highWaterMark: 0 },
      );
      const options = {
        method: "POST",
        headers: { ...authHeaders(), "Content-Length": "100000" },
        body,
        duplex: "half" as const,
      };
      const response = app.fetch(new Request(`http://localhost${INVENTORY_PATH}`, options));
      return { response, waiting, close: () => controller.close() };
    });
    try {
      await Promise.all(readers.map((reader) => reader.waiting));
      const complete = await app.request(INVENTORY_PATH, {
        method: "POST",
        headers: authHeaders(),
        body: JSON.stringify(validInventoryInput()),
      });
      expect(complete.status).toBe(200);
    } finally {
      for (const reader of readers) reader.close();
      await Promise.all(readers.map((reader) => reader.response));
    }
  });

  it("admits a 4th, complete request while 3 earlier uploads are still stalled mid-body", async () => {
    const { logger } = capturingLogger();
    const app = createApp({
      env: fakeEnv,
      version: "0",
      runDeps: inventoryRunDeps(validInventoryOutputText()),
      logger,
    });
    // The same requestTimeout services/gateway/src/index.ts sets on the real server.
    const server = serve({
      fetch: app.fetch,
      port: 0,
      hostname: "127.0.0.1",
      serverOptions: { requestTimeout: 30_000 },
    });
    const stalledSockets: net.Socket[] = [];
    try {
      // Fail on a refused bind/connect as soon as Node reports it. A promise
      // that listens only for success masks the actual error as a test timeout.
      await once(server, "listening");
      const port = (server.address() as net.AddressInfo).port;
      expect((server as http.Server).requestTimeout).toBe(30_000);

      for (let i = 0; i < 3; i += 1) {
        const socket = net.connect(port, "127.0.0.1");
        stalledSockets.push(socket);
        await once(socket, "connect");
        socket.write(
          `POST ${INVENTORY_PATH} HTTP/1.1\r\nHost: x\r\nAuthorization: Bearer ${TOKEN}\r\n` +
            `Content-Type: application/json\r\nContent-Length: 100000\r\n\r\n{"roomKind":`,
        );
      }
      // Give the gateway a moment to have received and started handling the 3 stalled requests'
      // headers (but never their full bodies - they're still stalled).
      await new Promise((resolve) => setTimeout(resolve, 300));

      const status = await new Promise<number | undefined>((resolve, reject) => {
        const req = http.request(
          {
            host: "127.0.0.1",
            port,
            method: "POST",
            path: INVENTORY_PATH,
            headers: authHeaders(),
          },
          (res) => {
            res.resume();
            resolve(res.statusCode);
          },
        );
        req.on("error", reject);
        req.end(JSON.stringify(validInventoryInput()));
      });

      // Not 503: none of the 3 stalled uploads ever finished reading their body, so none of them
      // ever took an in-flight slot at all.
      expect(status).toBe(200);
    } finally {
      for (const socket of stalledSockets) socket.destroy();
      if (server.listening) server.close();
    }
  });
});
