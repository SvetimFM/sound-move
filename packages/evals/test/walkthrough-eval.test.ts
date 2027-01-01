import type { Candidate, ModelAdapter } from "@homer/ai";
import { describe, expect, it } from "vitest";
import { renderWalkthroughStepMarkdownReport } from "../src/report";
import type { WalkthroughSessionCase, WalkthroughSessionNode } from "../src/walkthrough-corpus";
import { followUpKey } from "../src/walkthrough-corpus";
import { runWalkthroughStepEval } from "../src/walkthrough-eval";

function u16(n: number): Buffer {
  const buf = Buffer.alloc(2);
  buf.writeUInt16BE(n, 0);
  return buf;
}

function segment(marker: number, payload: Buffer): Buffer {
  return Buffer.concat([Buffer.from([0xff, marker]), u16(payload.length + 2), payload]);
}

/** A minimal, structurally valid JPEG (mirrors packages/ai/test/jpeg.test.ts's own builder) -
 * `walkthroughStep.buildRequest` runs every frame through the real `toWalkthroughFrameAttachment`
 * (same JPEG validation inventory_from_capture's own path uses), so a placeholder string is not
 * enough test data here. */
const TEST_JPEG_BASE64: string = (() => {
  const soi = Buffer.from([0xff, 0xd8]);
  const sof = segment(
    0xc0,
    Buffer.concat([Buffer.from([0x08]), u16(600), u16(800), Buffer.from([0x01, 0x01, 0x11, 0x00])]),
  );
  const sos = segment(0xda, Buffer.from([0x01, 0x01, 0x00, 0x00, 0x3f, 0x00]));
  const scanData = Buffer.from([0x00, 0x00, 0x00, 0x00]);
  const eoi = Buffer.from([0xff, 0xd9]);
  return Buffer.concat([soi, sof, sos, scanData, eoi]).toString("base64");
})();

function proposeItem(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    type: "propose_item",
    ref: "itm_1",
    label: "Blue sofa",
    category: "furniture",
    quantity: 1,
    quantityIsEstimate: false,
    volume: { lowCuFt: 30, highCuFt: 45, confidence: 0.6, method: "category_prior" },
    weight: { lowLb: 100, highLb: 180, confidence: 0.6, method: "category_prior" },
    dimensionRange: null,
    fragile: false,
    disassemblyNotes: null,
    confidence: 0.8,
    basis: "seen",
    basisReason: null,
    frameIndex: 0,
    boundingBox: { x: 0.1, y: 0.4, width: 0.6, height: 0.4 },
    refines: null,
    ...overrides,
  };
}

function guide(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    type: "guide",
    id: "g1",
    kind: "zoom_in",
    target: "the bookshelf",
    reason: "can't count the books",
    frameIndex: 0,
    boundingBox: null,
    priority: "high",
    ...overrides,
  };
}

function node(response: Record<string, unknown>, frameCount = 1): WalkthroughSessionNode {
  return { frameData: Array.from({ length: frameCount }, () => TEST_JPEG_BASE64), response };
}

const candidates: Candidate[] = [{ adapter: "fake", model: "smoke-1" }];

describe("runWalkthroughStepEval - offline replay", () => {
  it("scores perfect recall/precision when the session's known items exactly match expected", async () => {
    const sessionCase: WalkthroughSessionCase = {
      id: "case-1",
      roomKind: "living",
      roomLabel: "Living room",
      roomPlanSummary: null,
      steps: [node({ actions: [proposeItem()] })],
      followUps: new Map(),
      expected: { items: [{ label: "Blue sofa", category: "furniture", quantity: 1 }] },
    };

    const report = await runWalkthroughStepEval([sessionCase], candidates, {
      offline: true,
      adapters: {},
    });

    expect(report.task).toBe("walkthrough_step");
    expect(report.candidates[0]).toMatchObject({
      cases: 1,
      failures: 0,
      averageItemRecall: 1,
      averageItemPrecision: 1,
      averageStepsPerRoom: 1,
    });
  });

  it("follows a guide action to a matching followUp and scores the guidance as useful", async () => {
    const key = followUpKey("zoom_in", "the bookshelf");
    const sessionCase: WalkthroughSessionCase = {
      id: "case-1",
      roomKind: "bedroom",
      roomLabel: "Primary bedroom",
      roomPlanSummary: null,
      steps: [node({ actions: [proposeItem({ ref: "itm_bed", label: "Bed" }), guide()] })],
      followUps: new Map([
        [
          key,
          node({ actions: [proposeItem({ ref: "itm_books", label: "Books", category: "books" })] }),
        ],
      ]),
      expected: {
        items: [
          { label: "Bed", category: "furniture", quantity: 1 },
          { label: "Books", category: "books", quantity: 1 },
        ],
      },
    };

    const report = await runWalkthroughStepEval([sessionCase], candidates, {
      offline: true,
      adapters: {},
    });

    expect(report.candidates[0]).toMatchObject({
      averageItemRecall: 1,
      averageItemPrecision: 1,
      averageGuidanceUsefulness: 1,
      averageStepsPerRoom: 2,
    });
  });

  it("scores guidance as not useful when the follow-up reveals nothing new", async () => {
    const key = followUpKey("zoom_in", "the bookshelf");
    const sessionCase: WalkthroughSessionCase = {
      id: "case-1",
      roomKind: "bedroom",
      roomLabel: "Primary bedroom",
      roomPlanSummary: null,
      steps: [node({ actions: [proposeItem(), guide()] })],
      // The follow-up "re-sees" the same item (same ref) rather than revealing anything new.
      followUps: new Map([[key, node({ actions: [proposeItem()] })]]),
      expected: { items: [{ label: "Blue sofa", category: "furniture", quantity: 1 }] },
    };

    const report = await runWalkthroughStepEval([sessionCase], candidates, {
      offline: true,
      adapters: {},
    });

    expect(report.candidates[0]?.averageGuidanceUsefulness).toBe(0);
  });

  it("reads as a vacuous 1.0 guidance usefulness when no prompt was ever followed", async () => {
    const sessionCase: WalkthroughSessionCase = {
      id: "case-1",
      roomKind: "living",
      roomLabel: "Living room",
      roomPlanSummary: null,
      steps: [node({ actions: [proposeItem()] })], // no guide action at all
      followUps: new Map(),
      expected: { items: [{ label: "Blue sofa", category: "furniture", quantity: 1 }] },
    };

    const report = await runWalkthroughStepEval([sessionCase], candidates, {
      offline: true,
      adapters: {},
    });

    expect(report.candidates[0]?.averageGuidanceUsefulness).toBe(1);
  });

  it("ends the session once default steps run out and no guide was followed", async () => {
    const sessionCase: WalkthroughSessionCase = {
      id: "case-1",
      roomKind: "living",
      roomLabel: "Living room",
      roomPlanSummary: null,
      steps: [node({ actions: [proposeItem()] })], // exactly one default step, no follow-up
      followUps: new Map(),
      expected: { items: [{ label: "Blue sofa", category: "furniture", quantity: 1 }] },
    };

    const report = await runWalkthroughStepEval([sessionCase], candidates, {
      offline: true,
      adapters: {},
    });

    expect(report.candidates[0]?.averageStepsPerRoom).toBe(1);
  });

  it("advances through multiple default steps when no guide is followed", async () => {
    const sessionCase: WalkthroughSessionCase = {
      id: "case-1",
      roomKind: "living",
      roomLabel: "Living room",
      roomPlanSummary: null,
      steps: [
        node({ actions: [proposeItem({ ref: "a" })] }),
        node({ actions: [proposeItem({ ref: "b", label: "Lamp", category: "decor" })] }),
      ],
      followUps: new Map(),
      expected: {
        items: [
          { label: "Blue sofa", category: "furniture", quantity: 1 },
          { label: "Lamp", category: "decor", quantity: 1 },
        ],
      },
    };

    const report = await runWalkthroughStepEval([sessionCase], candidates, {
      offline: true,
      adapters: {},
    });

    expect(report.candidates[0]).toMatchObject({ averageStepsPerRoom: 2, averageItemRecall: 1 });
  });

  it("counts a repeated prompt when a later step re-emits an already-skipped guide", async () => {
    const sessionCase: WalkthroughSessionCase = {
      id: "case-1",
      roomKind: "living",
      roomLabel: "Living room",
      roomPlanSummary: null,
      steps: [
        // Step 0 asks to zoom in, but there's no matching follow-up, so it gets "skipped".
        node({ actions: [guide({ id: "g1" })] }),
        // Step 1 asks the exact same thing again - a no-nag violation.
        node({ actions: [guide({ id: "g2" })] }),
      ],
      followUps: new Map(),
      expected: { items: [] },
    };

    const report = await runWalkthroughStepEval([sessionCase], candidates, {
      offline: true,
      adapters: {},
    });

    expect(report.candidates[0]?.averageRepeatedPrompts).toBe(1);
  });

  it("drops a structurally invalid action (hard check) before it ever reaches session state", async () => {
    const badAction = proposeItem({ frameIndex: 5 }); // only 1 frame is ever sent
    const sessionCase: WalkthroughSessionCase = {
      id: "case-1",
      roomKind: "living",
      roomLabel: "Living room",
      roomPlanSummary: null,
      steps: [node({ actions: [badAction] })],
      followUps: new Map(),
      expected: { items: [{ label: "Blue sofa", category: "furniture", quantity: 1 }] },
    };

    const report = await runWalkthroughStepEval([sessionCase], candidates, {
      offline: true,
      adapters: {},
    });

    // The bad action never entered knownItems, so it was never matched against expected.
    expect(report.candidates[0]?.averageItemRecall).toBe(0);
  });

  it("accumulates cost and latency across every step", async () => {
    const sessionCase: WalkthroughSessionCase = {
      id: "case-1",
      roomKind: "living",
      roomLabel: "Living room",
      roomPlanSummary: null,
      steps: [node({ actions: [] }), node({ actions: [] })],
      followUps: new Map(),
      expected: { items: [] },
    };

    const report = await runWalkthroughStepEval([sessionCase], candidates, {
      offline: true,
      adapters: {},
    });

    expect(report.candidates[0]?.totalCostMicroUsd).toBeGreaterThan(0);
    expect(report.candidates[0]?.averageLatencyMs).toBeGreaterThan(0);
  });

  it("renders a markdown report with every metric column", async () => {
    const sessionCase: WalkthroughSessionCase = {
      id: "case-1",
      roomKind: "living",
      roomLabel: "Living room",
      roomPlanSummary: null,
      steps: [node({ actions: [proposeItem()] })],
      followUps: new Map(),
      expected: { items: [{ label: "Blue sofa", category: "furniture", quantity: 1 }] },
    };

    const report = await runWalkthroughStepEval([sessionCase], candidates, {
      offline: true,
      adapters: {},
    });
    const markdown = renderWalkthroughStepMarkdownReport(report);

    expect(markdown).toContain("# Eval report: walkthrough_step");
    expect(markdown).toContain("Guidance usefulness");
    expect(markdown).toContain("Repeated prompts");
    expect(markdown).toContain("Steps/room");
  });
});

describe("runWalkthroughStepEval - registered-adapter errors (non-offline)", () => {
  it("counts a case as a failure when the candidate's adapter isn't registered", async () => {
    const sessionCase: WalkthroughSessionCase = {
      id: "case-1",
      roomKind: "living",
      roomLabel: "Living room",
      roomPlanSummary: null,
      steps: [node({ actions: [] })],
      followUps: new Map(),
      expected: { items: [] },
    };

    const report = await runWalkthroughStepEval(
      [sessionCase],
      [{ adapter: "missing", model: "m" }],
      { offline: false, adapters: {} },
    );

    expect(report.candidates[0]).toMatchObject({ cases: 1, failures: 1 });
  });

  it("runs a real-shaped adapter end to end when offline is false", async () => {
    class EchoAdapter implements ModelAdapter {
      readonly id = "real";
      readonly allowedPrivacy = ["A", "H", "S"] as const;
      async generate() {
        return {
          outputText: JSON.stringify({ actions: [proposeItem()] }),
          inputTokens: 1,
          outputTokens: 1,
          costMicroUsd: 1,
          latencyMs: 1,
        };
      }
    }
    const sessionCase: WalkthroughSessionCase = {
      id: "case-1",
      roomKind: "living",
      roomLabel: "Living room",
      roomPlanSummary: null,
      steps: [node({ actions: [] })], // the node's own response is irrelevant - the adapter is real
      followUps: new Map(),
      expected: { items: [{ label: "Blue sofa", category: "furniture", quantity: 1 }] },
    };

    const report = await runWalkthroughStepEval([sessionCase], [{ adapter: "real", model: "m" }], {
      offline: false,
      adapters: { real: new EchoAdapter() },
    });

    expect(report.candidates[0]).toMatchObject({ failures: 0, averageItemRecall: 1 });
  });
});

describe("walkthrough replay and the live phone", () => {
  const question = {
    type: "ask_user",
    id: "q-sofa",
    question: "How many pillows?",
    aboutRef: "itm_1",
    options: [],
  };
  const reply = {
    id: question.id,
    question: question.question,
    aboutRef: question.aboutRef,
    answer: "Two pillows",
  };
  const sample: WalkthroughSessionCase = {
    id: "guided",
    roomKind: "living",
    roomLabel: "Room",
    roomPlanSummary: null,
    steps: [node({ actions: [guide()] })],
    followUps: new Map(),
    expected: { items: [] },
  };

  it("scores a repeated request without entering the follow-up loop a second time", async () => {
    const reports = await runWalkthroughStepEval(
      [
        {
          ...sample,
          followUps: new Map([
            [followUpKey("zoom_in", "the bookshelf"), node({ actions: [guide({ id: "again" })] })],
          ]),
        },
      ],
      candidates,
      { offline: true, adapters: {} },
    );
    expect(reports.candidates[0]).toMatchObject({
      failures: 0,
      averageRepeatedPrompts: 1,
      averageStepsPerRoom: 2,
    });
  });

  it("respects a skipped target across changes in punctuation, case and request kind", async () => {
    const later = guide({ id: "next", target: "The BOOKSHELF!", kind: "pan" });
    const reports = await runWalkthroughStepEval(
      [
        {
          ...sample,
          steps: [...sample.steps, node({ actions: [later] })],
          followUps: new Map([
            [followUpKey("pan", "The BOOKSHELF!"), node({ actions: [proposeItem()] })],
          ]),
        },
      ],
      candidates,
      { offline: true, adapters: {} },
    );
    expect(reports.candidates[0]).toMatchObject({
      failures: 0,
      averageRepeatedPrompts: 1,
      averageStepsPerRoom: 2,
    });
  });

  it("sends the actual reply and links only the first new photo, while excluding an old or declined answer", async () => {
    const prompts: string[] = [];
    const wrong = { ...question, id: "other", question: "Which chair?" };
    const skipped = { ...question, id: "table", question: "Which table?" };
    const actions = [proposeItem(), guide(), question, wrong, skipped];
    const adapter: ModelAdapter = {
      id: "local",
      allowedPrivacy: ["A", "H", "S"],
      async generate(request) {
        prompts.push(request.prompt);
        return {
          outputText: JSON.stringify({ actions: prompts.length === 1 ? actions : [] }),
          inputTokens: 1,
          outputTokens: 1,
          costMicroUsd: 0,
          latencyMs: 0,
        };
      },
    };
    const report = await runWalkthroughStepEval(
      [
        {
          ...sample,
          steps: [
            {
              ...node({ actions: [] }),
              replies: [
                reply,
                { ...reply, id: wrong.id, answer: "Stale answer" },
                { ...reply, id: skipped.id, question: skipped.question, answer: null },
              ],
            },
          ],
          followUps: new Map([[followUpKey("zoom_in", "the bookshelf"), node({ actions: [] }, 2)]]),
        },
      ],
      [{ adapter: "local", model: "fiction" }],
      { offline: false, adapters: { local: adapter } },
    );
    expect(report.candidates[0]?.failures).toBe(0);
    expect(prompts).toHaveLength(2);
    expect(prompts[1]).toContain("Frame 0 follows request [g1].");
    expect(prompts[1]).not.toContain("Frame 1 follows");
    expect(prompts[1]).toContain('"How many pillows?" -> "Two pillows"');
    expect(prompts[1]).not.toMatch(/Stale answer|Which table/u);
  });

  it("marks missing or unusable sessions as failed, including a failure after an early success", async () => {
    const broken = node({ actions: [proposeItem({ frameIndex: 3 })] });
    const secret = {
      ...node({ actions: [question] }),
      replies: [{ ...reply, answer: "Door code 0000" }],
    };
    const report = await runWalkthroughStepEval(
      [
        { ...sample, steps: [] },
        { ...sample, steps: [node({ actions: [proposeItem()] }), broken] },
        { ...sample, steps: [secret] },
      ],
      candidates,
      { offline: true, adapters: {} },
    );
    expect(report.candidates[0]).toMatchObject({ cases: 3, failures: 3 });
  });
});
