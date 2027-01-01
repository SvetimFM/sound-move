import { FakeAdapter } from "@homer/ai";
import type { PackingPlan, PlanPackingInput, PlanPackingResponse } from "@homer/contracts";
import { validateFirstError } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { createApp } from "../src/app";
import type { Env } from "../src/env";
import type { LogFields } from "../src/logger";

const token = "this-is-a-fake-test-token-over-32-characters";
const endpoint = "/v1/tasks/plan_packing";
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

const itemId = "aaaaaaaa-1111-4111-8111-123456789012";
const weight = { lowLb: 10, highLb: 42, confidence: 0.4, method: "inventory" };
const item = {
  itemId,
  label: "Example dish set",
  category: "kitchenware" as const,
  quantity: 12,
  quantityIsEstimate: false,
  dimensionRange: null,
  fragile: true,
  weight,
  disassemblyNotes: null,
  volume: { lowCuFt: 2, highCuFt: 3, method: "inventory", confidence: 0.4 },
};
const room = { roomName: "Room 1", roomKind: "kitchen" as const, items: [item] };
const input: PlanPackingInput = { rooms: [room], whoPacks: "household", dateWindow: null };
const box = {
  ref: "box-1",
  boxType: "dish_pack" as const,
  roomIndex: 0,
  itemRefs: [itemId],
  estimatedWeight: weight,
  packingNotes: "Separate plates",
  fragile: true,
  looseDescriptions: [],
};
const plan: PackingPlan = { boxes: [box], materials: [], notes: [], questions: [] };

function harness(outputs: PackingPlan[], cap = 25) {
  const adapter = new FakeAdapter({
    id: "fake",
    allowedPrivacy: ["S"],
    script: outputs.map((output) => ({ outputText: JSON.stringify(output) })),
  });
  const entries: LogFields[] = [];
  const app = createApp({
    version: "0",
    env: { ...env, dailySpendCapUsd: cap },
    logger: { log: (entry) => entries.push(entry) },
    runDeps: {
      adapters: { fake: adapter },
      router: { plan_packing: [{ adapter: "fake", model: "scripted" }] },
    },
  });
  function post(body: unknown, key: string = token) {
    return app.request(endpoint, {
      method: "POST",
      headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify(body),
    });
  }
  return { post, entries };
}

describe("plan_packing gateway", () => {
  it("returns a valid plan, flags possible excess weight and keeps sensitive values out of logs and advice", async () => {
    const { post, entries } = harness([plan]);
    const response = await post(input);
    expect(response.status).toBe(200);
    const body = (await response.json()) as PlanPackingResponse;
    expect(validateFirstError("PlanPackingResponse", body).valid).toBe(true);
    expect(body.verification.structuralChecks.every((c) => c.passed)).toBe(true);
    expect(body.verification.softFlags.some((c) => c.reason?.includes("planning target"))).toBe(
      true,
    );
    expect(JSON.stringify(body)).not.toContain("9876");
    expect(JSON.stringify(entries)).not.toContain("Example dish set");
    expect(JSON.stringify(entries)).not.toContain(itemId);
    expect(entries.at(-1)?.task).toBe("plan_packing");
    expect(body.attempts.at(-1)?.outcome).toBe("valid");
  });

  it("authenticates before using the model and declines unordered or ambiguous inputs", async () => {
    const { post } = harness([plan]);
    expect((await post(input, "bad")).status).toBe(401);
    for (const bad of [
      { ...input, rooms: [] },
      { ...input, rooms: [{ ...room, items: [] }] },
      { ...input, rooms: [room, { ...room, items: [{ ...item, itemId: itemId.toUpperCase() }] }] },
      { ...input, rooms: [{ ...room, items: [{ ...item, weight: { ...weight, lowLb: 56 } }] }] },
      {
        ...input,
        dateWindow: { earliestOn: "2027-04-03", latestOn: "2027-04-02", flexibility: "flexible" },
      },
      { ...input, address: "should not cross the boundary" },
    ])
      expect((await post(bad)).status).toBe(400);
    expect((await post(input)).status).toBe(200);
  });

  it("keeps the model output behind review when a repair fails", async () => {
    const materials = [
      {
        name: "Tape",
        quantity: { low: 3, high: 2, method: null, confidence: null },
        why: "Seal boxes",
      },
    ];
    const beyondRoom = {
      ...input,
      rooms: [
        room,
        {
          ...room,
          roomName: "Room 2",
          items: [{ ...item, itemId: "bbbbbbbb-1111-4111-8111-123456789012" }],
        },
      ],
    };
    for (const bad of [
      { ...plan, boxes: [{ ...box, itemRefs: [itemId, itemId] }] },
      { ...plan, boxes: [box, { ...box, ref: "box-2" }] },
      { ...plan, boxes: [{ ...box, roomIndex: 1 }] },
      { ...plan, boxes: [{ ...box, estimatedWeight: { ...weight, lowLb: 111 } }] },
      { ...plan, boxes: [{ ...box, ref: "Gate code 1234" }] },
      { ...plan, boxes: [{ ...box, estimatedWeight: { ...weight, method: "Gate code: 9876" } }] },
      {
        ...plan,
        questions: [
          {
            question: "What is the door code?",
            options: ["Enter now", "Next"],
            relatedBoxRef: null,
          },
        ],
      },
      { ...plan, materials },
    ]) {
      const { post, entries } = harness([bad, bad]);
      const response = await post(beyondRoom);
      expect(response.status).toBe(502);
      const text = await response.text();
      expect(text).not.toContain(itemId);
      expect(text).not.toContain("9876");
      expect(JSON.stringify(entries)).not.toContain("9876");
      expect(entries.at(-1)?.outcome).toBe("provider_error");
    }
  });

  it("returns a successful repair and respects the shared spend budget", async () => {
    const bad = { ...plan, boxes: [{ ...box, itemRefs: [itemId, itemId] }] };
    const { post } = harness([bad, plan]);
    const response = await post(input);
    expect(response.status).toBe(200);
    expect(((await response.json()) as PlanPackingResponse).attempts.at(-1)?.outcome).toBe(
      "repaired",
    );
    expect((await harness([plan], 0).post(input)).status).toBe(503);
  });
});

describe("Plan review and compatibility", () => {
  it("admits the exact legacy shape but refuses partially upgraded or overly specific plans", async () => {
    const { post } = harness([plan, plan]);
    const { dimensionRange, quantityIsEstimate, ...legacy } = item;
    const submit = (row: unknown, name = "Room 1") =>
      post({ ...input, rooms: [{ ...room, roomName: name, items: [row] }] });
    expect((await submit(legacy, "Personal room")).status).toBe(200);
    for (const bad of [
      { ...legacy, dimensionRange },
      { ...legacy, quantityIsEstimate },
      { ...item, weight: { ...weight, method: "private note" } },
      { ...item, dimensionRange: { lowIn: 10, highIn: 2, confidence: 0.3, method: null } },
      { ...item, label: "Please pay for this" },
      { ...item, disassemblyNotes: "my household note" },
    ])
      expect((await submit(bad)).status).toBe(400);
    expect((await submit(item, "My private bedroom")).status).toBe(400);
    const mixed = {
      ...room,
      roomName: "Room 2",
      items: [{ ...legacy, itemId: "cccccbbb-1111-4111-8111-123456789012" }],
    };
    expect((await post({ ...input, rooms: [room, mixed] })).status).toBe(400);
    const response = await submit(item);
    expect(response.status).toBe(200);
    expect(((await response.json()) as PlanPackingResponse).attempts.at(-1)?.taskVersion).toBe("2");
  });
});
