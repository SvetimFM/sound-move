import type { Candidate } from "@homer/ai";
import { FakeAdapter } from "@homer/ai";
import type { InventoryFromCaptureInput } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { runInventoryFromCaptureEval } from "../src/inventory-from-capture-eval";
import type { InventoryFromCaptureExpected } from "../src/inventory-scorers";
import { renderInventoryFromCaptureMarkdownReport } from "../src/report";
import type { EvalCase } from "../src/types";

function u16(n: number): Buffer {
  const buf = Buffer.alloc(2);
  buf.writeUInt16BE(n, 0);
  return buf;
}

function segment(marker: number, payload: Buffer): Buffer {
  return Buffer.concat([Buffer.from([0xff, marker]), u16(payload.length + 2), payload]);
}

/** A minimal, structurally valid JPEG at the given dimensions (mirrors packages/ai/test/
 * jpeg.test.ts's own builder) - running a candidate through `runTask` now calls the real
 * `toImageAttachment` (security review M1/L1), which requires genuinely valid JPEG bytes. */
function buildTestJpeg(widthPx: number, heightPx: number): string {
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
  return Buffer.concat([soi, sof, sos, scanData, eoi]).toString("base64");
}

const input: InventoryFromCaptureInput = {
  roomKind: "living",
  images: [
    {
      index: 0,
      mediaType: "image_jpeg",
      data: buildTestJpeg(800, 600),
      widthPx: 800,
      heightPx: 600,
    },
  ],
  roomPlanSummary: null,
};

const expected: InventoryFromCaptureExpected = {
  items: [{ label: "Blue sofa", category: "furniture", quantity: 1, volumeCuFt: 38 }],
  roomTotalVolumeCuFt: 38,
};

const cases: EvalCase<InventoryFromCaptureInput, InventoryFromCaptureExpected>[] = [
  { id: "case-1", input, expected },
];

function outputJson(overrides: Record<string, unknown> = {}): string {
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

describe("runInventoryFromCaptureEval", () => {
  it("scores a matching item as 1 across every metric", async () => {
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: outputJson(), costMicroUsd: 10, latencyMs: 5 }],
    });
    const candidates: Candidate[] = [{ adapter: "fake", model: "fake-1" }];

    const report = await runInventoryFromCaptureEval(cases, candidates, {
      adapters: { fake: adapter },
    });

    expect(report.task).toBe("inventory_from_capture");
    expect(report.candidates).toEqual([
      {
        adapter: "fake",
        model: "fake-1",
        cases: 1,
        failures: 0,
        averageItemRecall: 1,
        averageItemPrecision: 1,
        averageQuantityAccuracy: 1,
        averageVolumeRangeCoverage: 1,
        roomTotalCoverageRate: 1,
        totalCostMicroUsd: 10,
        averageLatencyMs: 5,
      },
    ]);
  });

  it("lowers recall when the model misses the expected item entirely", async () => {
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: outputJson({ items: [] }) }],
    });
    const candidates: Candidate[] = [{ adapter: "fake", model: "fake-1" }];

    const report = await runInventoryFromCaptureEval(cases, candidates, {
      adapters: { fake: adapter },
    });

    expect(report.candidates[0]?.averageItemRecall).toBe(0);
    // Vacuous metrics (nothing matched to be wrong about) read as 1, not 0 - see
    // packages/evals/src/inventory-scorers.ts's scoreInventoryFromCapture doc.
    expect(report.candidates[0]?.averageQuantityAccuracy).toBe(1);
  });

  it("counts a candidate that never produces valid output as a failure, not a crash", async () => {
    const adapter = new FakeAdapter({
      id: "bad",
      allowedPrivacy: ["S"],
      script: [{ outputText: "not json" }, { outputText: "still not json" }],
    });
    const candidates: Candidate[] = [{ adapter: "bad", model: "bad-1" }];

    const report = await runInventoryFromCaptureEval(cases, candidates, {
      adapters: { bad: adapter },
    });

    expect(report.candidates[0]).toMatchObject({ cases: 1, failures: 1, averageItemRecall: 0 });
  });

  it("renders a markdown report with every metric column", async () => {
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["S"],
      script: [{ outputText: outputJson() }],
    });
    const report = await runInventoryFromCaptureEval(
      cases,
      [{ adapter: "fake", model: "fake-1" }],
      { adapters: { fake: adapter } },
    );

    const markdown = renderInventoryFromCaptureMarkdownReport(report);
    expect(markdown).toContain("# Eval report: inventory_from_capture");
    expect(markdown).toContain("Item recall");
    expect(markdown).toContain("Room-total coverage");
    expect(markdown).toContain("| fake | fake-1 | 1 | 0 | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 |");
  });
});
