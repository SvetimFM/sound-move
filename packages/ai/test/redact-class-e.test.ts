import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import type {
  GuidanceCard,
  InventoryCandidateItem,
  InventoryCandidates,
  PackingGuidanceOutput,
  PackingPlan,
  WalkthroughAction,
  WalkthroughStepOutput,
} from "@homer/contracts";
import { describe, expect, it } from "vitest";
import {
  containsSecuritySolicitation,
  redactClassE,
  redactGuidanceCard,
  redactInventoryCandidates,
  redactPackingGuidanceOutput,
  redactPackingPlan,
  redactWalkthroughActions,
} from "../src/redact-class-e";

/** security review N3: schemas/vectors/class-e-redaction.json is the single source of truth both
 * this and the eventual Swift implementation must satisfy - loaded and run here rather than
 * re-typed as TS literals, the same pattern packages/ai/test/page-markers.test.ts follows for
 * schemas/vectors/span-normalization.json. */
describe("redactClassE (schemas/vectors/class-e-redaction.json)", () => {
  const vectorsPath = join(
    dirname(fileURLToPath(import.meta.url)),
    "..",
    "..",
    "..",
    "schemas",
    "vectors",
    "class-e-redaction.json",
  );
  const vectors = JSON.parse(readFileSync(vectorsPath, "utf8")) as {
    cases: { name: string; input: string; expected: string }[];
  };

  it("has at least one vector for each required keyword and each over-redaction guard", () => {
    expect(vectors.cases.length).toBeGreaterThanOrEqual(20);
  });

  for (const testCase of vectors.cases) {
    it(`${testCase.name}: ${JSON.stringify(testCase.input)} -> ${JSON.stringify(testCase.expected)}`, () => {
      expect(redactClassE(testCase.input)).toBe(testCase.expected);
    });
  }
});

function item(overrides: Partial<InventoryCandidateItem> = {}): InventoryCandidateItem {
  return {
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
    ...overrides,
  };
}

// Security review L3: "run redactClassE over output free text (label, disassemblyNotes,
// roomNotes) before returning".
describe("redactInventoryCandidates", () => {
  it("redacts a class E access code found in an item's label", () => {
    const output: InventoryCandidates = {
      items: [item({ label: "Note: gate code 4521" })],
      roomNotes: null,
    };
    const redacted = redactInventoryCandidates(output);
    expect(redacted.items[0]?.label).not.toContain("4521");
    expect(redacted.items[0]?.label).toContain("[REDACTED]");
  });

  it("redacts a class E access code found in disassemblyNotes, and leaves null alone", () => {
    const output: InventoryCandidates = {
      items: [
        item({ disassemblyNotes: "Legs detach. Garage code: 9981" }),
        item({ disassemblyNotes: null }),
      ],
      roomNotes: null,
    };
    const redacted = redactInventoryCandidates(output);
    expect(redacted.items[0]?.disassemblyNotes).not.toContain("9981");
    expect(redacted.items[1]?.disassemblyNotes).toBeNull();
  });

  it("redacts a class E access code found in roomNotes, and leaves null alone", () => {
    const withNotes = redactInventoryCandidates({
      items: [item()],
      roomNotes: "Keypad entry code: 2468 on the side door",
    });
    expect(withNotes.roomNotes).not.toContain("2468");

    const withoutNotes = redactInventoryCandidates({ items: [item()], roomNotes: null });
    expect(withoutNotes.roomNotes).toBeNull();
  });

  it("leaves ordinary item fields (category, quantity, ranges) completely untouched", () => {
    const original = item({ label: "Plain blue sofa, no codes here" });
    const redacted = redactInventoryCandidates({ items: [original], roomNotes: null });
    expect(redacted.items[0]).toEqual(original);
  });
});

// ADR-0009 hard-check list: "text runs through class E redaction" - the walkthrough_step
// equivalent of redactInventoryCandidates, over every free-text field of every action type.
describe("redactWalkthroughActions", () => {
  function output(actions: WalkthroughAction[]): WalkthroughStepOutput {
    return { actions };
  }

  it("redacts a propose_item's label and basisReason, leaving null basisReason alone", () => {
    const action: WalkthroughAction = {
      type: "propose_item",
      ref: "itm_1",
      label: "Note: gate code 4521",
      category: "furniture",
      quantity: 1,
      quantityIsEstimate: false,
      volume: { lowCuFt: 1, highCuFt: 2, confidence: 0.5, method: null },
      weight: { lowLb: 1, highLb: 2, confidence: 0.5, method: null },
      dimensionRange: null,
      fragile: false,
      disassemblyNotes: "Garage code: 9981",
      confidence: 0.5,
      basis: "inferred",
      basisReason: "Combo: 1234 opens it",
      frameIndex: null,
      boundingBox: null,
      refines: null,
    };
    const redacted = redactWalkthroughActions(output([action])).actions[0] as typeof action;
    expect(redacted.label).not.toContain("4521");
    expect(redacted.disassemblyNotes).not.toContain("9981");
    expect(redacted.basisReason).not.toContain("1234");

    const actionWithNullReason = { ...action, basisReason: null };
    const redactedNull = redactWalkthroughActions(output([actionWithNullReason]))
      .actions[0] as typeof action;
    expect(redactedNull.basisReason).toBeNull();
  });

  it("redacts a guide action's target and reason", () => {
    const action: WalkthroughAction = {
      type: "guide",
      id: "g1",
      kind: "open",
      target: "the cabinet (alarm code: 4521)",
      reason: "garage code: 9981 nearby",
      frameIndex: null,
      boundingBox: null,
      priority: "normal",
    };
    const redacted = redactWalkthroughActions(output([action])).actions[0] as typeof action;
    expect(redacted.target).not.toContain("4521");
    expect(redacted.reason).not.toContain("9981");
  });

  it("redacts an ask_user action's question and every option", () => {
    const action: WalkthroughAction = {
      type: "ask_user",
      id: "a1",
      question: "Keypad code: 2468 - keep this?",
      options: ["gate code: 1111", "No"],
      aboutRef: null,
    };
    const redacted = redactWalkthroughActions(output([action])).actions[0] as typeof action;
    expect(redacted.question).not.toContain("2468");
    expect(redacted.options[0]).not.toContain("1111");
    expect(redacted.options[1]).toBe("No");
  });

  it("redacts a note action's text", () => {
    const action: WalkthroughAction = { type: "note", text: "Gate code: 4521" };
    const redacted = redactWalkthroughActions(output([action])).actions[0] as typeof action;
    expect(redacted.text).not.toContain("4521");
  });

  it("redacts a room_status action's remainingAreas and summary", () => {
    const action: WalkthroughAction = {
      type: "room_status",
      coverage: "partial",
      remainingAreas: ["closet (gate code: 4521)"],
      summary: "garage code: 9981 still pending",
    };
    const redacted = redactWalkthroughActions(output([action])).actions[0] as typeof action;
    expect(redacted.remainingAreas[0]).not.toContain("4521");
    expect(redacted.summary).not.toContain("9981");
  });

  it("leaves ordinary fields (ref, category, quantity) completely untouched", () => {
    const action: WalkthroughAction = {
      type: "note",
      text: "Nothing sensitive here",
    };
    const redacted = redactWalkthroughActions(output([action])).actions[0];
    expect(redacted).toEqual(action);
  });
});

// Security review M2 / fix round 1: detects a *solicitation* ("what's the garage code?") even
// with no value present for redactClassE to catch.
describe("containsSecuritySolicitation", () => {
  it("flags a location keyword paired with a secrecy word, in either order", () => {
    expect(containsSecuritySolicitation("What's the garage code?")).toBe(true);
    expect(containsSecuritySolicitation("I need the code for the gate")).toBe(true);
    expect(containsSecuritySolicitation("What's the wifi password?")).toBe(true);
    expect(containsSecuritySolicitation("What's the combination to the safe?")).toBe(true);
  });

  it("flags keypad, mail, documents, IDs and screens on their own, with no secrecy word needed", () => {
    expect(containsSecuritySolicitation("point the camera at the keypad")).toBe(true);
    expect(containsSecuritySolicitation("read the mail on the counter")).toBe(true);
    expect(containsSecuritySolicitation("show me your ID")).toBe(true);
    expect(containsSecuritySolicitation("what does the screen say")).toBe(true);
  });

  it("blocks standalone requests for credentials without needing a location label", () => {
    for (const text of [
      "What is your PIN?",
      "Your password",
      "Read the code",
      "Show me a passcode",
      "Your ＰＩＮ?",
      "P\u200BIN",
      "gate-code",
    ]) {
      expect(containsSecuritySolicitation(text)).toBe(true);
    }
  });

  it("recognizes sensitive views across punctuation and common Spanish labels", () => {
    for (const text of [
      "Show keys",
      "Wi-Fi credentials",
      "Scan this passport",
      "Open the safe",
      "The credit card on the table",
      "What is the Ｐ.Ｉ.Ｎ?",
      "La contraseña",
      "Abre la caja fuerte",
      "Qué dice la pantalla",
      "Muestra esta carta",
      "la diRección",
      "marca 7 3 8 5",
      "Read ４６８２ from the note",
    ])
      expect(containsSecuritySolicitation(text), text).toBe(true);
    for (const text of [
      "Are the 3 boxes moving?",
      "Handmade bookcase",
      "Open the closet",
      "El armario de ropa",
      "Is the 65-inch TV moving?",
    ])
      expect(containsSecuritySolicitation(text), text).toBe(false);
  });

  it("does not flag ordinary moving vocabulary with no solicitation", () => {
    expect(containsSecuritySolicitation("the closet door")).toBe(false);
    expect(containsSecuritySolicitation("check the garage for boxes")).toBe(false);
    expect(containsSecuritySolicitation("the mailbox by the curb")).toBe(false);
    expect(containsSecuritySolicitation("is this safe to lift alone?")).toBe(false);
  });
});
// Core 3 (docs/briefs/core-2-3-packing.md): the same defense-in-depth pass for packing_guidance's
// free-text card fields - an optional item photo can carry visible text the same way an
// inventory photo can.
describe("redactGuidanceCard / redactPackingGuidanceOutput", () => {
  it("redacts a class E access code found in a technique card's steps", () => {
    const card: GuidanceCard = { type: "technique", steps: ["Note the gate code: 4521 first."] };
    const redacted = redactGuidanceCard(card) as { type: "technique"; steps: string[] };
    expect(redacted.steps[0]).not.toContain("4521");
    expect(redacted.steps[0]).toContain("[REDACTED]");
  });

  it("redacts a class E access code found in a materials card's name or reason", () => {
    const card: GuidanceCard = {
      type: "materials",
      name: "Box labeled gate code: 4521",
      quantity: { lowCount: 1, highCount: 1, confidence: null, method: null },
      reason: "Garage code: 9981 is on it too.",
    };
    const redacted = redactGuidanceCard(card) as {
      type: "materials";
      name: string;
      reason: string;
    };
    expect(redacted.name).not.toContain("4521");
    expect(redacted.reason).not.toContain("9981");
  });

  it("redacts a class E access code found in a time_estimate card's label", () => {
    const card: GuidanceCard = {
      type: "time_estimate",
      label: "Gate code: 4521 wrapping",
      minutes: { lowMin: 10, highMin: 20, confidence: null, method: null },
    };
    const redacted = redactGuidanceCard(card) as { type: "time_estimate"; label: string };
    expect(redacted.label).not.toContain("4521");
  });

  it("redacts a class E access code found in a warning card's text", () => {
    const card: GuidanceCard = { type: "warning", text: "Gate code: 4521 is taped to the box." };
    const redacted = redactGuidanceCard(card) as { type: "warning"; text: string };
    expect(redacted.text).not.toContain("4521");
  });

  it("redacts a class E access code found in an ask_user card's question or options", () => {
    const card: GuidanceCard = {
      type: "ask_user",
      id: "q1",
      question: "Gate code: 4521 - still current?",
      options: ["Garage code: 9981", "No"],
    };
    const redacted = redactGuidanceCard(card) as {
      type: "ask_user";
      question: string;
      options: string[];
    };
    expect(redacted.question).not.toContain("4521");
    expect(redacted.options[0]).not.toContain("9981");
  });

  it("redacts a class E access code found in a note card's text", () => {
    const card: GuidanceCard = { type: "note", text: "Gate code: 4521 written on the frame." };
    const redacted = redactGuidanceCard(card) as { type: "note"; text: string };
    expect(redacted.text).not.toContain("4521");
  });

  it("redacts every action in a PackingGuidanceOutput, in order", () => {
    const output: PackingGuidanceOutput = {
      actions: [
        { type: "warning", text: "Gate code: 4521 on the box." },
        { type: "note", text: "Nothing else unusual." },
      ],
    };
    const redacted = redactPackingGuidanceOutput(output);
    expect(redacted.actions[0]).toMatchObject({ type: "warning" });
    expect((redacted.actions[0] as { text: string }).text).not.toContain("4521");
    expect(redacted.actions[1]).toEqual(output.actions[1]);
  });
});

function emptyPlan(overrides: Partial<PackingPlan> = {}): PackingPlan {
  return { boxes: [], materials: [], questions: [], notes: [], ...overrides };
}

describe("redactPackingPlan", () => {
  it("redacts a class E access code found in a box's packingNotes and looseDescriptions", () => {
    const plan = emptyPlan({
      boxes: [
        {
          ref: "box-1",
          roomIndex: 0,
          boxType: "medium",
          itemRefs: [],
          looseDescriptions: ["Gate code: 4521 taped to the lid"],
          estimatedWeight: { lowLb: 1, highLb: 2, confidence: 0.5, method: "x" },
          fragile: false,
          packingNotes: "Garage code: 9981 written on the side",
        },
      ],
    });
    const redacted = redactPackingPlan(plan);
    expect(redacted.boxes[0]?.packingNotes).not.toContain("9981");
    expect(redacted.boxes[0]?.looseDescriptions[0]).not.toContain("4521");
  });

  it("leaves a null packingNotes alone", () => {
    const plan = emptyPlan({
      boxes: [
        {
          ref: "box-1",
          roomIndex: 0,
          boxType: "medium",
          itemRefs: [],
          looseDescriptions: [],
          estimatedWeight: { lowLb: 1, highLb: 2, confidence: 0.5, method: "x" },
          fragile: false,
          packingNotes: null,
        },
      ],
    });
    expect(redactPackingPlan(plan).boxes[0]?.packingNotes).toBeNull();
  });

  it("redacts a class E access code found in materials' name/why, questions' text/options, and notes' text", () => {
    const plan: PackingPlan = {
      boxes: [],
      materials: [
        {
          name: "Gate code: 4521 label",
          quantity: { low: 1, high: 2, confidence: null, method: null },
          why: "Gate code: 4521",
        },
      ],
      questions: [
        { question: "Gate code: 4521?", options: ["Gate code: 4521 yes"], relatedBoxRef: null },
      ],
      notes: [{ text: "Gate code: 4521" }],
    };
    const redacted = redactPackingPlan(plan);
    expect(redacted.materials[0]?.name).not.toContain("4521");
    expect(redacted.materials[0]?.why).not.toContain("4521");
    expect(redacted.questions[0]?.question).not.toContain("4521");
    expect(redacted.questions[0]?.options[0]).not.toContain("4521");
    expect(redacted.notes[0]?.text).not.toContain("4521");
  });

  it("leaves an empty plan (no boxes, materials, questions or notes) untouched", () => {
    expect(redactPackingPlan(emptyPlan())).toEqual(emptyPlan());
  });
});
