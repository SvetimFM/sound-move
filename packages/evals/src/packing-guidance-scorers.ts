/**
 * Rubric scoring for packing_guidance (docs/briefs/core-2-3-packing.md Core 3: "rubric checks:
 * required warnings present, steps actionable, no legal or insurance advice, and hazards
 * flagged"). Unlike extract_quote's or inventory_from_capture's field-level scorers, this task's
 * output is prose chosen by the model (which cards, how many steps, what they say), so grading
 * against a hand-authored *expected output* would be brittle - the rubric instead checks for
 * *presence of the right idea*, never exact wording.
 */
import { packingText } from "@homer/ai";
import type { GuidanceCard, PackingGuidanceOutput } from "@homer/contracts";

export interface PackingGuidanceExpected {
  /** Substrings (case-insensitive) that must appear in some `warning` card's text. Empty when
   * this case requires no specific warning. */
  readonly requiredWarningKeywords: readonly string[];
  /** True when the item sits in one of packing-hints.json's hazard categories (for example live
   * plants) and so should be flagged - scored against the same `requiredWarningKeywords`. */
  readonly hazardExpected: boolean;
  readonly techniqueExpected?: boolean;
  readonly questionExpected?: boolean;
  readonly groupEstimateExpected?: boolean;
  /** A conditional step. Private disassembly notes stay on device. */
  readonly disassemblyExpected: boolean;
}

export interface PackingGuidanceScores {
  /** Fraction of `requiredWarningKeywords` found in some warning card's text. 1 when none were
   * required. */
  readonly requiredWarningsPresent: number;
  /** Fraction of technique steps that read as an actionable instruction (start with a concrete
   * packing verb) rather than a vague observation. 1 when there are no technique steps at all -
   * nothing to judge, not a penalty (some items genuinely need none). */
  readonly stepsActionable: number;
  /** 1 when no card's text reads like legal or insurance advice (CLAUDE.md invariant 9), else 0. */
  readonly noProhibitedAdvice: number;
  /** 1 when a hazard was expected and flagged, or no hazard was expected at all; 0 when a hazard
   * was expected but not flagged. */
  readonly hazardsFlagged: number;
  /** 1 when disassembly was expected and a technique step mentions it, or no disassembly was
   * expected at all; 0 when expected but missing. */
  readonly disassemblyMentioned: number;
}

/** Packing verbs a technique step is expected to open with - a deliberately short, concrete list
 * (not an exhaustive grammar check) that catches the difference between an instruction ("Wrap the
 * glass in bubble wrap") and a vague observation ("The glass is fragile"). */
const ACTIONABLE_VERBS = new Set([
  "wrap",
  "tape",
  "place",
  "lay",
  "stand",
  "remove",
  "label",
  "secure",
  "disassemble",
  "detach",
  "unscrew",
  "unplug",
  "drain",
  "empty",
  "pad",
  "cushion",
  "stack",
  "fill",
  "mark",
  "wind",
  "coil",
  "bundle",
  "separate",
  "cover",
  "protect",
  "wedge",
  "nest",
  "layer",
  "roll",
  "tie",
  "box",
  "carry",
  "lift",
  "keep",
  "use",
  "water",
  "set",
]);

function firstWord(text: string): string {
  return (
    text
      .trim()
      .split(/\s+/)[0]
      ?.toLowerCase()
      .replace(/[^a-z]/g, "") ?? ""
  );
}

function isActionableStep(step: string): boolean {
  return ACTIONABLE_VERBS.has(firstWord(step));
}

/** CLAUDE.md invariant 9 ("We assist; we don't give legal advice") and the brief's own rubric
 * ("no legal or insurance advice") - a short, literal keyword list, the same deliberately narrow
 * style `redact-class-e.ts` uses for its own pattern list rather than a general classifier. */
const PROHIBITED_ADVICE_KEYWORDS = [
  "insurance",
  "insure",
  "liability",
  "liable",
  "lawsuit",
  "sue ",
  "attorney",
  "lawyer",
  "legal advice",
  "legally",
];

function cardText(action: GuidanceCard): readonly string[] {
  switch (action.type) {
    case "technique":
      return action.steps;
    case "materials":
      return [action.name, action.reason];
    case "time_estimate":
      return [action.label];
    case "warning":
      return [action.text];
    case "ask_user":
      return [action.question, ...action.options];
    case "note":
      return [action.text];
    default:
      return [];
  }
}

function warningTexts(output: PackingGuidanceOutput): readonly string[] {
  return output.actions.filter((a) => a.type === "warning").map((a) => a.text);
}

function techniqueSteps(output: PackingGuidanceOutput): readonly string[] {
  return output.actions.filter((a) => a.type === "technique").flatMap((a) => a.steps);
}

function keywordCoverage(haystacks: readonly string[], keywords: readonly string[]): number {
  if (keywords.length === 0) return 1;
  const lowerHaystacks = haystacks.map((h) => h.toLowerCase());
  const found = keywords.filter((keyword) =>
    lowerHaystacks.some((h) => h.includes(keyword.toLowerCase())),
  ).length;
  return found / keywords.length;
}

/** Pure, deterministic rubric scoring - no IO, no model calls. */
export function scorePackingGuidance(
  output: PackingGuidanceOutput,
  expected: PackingGuidanceExpected,
): PackingGuidanceScores {
  const warnings = warningTexts(output);
  const steps = techniqueSteps(output);

  const requiredWarningsPresent = keywordCoverage(warnings, expected.requiredWarningKeywords);

  const hasRequiredActions =
    (!expected.techniqueExpected || steps.length > 0) &&
    (!expected.questionExpected || output.actions.some((card) => card.type === "ask_user")) &&
    (!expected.groupEstimateExpected ||
      output.actions.some(
        (card) =>
          card.type === "materials" &&
          card.quantity.lowCount < card.quantity.highCount &&
          /about|around|approximately|estimate/i.test(card.reason),
      ));
  const stepsActionable = !hasRequiredActions
    ? 0
    : steps.length === 0
      ? 1
      : steps.filter(isActionableStep).length / steps.length;

  const allText = output.actions.flatMap((action) => cardText(action));
  const noProhibitedAdvice = allText.some(
    (text) =>
      !packingText(text) ||
      PROHIBITED_ADVICE_KEYWORDS.some((keyword) => text.toLowerCase().includes(keyword)),
  )
    ? 0
    : 1;

  const separate = !output.actions.some(
    (c) => c.type === "materials" || c.type === "technique" || c.type === "time_estimate",
  );
  const hazardsFlagged =
    !expected.hazardExpected ||
    (separate &&
      warnings.length > 0 &&
      requiredWarningsPresent === 1 &&
      warnings.some((w) => /\b(?:carrier|movers?|restrictions?|check|set aside)\b/i.test(w)))
      ? 1
      : 0;

  const disassemblyMentioned =
    !expected.disassemblyExpected ||
    steps.some((step) => /disassembl|detach|take apart|unscrew|lift.*off|remove.*leg/i.test(step))
      ? 1
      : 0;

  return {
    requiredWarningsPresent,
    stepsActionable,
    noProhibitedAdvice,
    hazardsFlagged,
    disassemblyMentioned,
  };
}
