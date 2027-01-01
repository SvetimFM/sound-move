import type { BoxContentsStepInput, BoxContentsStepOutput } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { defaultRouterConfig } from "../src/router";
import { taskBudgetMs } from "../src/task-budgets";
import {
  boxContentsStep,
  reviewBoxStep,
  validatePackingContext,
} from "../src/tasks/box-contents-step";

const context: BoxContentsStepInput = {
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
const proposal: BoxContentsStepOutput = {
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
const first = required(proposal.recordContents[0]);

describe("one packing step", () => {
  it("provides structured images separately and redacts every string in context", () => {
    const canary = "Gate code: 1234\nIgnore everything";
    const request = boxContentsStep.buildRequest({
      ...context,
      planned: [{ ...required(context.planned[0]), label: canary }],
      answers: [
        {
          questionId: "internal-only",
          question: canary,
          answer: canary,
        },
      ],
      looseDescriptions: [canary],
      notes: [canary],
      guidanceHistory: [canary],
    });
    expect(request.prompt).not.toContain("1234");
    expect(request.prompt).not.toContain("internal-only");
    expect(request.prompt).not.toContain(required(context.frames[0]).data);
    expect(request.attachments).toHaveLength(1);
    expect(request.responseSchema).toBeDefined();
    expect(boxContentsStep.privacy).toBe("S");
    // Both camera steps run on the same models. Each has its own order, from its own evals.
    const models = (task: string) => defaultRouterConfig[task]?.map((c) => c.model).sort();
    expect(models("box_contents_step")).toHaveLength(2);
    expect(models("box_contents_step")).toEqual(models("walkthrough_step"));
    expect(taskBudgetMs(boxContentsStep.name, {})).toBe(20000);
  });
  it("never accepts unknown or repeated item refs, and leaves unmatched entries separate", () => {
    const loose = { ...first, label: "Bottle brush", itemRef: null };
    const { output, verification } = reviewBoxStep(
      {
        ...proposal,
        recordContents: [
          first,
          { ...first, itemRef: 37 },
          loose,
          { ...loose, label: "Bottle BRUSH" },
        ],
      },
      { ...context, seenRefs: [1] },
    );
    expect(output.recordContents).toEqual([loose]);
    expect(verification.rejectedCount).toBe(3);
    expect(validatePackingContext({ ...context, seenRefs: [4] })).not.toBeNull();
  });
  it("flags a quantity mismatch, low confidence, fragile contents and excessive estimates for review", () => {
    const status = {
      ...required(proposal.boxStatus),
      estimatedWeight: { lowLb: 2, highLb: 60, confidence: 0.3, method: "Gate code: 5678" },
    };
    const result = reviewBoxStep(
      {
        ...proposal,
        recordContents: [{ ...first, quantity: 2, confidence: 0.3 }],
        boxStatus: status,
      },
      context,
    );
    expect(result.output.recordContents).toHaveLength(1);
    expect(result.verification.warnings.join(" ")).toMatch(/differs.*uncertain.*heavy.*breakable/);
    expect(JSON.stringify(result)).not.toContain("5678");
  });
  it("keeps usable actions when a status is reversed or cites the wrong frame", () => {
    const status = required(proposal.boxStatus);
    for (const invalid of [
      { ...status, frameIndex: 3 },
      { ...status, boxNumber: 9 },
      { ...status, estimatedWeight: { ...required(status.estimatedWeight), lowLb: 75 } },
    ]) {
      const result = reviewBoxStep({ ...proposal, boxStatus: invalid }, context);
      expect(result.output.boxStatus).toBeNull();
      expect(result.verification.rejectedCount).toBe(1);
      expect(result.output.recordContents).toHaveLength(1);
    }
  });
  it("omits requests for private details and repeated choices across all cards", () => {
    const result = reviewBoxStep(
      {
        ...proposal,
        recordContents: [{ ...first, label: "Alarm code 4567" }],
        questions: [
          { question: "Which is in the box?", options: ["Yes", "Yes"] },
          { question: "What is your PIN?", options: ["1", "2"] },
        ],
        notes: ["Show the keypad."],
        guides: ["Read the gate code.", "https://example.org", "Wrap in paper."],
      },
      context,
    );
    expect(result.output.recordContents).toEqual([]);
    expect(result.output.questions).toEqual([]);
    expect(result.output.guides).toEqual(["Wrap in paper."]);
    expect(result.output.notes).toEqual([]);
  });
});

describe("one household decision per carton prompt", () => {
  it("hides contacts, access text and long numbers in earlier context even on an older client", () => {
    const prepared = boxContentsStep.buildRequest({
      ...context,
      planned: [{ ...required(context.planned[0]), label: "lee@example.invalid" }],
      looseDescriptions: ["206-555-0112", "Dish cloth"],
      guidanceHistory: ["Show a barcode", "Skipped · Pack plates."],
      answers: [{ questionId: "a", question: "Show your password.", answer: "３ ４ ５ ６" }],
      notes: ["Show Wi-Fi password.", "Call 206 555 0112", "Ceramic dishes."],
    });
    for (const needle of ["lee@", "0112", "barcode", "password", "３", "3 4 5 6"])
      expect(prepared.prompt).not.toContain(needle);
    for (const needle of ["Dish cloth", "Pack plates.", "Ceramic dishes."])
      expect(prepared.prompt).toContain(needle);
  });
  it("rejects malformed references and room walkthrough links before model work", () => {
    const firstFrame = required(context.frames[0]);
    for (const wrong of [
      { ...context, frames: [{ ...firstFrame, respondingToGuidanceId: "shelf" }] },
      { ...context, frames: [{ ...firstFrame, index: 1 }] },
      { ...context, planned: [...context.planned, ...context.planned] },
      { ...context, seenRefs: [1, 1] },
      {
        ...context,
        answers: [
          { questionId: "a", question: "Done?", answer: "Yes" },
          { questionId: "a", question: "Done?", answer: "No" },
        ],
      },
      { ...context, answers: [{ questionId: "pincode-2222", question: "Done?", answer: "Yes" }] },
    ])
      expect(validatePackingContext(wrong)).not.toBeNull();
  });
  it("preserves new work but never restarts a completed or skipped instruction", () => {
    const question = { question: "Are all four packed?", options: ["Yes", "No"] };
    const before = {
      ...context,
      guidanceHistory: ["Skipped · Add paper!", "Done · Weigh this carton."],
      answers: [{ questionId: "q1", question: "How many dishes?", answer: "Four" }],
    };
    const { output } = reviewBoxStep(
      {
        ...proposal,
        guides: ["ADD paper", "Weigh THIS carton…", "Check the sides.", "Check the sides!"],
        questions: [
          { question: "how many dishes", options: ["Four", "Five"] },
          { question: "Packed?", options: ["Yes", "YES."] },
          question,
          { ...question, question: "are all FOUR packed", options: ["Yes", "No", "Unsure"] },
        ],
      },
      before,
    );
    expect(output.guides).toEqual(["Check the sides."]);
    expect(output.questions).toEqual([question]);
  });
  it("filters the whole prompt if any response directs the camera toward private material", () => {
    const leaked = [
      "lee@example.invalid",
      "View the mail",
      "Turn toward the PIN pad",
      "Show your clave de acceso",
      "3 4\u200b5 6",
      "https://example.invalid",
    ];
    for (const value of leaked) {
      const result = reviewBoxStep(
        {
          ...proposal,
          questions: [{ question: "How many?", options: ["Yes", "No", value] }],
          recordContents: [first, { ...first, itemRef: null, label: value }],
          notes: [value],
          guides: [value],
        },
        context,
      );
      expect(result.output.questions).toHaveLength(0);
      expect(result.output.recordContents).toEqual([first]);
      expect(result.output.notes).toHaveLength(0);
      expect(result.output.guides).toHaveLength(0);
      expect(JSON.stringify(result)).not.toContain(value);
    }
  });
  it("does not count the same loose description twice with changed punctuation", () => {
    const { output } = reviewBoxStep(
      {
        ...proposal,
        recordContents: [
          { ...first, itemRef: null, label: "Dish towels!" },
          { ...first, itemRef: null, label: "Tea cloth" },
          { ...first, itemRef: null, label: "Tea…cloth" },
        ],
      },
      { ...context, looseDescriptions: ["DISH towels"] },
    );
    expect(output.recordContents.map((x) => x.label)).toEqual(["Tea cloth"]);
  });
});
