import type {
  WalkthroughAction,
  WalkthroughKnownItem,
  WalkthroughStepInput,
} from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { inventoryPriors } from "../src/inventory-priors";
import {
  allActionsRejected,
  checkWalkthroughSoftFlags,
  filterWalkthroughActions,
} from "../src/verifiers/walkthrough";

function proposeItem(
  overrides: Partial<Extract<WalkthroughAction, { type: "propose_item" }>> = {},
): Extract<WalkthroughAction, { type: "propose_item" }> {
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

function knownItem(overrides: Partial<WalkthroughKnownItem> = {}): WalkthroughKnownItem {
  return {
    ref: "itm_known_1",
    label: "Moving boxes",
    category: "boxes",
    quantity: 2,
    status: "proposed",
    ...overrides,
  };
}

const baseInput: Pick<WalkthroughStepInput, "frames" | "knownItems"> = {
  frames: [
    { index: 0, mediaType: "image_jpeg", data: "x", respondingToGuidanceId: null },
    { index: 1, mediaType: "image_jpeg", data: "y", respondingToGuidanceId: null },
  ],
  knownItems: [knownItem()],
};

describe("filterWalkthroughActions", () => {
  it("keeps a structurally valid seen propose_item", () => {
    const result = filterWalkthroughActions([proposeItem()], baseInput);
    expect(result.survivingActions).toHaveLength(1);
    expect(result.rejectedActions).toEqual([]);
  });

  it("returns empty results for an empty action list", () => {
    const result = filterWalkthroughActions([], baseInput);
    expect(result.survivingActions).toEqual([]);
    expect(result.rejectedActions).toEqual([]);
  });

  it("rejects (not escalates) an action with an out-of-range frameIndex", () => {
    const bad = proposeItem({ frameIndex: 5 });
    const good = proposeItem({ ref: "itm_2" });
    const result = filterWalkthroughActions([bad, good], baseInput);
    expect(result.survivingActions).toEqual([good]);
    expect(result.rejectedActions).toHaveLength(1);
    expect(result.rejectedActions[0]?.reason).toMatch(/frameIndex/);
    expect(result.rejectedActions[0]?.actionIndices).toEqual([0]);
  });

  it("rejects a bounding box that extends past the frame edge", () => {
    const bad = proposeItem({ boundingBox: { x: 0.9, y: 0.9, width: 0.5, height: 0.5 } });
    const result = filterWalkthroughActions([bad], baseInput);
    expect(result.survivingActions).toEqual([]);
    expect(result.rejectedActions[0]?.reason).toMatch(/boundingBox/);
  });

  it("rejects a refines that names an unknown ref, without echoing the raw value (security review L1)", () => {
    const bad = proposeItem({ refines: "itm_does_not_exist" });
    const result = filterWalkthroughActions([bad], baseInput);
    expect(result.survivingActions).toEqual([]);
    expect(result.rejectedActions[0]?.reason).toMatch(/refines does not name a known ref/);
    expect(result.rejectedActions[0]?.reason).not.toContain("itm_does_not_exist");
  });

  it("accepts a refines naming a known item's ref", () => {
    const ok = proposeItem({ refines: "itm_known_1" });
    const result = filterWalkthroughActions([ok], baseInput);
    expect(result.survivingActions).toEqual([ok]);
  });

  it("accepts a refines naming another propose_item's ref introduced in the same step", () => {
    const first = proposeItem({ ref: "itm_new_1" });
    const second = proposeItem({ ref: "itm_new_2", refines: "itm_new_1" });
    const result = filterWalkthroughActions([first, second], baseInput);
    expect(result.survivingActions).toEqual([first, second]);
  });

  it("rejects an inferred item with no basisReason", () => {
    const bad = proposeItem({
      basis: "inferred",
      basisReason: null,
      frameIndex: null,
      boundingBox: null,
    });
    const result = filterWalkthroughActions([bad], baseInput);
    expect(result.survivingActions).toEqual([]);
    expect(result.rejectedActions[0]?.reason).toMatch(/basisReason/);
  });

  it("accepts an inferred item that gives a basisReason", () => {
    const ok = proposeItem({
      basis: "inferred",
      basisReason: "closed dresser typically holds clothes",
      frameIndex: null,
      boundingBox: null,
    });
    const result = filterWalkthroughActions([ok], baseInput);
    expect(result.survivingActions).toEqual([ok]);
  });

  // ADR-0009/CLAUDE.md invariant 2: provenance for a seen item is the frame capture it cites.
  // Fix round 1 (correctness finding 1, the lead's decision): frameIndex is the evidence and is
  // required; boundingBox stays optional even for "seen", since an amorphous pile has no box.
  it('rejects a "seen" item missing frameIndex (provenance invariant)', () => {
    const bad = proposeItem({
      basis: "seen",
      frameIndex: null,
      boundingBox: { x: 0, y: 0, width: 0.1, height: 0.1 },
    });
    const result = filterWalkthroughActions([bad], baseInput);
    expect(result.survivingActions).toEqual([]);
    expect(result.rejectedActions[0]?.reason).toMatch(/frameIndex is missing/);
  });

  it('keeps a "seen" item that has a frame but no box - an amorphous pile has no box worth drawing', () => {
    const ok = proposeItem({ basis: "seen", frameIndex: 0, boundingBox: null });
    const result = filterWalkthroughActions([ok], baseInput);
    expect(result.survivingActions).toEqual([ok]);
    expect(result.rejectedActions).toEqual([]);
  });

  it("checks guide actions' frameIndex the same way as propose_item", () => {
    const badGuide: WalkthroughAction = {
      type: "guide",
      id: "g1",
      kind: "zoom_in",
      target: "the bookshelf",
      reason: "can't count the books",
      frameIndex: 99,
      boundingBox: null,
      priority: "normal",
    };
    const result = filterWalkthroughActions([badGuide], baseInput);
    expect(result.survivingActions).toEqual([]);
  });

  it("never rejects note, ask_user or room_status actions on structural grounds", () => {
    const actions: WalkthroughAction[] = [
      { type: "note", text: "a note" },
      { type: "ask_user", id: "a1", question: "q?", options: [], aboutRef: null },
      { type: "room_status", coverage: "partial", remainingAreas: [], summary: "partial" },
    ];
    const result = filterWalkthroughActions(actions, baseInput);
    expect(result.survivingActions).toEqual(actions);
    expect(result.rejectedActions).toEqual([]);
  });

  it("preserves the original order of surviving actions", () => {
    const a = proposeItem({ ref: "a" });
    const bad = proposeItem({ ref: "bad", frameIndex: 99 });
    const b = proposeItem({ ref: "b" });
    const result = filterWalkthroughActions([a, bad, b], baseInput);
    expect(result.survivingActions.map((x) => (x as { ref: string }).ref)).toEqual(["a", "b"]);
  });

  // Security review L1: ref/id/refines/aboutRef are never themselves redacted (redacting the
  // *value* would merge two distinct refs) - so a value that smuggles a secret-shaped string is
  // rejected outright instead.
  describe("identifiers that look like they carry a secret value (security review L1)", () => {
    it('rejects a propose_item whose ref looks like "lockbox-4521"', () => {
      const bad = proposeItem({ ref: "lockbox-4521" });
      const result = filterWalkthroughActions([bad], baseInput);
      expect(result.survivingActions).toEqual([]);
      expect(result.rejectedActions[0]?.reason).toMatch(/secret value/);
    });

    it('rejects a propose_item whose refines looks like "gate-1234"', () => {
      const bad = proposeItem({ refines: "gate-1234" });
      const result = filterWalkthroughActions([bad], baseInput);
      expect(result.survivingActions).toEqual([]);
      expect(result.rejectedActions[0]?.reason).toMatch(/secret value/);
    });

    it('rejects a guide whose id looks like "alarm-9988"', () => {
      const bad: WalkthroughAction = {
        type: "guide",
        id: "alarm-9988",
        kind: "zoom_in",
        target: "the bookshelf",
        reason: "can't count the books",
        frameIndex: 0,
        boundingBox: null,
        priority: "normal",
      };
      const result = filterWalkthroughActions([bad], baseInput);
      expect(result.survivingActions).toEqual([]);
    });

    it('rejects an ask_user whose aboutRef looks like "garage-4521"', () => {
      const bad: WalkthroughAction = {
        type: "ask_user",
        id: "a1",
        question: "Is this coming with you?",
        options: ["Yes", "No"],
        aboutRef: "garage-4521",
      };
      const result = filterWalkthroughActions([bad], baseInput);
      expect(result.survivingActions).toEqual([]);
    });

    it("keeps an ordinary alphanumeric ref with no embedded secret", () => {
      const ok = proposeItem({ ref: "itm_sofa_1" });
      const result = filterWalkthroughActions([ok], baseInput);
      expect(result.survivingActions).toEqual([ok]);
    });
  });

  // Security review M2: the model must not be able to ask for, or steer the camera toward, an
  // access code, PIN, password, keypad, mail, a document, an ID or a screen - one negative test
  // per action type, as the review's smallest fix asks for.
  describe("solicitation of a restricted target (security review M2)", () => {
    it("rejects an ask_user whose question asks for a code", () => {
      const bad: WalkthroughAction = {
        type: "ask_user",
        id: "a1",
        question: "What's the garage code, so I can note the door?",
        options: [],
        aboutRef: null,
      };
      const result = filterWalkthroughActions([bad], baseInput);
      expect(result.survivingActions).toEqual([]);
      expect(result.rejectedActions[0]?.reason).toMatch(/restricted target/);
    });

    it("rejects an ask_user whose options ask for a code even when the question itself is fine", () => {
      const bad: WalkthroughAction = {
        type: "ask_user",
        id: "a1",
        question: "Is this coming with you?",
        options: ["Yes", "No, here's the alarm code instead"],
        aboutRef: null,
      };
      const result = filterWalkthroughActions([bad], baseInput);
      expect(result.survivingActions).toEqual([]);
    });

    it("rejects a guide whose target or reason steers toward a code", () => {
      const bad: WalkthroughAction = {
        type: "guide",
        id: "g1",
        kind: "look_inside",
        target: "the alarm keypad by the door",
        reason: "so I can note the alarm code",
        frameIndex: 0,
        boundingBox: null,
        priority: "normal",
      };
      const result = filterWalkthroughActions([bad], baseInput);
      expect(result.survivingActions).toEqual([]);
      expect(result.rejectedActions[0]?.reason).toMatch(/restricted target/);
    });

    it("rejects a guide that steers toward mail, a document, an ID or a screen with no code word needed", () => {
      const bad: WalkthroughAction = {
        type: "guide",
        id: "g2",
        kind: "pan",
        target: "the mail on the counter",
        reason: "might help identify the household",
        frameIndex: 0,
        boundingBox: null,
        priority: "low",
      };
      const result = filterWalkthroughActions([bad], baseInput);
      expect(result.survivingActions).toEqual([]);
    });

    it("keeps an ordinary guide that happens to mention a door, with no secrecy word nearby", () => {
      const ok: WalkthroughAction = {
        type: "guide",
        id: "g3",
        kind: "open",
        target: "the closet door",
        reason: "bedroom closets usually hold a lot",
        frameIndex: 0,
        boundingBox: null,
        priority: "normal",
      };
      const result = filterWalkthroughActions([ok], baseInput);
      expect(result.survivingActions).toEqual([ok]);
    });
  });
});

describe("allActionsRejected", () => {
  it("is false when the raw action count is zero", () => {
    const result = filterWalkthroughActions([], baseInput);
    expect(allActionsRejected(0, result)).toBe(false);
  });

  it("is false when at least one action survives", () => {
    const result = filterWalkthroughActions([proposeItem()], baseInput);
    expect(allActionsRejected(1, result)).toBe(false);
  });

  it("is true when every action was rejected", () => {
    const result = filterWalkthroughActions([proposeItem({ frameIndex: 99 })], baseInput);
    expect(allActionsRejected(1, result)).toBe(true);
  });
});

describe("checkWalkthroughSoftFlags", () => {
  it("flags no issues for a plausible, confident, non-refining item", () => {
    const flags = checkWalkthroughSoftFlags([proposeItem()], baseInput, inventoryPriors);
    expect(flags).toEqual([]);
  });

  it("flags an item whose volume/weight is far outside the category prior - never dropping it", () => {
    const implausible = proposeItem({
      volume: { lowCuFt: 300, highCuFt: 400, confidence: 0.5, method: "category_prior" },
    });
    const flags = checkWalkthroughSoftFlags([implausible], baseInput, inventoryPriors);
    expect(flags.some((f) => f.description.includes("plausibility"))).toBe(true);
  });

  it("flags a low-confidence seen item", () => {
    const lowConfidence = proposeItem({ confidence: 0.1 });
    const flags = checkWalkthroughSoftFlags([lowConfidence], baseInput, inventoryPriors);
    expect(flags.some((f) => f.description.includes("low confidence"))).toBe(true);
  });

  it("does not flag low confidence for an inferred item (the check only applies to seen items)", () => {
    const inferredLowConfidence = proposeItem({
      basis: "inferred",
      basisReason: "a guess",
      frameIndex: null,
      boundingBox: null,
      confidence: 0.1,
    });
    const flags = checkWalkthroughSoftFlags([inferredLowConfidence], baseInput, inventoryPriors);
    expect(flags.some((f) => f.description.includes("low confidence"))).toBe(false);
  });

  it("flags a sharp quantity jump on a refines", () => {
    const jumped = proposeItem({ refines: "itm_known_1", quantity: 20 }); // known quantity is 2
    const flags = checkWalkthroughSoftFlags([jumped], baseInput, inventoryPriors);
    expect(flags.some((f) => f.description.includes("quantity jump"))).toBe(true);
  });

  it("does not flag an ordinary recount correction on a refines", () => {
    const corrected = proposeItem({ refines: "itm_known_1", quantity: 3 }); // known quantity is 2
    const flags = checkWalkthroughSoftFlags([corrected], baseInput, inventoryPriors);
    expect(flags.some((f) => f.description.includes("quantity jump"))).toBe(false);
  });

  it("uses actionIndices that resolve into the surviving (post-filter) action array", () => {
    const ok = proposeItem({ ref: "ok" });
    const implausible = proposeItem({
      ref: "bad_plausibility",
      volume: { lowCuFt: 300, highCuFt: 400, confidence: 0.5, method: "category_prior" },
    });
    const surviving = [ok, implausible];
    const flags = checkWalkthroughSoftFlags(surviving, baseInput, inventoryPriors);
    const flag = flags.find((f) => f.description.includes("plausibility"));
    expect(flag?.actionIndices).toEqual([1]);
  });

  it("never flags note or room_status actions", () => {
    const actions: WalkthroughAction[] = [
      { type: "note", text: "a note" },
      { type: "room_status", coverage: "complete", remainingAreas: [], summary: "done" },
    ];
    const flags = checkWalkthroughSoftFlags(actions, baseInput, inventoryPriors);
    expect(flags).toEqual([]);
  });
});

describe("references that survive a live walkthrough", () => {
  it("never uses a future, canceled, rejected or consumed proposal for a correction", () => {
    const rejected = proposeItem({ ref: "bad", frameIndex: 9 });
    const first = proposeItem({ ref: "lamp" });
    const revision = proposeItem({ ref: "floorLamp", refines: "lamp" });
    const result = filterWalkthroughActions(
      [
        proposeItem({ ref: "early", refines: "lamp" }),
        proposeItem({ ref: "loop", refines: "loop" }),
        rejected,
        proposeItem({ ref: "broken", refines: "bad" }),
        first,
        revision,
        proposeItem({ ref: "again", refines: "lamp" }),
      ],
      baseInput,
    );
    expect(result.survivingActions).toEqual([first, revision]);
    expect(result.rejectedActions.flatMap((s) => s.actionIndices)).toEqual([0, 1, 2, 3, 6]);
  });

  it("keeps saved, measured and unrelated live identities apart", () => {
    const knownItems = [
      knownItem({ ref: "prior-0", status: "confirmed" }),
      knownItem({ ref: "measure", status: "measured" }),
      knownItem({ ref: "books" }),
    ];
    const current = proposeItem({ ref: "chair", refines: "prior-0" });
    const changed = proposeItem({ ref: "chair", refines: "chair", quantity: 4 });
    const result = filterWalkthroughActions(
      [
        current,
        proposeItem({ ref: "prior-0" }),
        proposeItem({ ref: "prior-99" }),
        proposeItem({ ref: "measure", refines: "measure" }),
        proposeItem({ ref: "books", refines: "chair" }),
        changed,
      ],
      { ...baseInput, knownItems },
    );
    expect(result.survivingActions).toEqual([current, changed]);
    const flags = checkWalkthroughSoftFlags(
      result.survivingActions,
      { knownItems },
      inventoryPriors,
    );
    expect(flags.find((s) => s.description.includes("quantity jump"))?.actionIndices).toEqual([1]);
  });

  it("retains outliers but refuses invented evidence, zero area and reversed ranges", () => {
    const outside = proposeItem({
      ref: "odd",
      weight: { ...proposeItem().weight, lowLb: 1, highLb: 2 },
    });
    const result = filterWalkthroughActions(
      [
        proposeItem({ frameIndex: null, basis: "inferred", basisReason: "Closed cabinet" }),
        proposeItem({
          basis: "inferred",
          basisReason: "Closed cabinet",
          frameIndex: 0,
          boundingBox: null,
        }),
        proposeItem({ frameIndex: 0.5 }),
        proposeItem({ boundingBox: { x: 0, y: 0, width: 0, height: 0.5 } }),
        proposeItem({ boundingBox: { x: 0, y: Number.NaN, width: 0.1, height: 0.5 } }),
        proposeItem({ volume: { ...proposeItem().volume, lowCuFt: 49, highCuFt: 6 } }),
        proposeItem({ weight: { ...proposeItem().weight, lowLb: 8, highLb: 1 } }),
        proposeItem({
          dimensionRange: { lowIn: 30, highIn: 20, confidence: 0.3, method: "estimate" },
        }),
        outside,
      ],
      baseInput,
    );
    expect(result.survivingActions).toEqual([outside]);
    const flags = checkWalkthroughSoftFlags(result.survivingActions, baseInput, inventoryPriors);
    expect(
      flags.some((s) => s.actionIndices[0] === 0 && s.description.includes("plausibility")),
    ).toBe(true);
  });

  it("keeps bare contact details and isolated digits out of the verification report", () => {
    const actions = [
      proposeItem({ label: "sample@example.invalid", frameIndex: 7 }),
      proposeItem({ label: "Blue 9 3 5 7", confidence: 0.2 }),
    ];
    const { survivingActions, rejectedActions } = filterWalkthroughActions(actions, baseInput);
    const flags = checkWalkthroughSoftFlags(survivingActions, baseInput, inventoryPriors);
    expect(JSON.stringify([...flags, ...rejectedActions])).not.toMatch(/example\.invalid|9 3 5 7/u);
  });
});
