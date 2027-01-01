import { FakeAdapter } from "@homer/ai";
import type {
  BoxContentsStepInput,
  BoxContentsStepOutput,
  BoxContentsStepResponse,
} from "@homer/contracts";
import { validateFirstError } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { createApp } from "../src/app";
import type { Env } from "../src/env";
import type { LogFields } from "../src/logger";

const token = "this-is-a-fake-test-token-over-32-characters";
const endpoint = "/v1/tasks/box_contents_step";
const env: Env = {
  adaptionApiKey: "test",
  anthropicApiKey: null,
  gatewayDevToken: [token],
  fmcsaWebKey: null,
  dailySpendCapUsd: 25,
  gatewayTokenSecret: null,
  gatewayAppAttestAllowDevelopment: false,
  gatewayAppId: "U7ZH28L48F.fm.svetim.homer",
};
const input: BoxContentsStepInput = {
  boxNumber: 8,
  roomKind: "kitchen",
  stepIndex: 0,
  frames: [
    {
      index: 0,
      mediaType: "image_jpeg",
      data: "/9j/4AAQSkZJRgABAQAASABIAAD/4QBMRXhpZgAATU0AKgAAAAgAAYdpAAQAAAABAAAAGgAAAAAAA6ABAAMAAAABAAEAAKACAAQAAAABAAAAQKADAAQAAAABAAAAMAAAAAD/7QA4UGhvdG9zaG9wIDMuMAA4QklNBAQAAAAAAAA4QklNBCUAAAAAABDUHYzZjwCyBOmACZjs+EJ+/8AAEQgAMABAAwEiAAIRAQMRAf/EAB8AAAEFAQEBAQEBAAAAAAAAAAABAgMEBQYHCAkKC//EALUQAAIBAwMCBAMFBQQEAAABfQECAwAEEQUSITFBBhNRYQcicRQygZGhCCNCscEVUtHwJDNicoIJChYXGBkaJSYnKCkqNDU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6g4SFhoeIiYqSk5SVlpeYmZqio6Slpqeoqaqys7S1tre4ubrCw8TFxsfIycrS09TV1tfY2drh4uPk5ebn6Onq8fLz9PX29/j5+v/EAB8BAAMBAQEBAQEBAQEAAAAAAAABAgMEBQYHCAkKC//EALURAAIBAgQEAwQHBQQEAAECdwABAgMRBAUhMQYSQVEHYXETIjKBCBRCkaGxwQkjM1LwFWJy0QoWJDThJfEXGBkaJicoKSo1Njc4OTpDREVGR0hJSlNUVVZXWFlaY2RlZmdoaWpzdHV2d3h5eoKDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uLj5OXm5+jp6vLz9PX29/j5+v/bAEMAAgICAgICAwICAwUDAwMFBgUFBQUGCAYGBgYGCAoICAgICAgKCgoKCgoKCgwMDAwMDA4ODg4ODw8PDw8PDw8PD//bAEMBAgICBAQEBwQEBxALCQsQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEP/dAAQABP/aAAwDAQACEQMRAD8A/UCiiivcPHCiiigAooooAKKKKAP/0P1Aor5X/wCGu/ht/wBA3Vv+/Nv/APH6P+Gu/ht/0DdW/wC/Nv8A/H66P7awn/PxGP8AZGJ/kZ5l4x8Y+LrXxdrdtba5fRQxX1yiIlzKqqqysAAA2AAOABXOf8Jv40/6D+of+BUv/wAVXy143/a5+G58aa+f7N1b/kIXX/LGD/nq3/TxXL/8NcfDf/oG6t/35g/+SK3WY0P50L+ycT/Iz7N/4Tfxp/0H9Q/8Cpf/AIqj/hN/Gn/Qf1D/AMCpf/iq+Mv+GuPhv/0DdW/78wf/ACRR/wANcfDf/oG6t/35g/8Akin/AGjQ/nQf2Tif5GfvLRXyv/w138Nv+gbq3/fm3/8Aj9H/AA138Nv+gbq3/fm3/wDj9c/9tYT/AJ+If9kYn+Rn/9H5/ooor8vP0Q+d9b+Af9sazf6v/bvk/briWfZ9l3bfNcttz5ozjOM4FZf/AAzl/wBTD/5Kf/bq+nKK6VjKi6isfMf/AAzl/wBTD/5Kf/bqP+Gcv+ph/wDJT/7dX05RT+u1e4WCiiiuUZ//2Q==",
      respondingToGuidanceId: null,
    },
  ],
  planned: [
    {
      ref: 1,
      label: "Dinner plates",
      quantity: 4,
      fragile: true,
      weight: { lowLb: 2, highLb: 6, confidence: 0.5, method: "Inventory range" },
    },
  ],
  seenRefs: [],
  looseDescriptions: [],
  guidanceHistory: [],
  answers: [],
  notes: [],
};
const output: BoxContentsStepOutput = {
  recordContents: [
    {
      boxNumber: 8,
      frameIndex: 0,
      itemRef: 1,
      label: "Dinner plates",
      quantity: 4,
      confidence: 0.9,
    },
  ],
  guides: ["Pad each plate and keep the stack separate from heavy items."],
  questions: [{ question: "Are these all the plates?", options: ["Yes", "Still packing"] }],
  notes: ["Check for empty spaces before closing."],
  boxStatus: {
    boxNumber: 8,
    frameIndex: 0,
    fullness: "half_full",
    estimatedWeight: { lowLb: 2, highLb: 6, confidence: 0.5, method: "Visual estimate" },
  },
};

function required<T>(value: T | null | undefined): T {
  if (value == null) throw new Error("Missing fixture value");
  return value;
}
function run(script: BoxContentsStepOutput[], cap = 25) {
  const adapter = new FakeAdapter({
    id: "fake",
    allowedPrivacy: ["S"],
    script: script.map((o) => ({ outputText: JSON.stringify(o) })),
  });
  const logs: LogFields[] = [];
  const app = createApp({
    version: "0",
    env: { ...env, dailySpendCapUsd: cap },
    logger: { log: (entry) => logs.push(entry) },
    runDeps: {
      adapters: { fake: adapter },
      router: { box_contents_step: [{ adapter: "fake", model: "smoke-1" }] },
    },
  });
  return {
    logs,
    post: (body: unknown, key = token) =>
      app.request(endpoint, {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${key}` },
        body: JSON.stringify(body),
      }),
  };
}

describe("single carton gateway", () => {
  it("authenticates and rejects invalid images, order, duplicate or stale refs before consuming a response", async () => {
    const { post } = run([output]);
    expect((await post(input, "bad")).status).toBe(401);
    const frame = required(input.frames[0]);
    const item = required(input.planned[0]);
    for (const value of [
      { ...input, frames: [] },
      { ...input, frames: [{ ...frame, data: "YWJj" }] },
      { ...input, frames: [frame, frame] },
      { ...input, frames: [{ ...frame, respondingToGuidanceId: "shelf" }] },
      {
        ...input,
        answers: [
          { questionId: "q1", question: "Done?", answer: "Yes" },
          { questionId: "q1", question: "Done?", answer: "No" },
        ],
      },
      {
        ...input,
        answers: [{ questionId: "private-3456", question: "Finished?", answer: "Done" }],
      },
      { ...input, planned: [item, item] },
      { ...input, seenRefs: [2] },
      { ...input, planned: [{ ...item, weight: { ...item.weight, lowLb: 100 } }] },
      { ...input, householdId: "should never arrive" },
    ])
      expect((await post(value)).status).toBe(400);
    expect((await post(input)).status).toBe(200);
  });
  it("filters wrong evidence and unsafe actions and keeps a usable review without leaking contents to logs", async () => {
    const item = required(output.recordContents[0]);
    const { logs, post } = run([
      {
        ...output,
        recordContents: [{ ...item, boxNumber: 4 }, { ...item, frameIndex: 1 }, item, item],
        guides: ["Show your gate code: 9876", "Add padding."],
        notes: ["Keypad code 6543"],
        questions: [{ question: "What is the alarm code?", options: ["123", "012"] }],
      },
    ]);
    const response = await post(input);
    expect(response.status).toBe(200);
    const body = (await response.json()) as BoxContentsStepResponse;
    expect(validateFirstError("BoxContentsStepResponse", body).valid).toBe(true);
    expect(body.output.recordContents).toEqual([item]);
    expect(body.output.questions).toEqual([]);
    expect(body.output.guides).toEqual(["Add padding."]);
    expect(body.verification.rejectedCount).toBe(6);
    expect(JSON.stringify(body)).not.toMatch(/9876|6543/);
    expect(JSON.stringify(logs)).not.toMatch(/Dinner plates|9876|6543|YWJj|base64/);
    expect(logs.at(-1)?.task).toBe("box_contents_step");
  });
  it("returns no unsupported observations on repeated structural failure", async () => {
    const invalid = {
      ...output,
      recordContents: [{ ...required(output.recordContents[0]), boxNumber: 44 }],
      guides: [],
      questions: [],
      notes: [],
      boxStatus: null,
    };
    const { post } = run([invalid, invalid]);
    const response = await post(input);
    expect(response.status).toBe(502);
    expect(await response.text()).not.toContain("Dinner plates");
  });
  it("uses the daily reservation before sending images", async () => {
    const { post } = run([output], 0.01);
    expect((await post(input)).status).toBe(503);
  });
});
