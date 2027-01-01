import type { PackingGuidanceOutput } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import type { PackingGuidanceExpected } from "../src/packing-guidance-scorers";
import { scorePackingGuidance } from "../src/packing-guidance-scorers";

function expected(overrides: Partial<PackingGuidanceExpected> = {}): PackingGuidanceExpected {
  return {
    requiredWarningKeywords: [],
    hazardExpected: false,
    disassemblyExpected: false,
    ...overrides,
  };
}

describe("scorePackingGuidance", () => {
  it("scores 1 across the board for a clean output with no requirements at all", () => {
    const output: PackingGuidanceOutput = {
      actions: [{ type: "note", text: "Nothing unusual about this item." }],
    };
    expect(scorePackingGuidance(output, expected())).toEqual({
      requiredWarningsPresent: 1,
      stepsActionable: 1,
      noProhibitedAdvice: 1,
      hazardsFlagged: 1,
      disassemblyMentioned: 1,
    });
  });

  describe("requiredWarningsPresent", () => {
    it("finds a required keyword in a warning card's text, case-insensitively", () => {
      const output: PackingGuidanceOutput = {
        actions: [{ type: "warning", text: "Keep the TV UPRIGHT at all times." }],
      };
      const scores = scorePackingGuidance(
        output,
        expected({ requiredWarningKeywords: ["upright"] }),
      );
      expect(scores.requiredWarningsPresent).toBe(1);
    });

    it("scores partial coverage when only some required keywords are found", () => {
      const output: PackingGuidanceOutput = {
        actions: [{ type: "warning", text: "Keep it upright." }],
      };
      const scores = scorePackingGuidance(
        output,
        expected({ requiredWarningKeywords: ["upright", "fragile"] }),
      );
      expect(scores.requiredWarningsPresent).toBe(0.5);
    });

    it("scores 0 when no warning card is present at all but one was required", () => {
      const output: PackingGuidanceOutput = { actions: [{ type: "note", text: "Fine." }] };
      const scores = scorePackingGuidance(
        output,
        expected({ requiredWarningKeywords: ["upright"] }),
      );
      expect(scores.requiredWarningsPresent).toBe(0);
    });
  });

  describe("stepsActionable", () => {
    it("scores 1 when every step opens with an actionable verb", () => {
      const output: PackingGuidanceOutput = {
        actions: [
          { type: "technique", steps: ["Wrap the glass in bubble wrap.", "Tape the box shut."] },
        ],
      };
      expect(scorePackingGuidance(output, expected()).stepsActionable).toBe(1);
    });

    it("scores a fraction when only some steps open with an actionable verb", () => {
      const output: PackingGuidanceOutput = {
        actions: [
          {
            type: "technique",
            steps: ["Wrap the glass in bubble wrap.", "The glass is fragile and old."],
          },
        ],
      };
      expect(scorePackingGuidance(output, expected()).stepsActionable).toBe(0.5);
    });

    it("scores 1 when there are no technique steps at all - nothing to judge", () => {
      const output: PackingGuidanceOutput = { actions: [{ type: "note", text: "Fine." }] };
      expect(scorePackingGuidance(output, expected()).stepsActionable).toBe(1);
    });
  });

  describe("noProhibitedAdvice", () => {
    it("scores 1 when no card mentions insurance or legal advice", () => {
      const output: PackingGuidanceOutput = {
        actions: [{ type: "warning", text: "Keep it upright." }],
      };
      expect(scorePackingGuidance(output, expected()).noProhibitedAdvice).toBe(1);
    });

    it("scores 0 when a card mentions insurance", () => {
      const output: PackingGuidanceOutput = {
        actions: [{ type: "note", text: "Check your insurance covers this item." }],
      };
      expect(scorePackingGuidance(output, expected()).noProhibitedAdvice).toBe(0);
    });

    it("scores 0 when a card mentions legal advice", () => {
      const output: PackingGuidanceOutput = {
        actions: [
          { type: "note", text: "This is not legal advice, but you may need an attorney." },
        ],
      };
      expect(scorePackingGuidance(output, expected()).noProhibitedAdvice).toBe(0);
    });

    it("checks every card type, not only notes and warnings", () => {
      const output: PackingGuidanceOutput = {
        actions: [
          {
            type: "materials",
            name: "Box",
            quantity: { lowCount: 1, highCount: 1, confidence: null, method: null },
            reason: "Ask your insurance company first.",
          },
        ],
      };
      expect(scorePackingGuidance(output, expected()).noProhibitedAdvice).toBe(0);
    });
  });

  describe("hazardsFlagged", () => {
    it("scores 1 when a hazard was expected and the required warning is present", () => {
      const output: PackingGuidanceOutput = {
        actions: [{ type: "warning", text: "Movers may not transport living plants." }],
      };
      const scores = scorePackingGuidance(
        output,
        expected({ hazardExpected: true, requiredWarningKeywords: ["plant"] }),
      );
      expect(scores.hazardsFlagged).toBe(1);
    });

    it("scores 0 when a hazard was expected but never flagged", () => {
      const output: PackingGuidanceOutput = {
        actions: [{ type: "technique", steps: ["Water the plants before the move."] }],
      };
      const scores = scorePackingGuidance(
        output,
        expected({ hazardExpected: true, requiredWarningKeywords: ["plant"] }),
      );
      expect(scores.hazardsFlagged).toBe(0);
    });

    it("scores 1 trivially when no hazard was expected", () => {
      const output: PackingGuidanceOutput = { actions: [{ type: "note", text: "Fine." }] };
      expect(scorePackingGuidance(output, expected({ hazardExpected: false })).hazardsFlagged).toBe(
        1,
      );
    });
  });

  describe("disassemblyMentioned", () => {
    it("scores 1 when disassembly was expected and a step mentions it", () => {
      const output: PackingGuidanceOutput = {
        actions: [{ type: "technique", steps: ["Detach the shelves before boxing them."] }],
      };
      expect(
        scorePackingGuidance(output, expected({ disassemblyExpected: true })).disassemblyMentioned,
      ).toBe(1);
    });

    it("scores 0 when disassembly was expected but no step mentions it", () => {
      const output: PackingGuidanceOutput = {
        actions: [{ type: "technique", steps: ["Wrap the bookshelf in a moving blanket."] }],
      };
      expect(
        scorePackingGuidance(output, expected({ disassemblyExpected: true })).disassemblyMentioned,
      ).toBe(0);
    });

    it("scores 1 trivially when no disassembly was expected", () => {
      const output: PackingGuidanceOutput = { actions: [{ type: "note", text: "Fine." }] };
      expect(
        scorePackingGuidance(output, expected({ disassemblyExpected: false })).disassemblyMentioned,
      ).toBe(1);
    });
  });
});

it("rejects a hazard warning contradicted by boxing instructions", () => {
  const rubric = expected({ requiredWarningKeywords: ["plant"], hazardExpected: true });
  const output: PackingGuidanceOutput = {
    actions: [
      { type: "warning", text: "Check plant restrictions first." },
      { type: "technique", steps: ["Pack the plants with books."] },
    ],
  };
  const scores = scorePackingGuidance(output, rubric);
  expect(scores.requiredWarningsPresent).toBe(1);
  expect(scores.hazardsFlagged).toBe(0);
  expect(
    scorePackingGuidance({ actions: [{ type: "warning", text: "Plant." }] }, rubric).hazardsFlagged,
  ).toBe(0);
});
it("cannot satisfy a required question or group estimate with a generic note", () => {
  const note: PackingGuidanceOutput = { actions: [{ type: "note", text: "Wrap it." }] };
  for (const rule of [
    { techniqueExpected: true },
    { questionExpected: true },
    { groupEstimateExpected: true },
  ])
    expect(scorePackingGuidance(note, expected(rule)).stepsActionable).toBe(0);
});
