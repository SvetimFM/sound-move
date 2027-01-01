/**
 * Scorers for the Phase 1b tasks (docs/architecture/ai-layer.md, "Evals": "field precision and
 * recall, numeric tolerance, exact dates, span accuracy..., plus cost and latency").
 *
 * Deliberately not scored against the full QuoteExtraction/ClassifyDocumentOutput shape: a
 * hand-authored "expected" fixture in the full nested shape (spans and all) would mostly be
 * re-stating the corpus document, not stating what a grader should check. Each Expected type
 * here names only the fields worth grading per case; span accuracy is a different kind of
 * metric entirely (it checks the *output's own* citations against the document, not against an
 * expected answer) and is computed separately in extract-quote-eval.ts via `checkSpans`.
 */
import type {
  ClassifyDocumentOutput,
  DateWindow,
  DocumentKind,
  QuoteExtraction,
} from "@homer/contracts";
import type { Scorer } from "./types";

export interface ClassifyDocumentExpected {
  readonly kind: DocumentKind;
}

export const classifyDocumentScorer: Scorer<ClassifyDocumentOutput, ClassifyDocumentExpected> = (
  output,
  expected,
) => {
  if (output.kind === expected.kind) return { score: 1 };
  return { score: 0, notes: `expected "${expected.kind}", got "${output.kind}"` };
};

export interface ExtractQuoteExpected {
  readonly vendorRole: "carrier" | "broker" | "unknown";
  readonly quoteType: "binding" | "nonbinding" | "binding_not_to_exceed" | "hourly" | "unknown";
  readonly valuation: "released_value" | "full_value" | "other" | "unknown";
  /** Null when the case has no single stated total (for example a pure hourly quote). */
  readonly totalCents: number | null;
  readonly pickupEarliestOn: string | null;
  readonly deliveryEarliestOn: string | null;
  readonly pickupLatestOn: string | null;
  readonly deliveryLatestOn: string | null;
}

/** Absolute cents a scored total may differ from the expected total and still count as correct -
 * covers minor rounding in a synthetic fixture, not a real tolerance claim about any model. */
export const TOTAL_CENTS_SCORING_TOLERANCE = 500;

function moneyMatches(actualCents: number | null, expectedCents: number | null): boolean {
  if (expectedCents === null) return actualCents === null;
  if (actualCents === null) return false;
  return Math.abs(actualCents - expectedCents) <= TOTAL_CENTS_SCORING_TOLERANCE;
}

export const stops = ["pickup", "delivery"] as const;
export type Stop = (typeof stops)[number];

// Hand-labeled endpoints. The same-day convention is explicit in the task.
// Refuse half-labeled answers instead of grading against invented dates.
export function expectedWindow(expected: ExtractQuoteExpected, stop: Stop): DateWindow | null {
  const earliestOn = expected[`${stop}EarliestOn`];
  const latestOn = expected[`${stop}LatestOn`];
  if (earliestOn === null && latestOn === null) return null;
  if (!earliestOn || !latestOn || earliestOn > latestOn)
    throw new Error(`Incomplete ${stop} reference window`);
  return { earliestOn, latestOn, flexibility: earliestOn === latestOn ? "exact" : "flexible" };
}

export function matchesWindow(actual: DateWindow | null, expected: DateWindow | null) {
  if (!actual || !expected) return actual === expected;
  return (
    actual.earliestOn === expected.earliestOn &&
    actual.latestOn === expected.latestOn &&
    actual.flexibility === expected.flexibility
  );
}

const EXTRACT_QUOTE_FIELD_COUNT = 6;

/**
 * Field-level scoring over six fields chosen to cover every scorer kind the brief names:
 * vendorRole/quoteType/valuation are exact categorical match; totalCents is numeric-tolerance;
 * pickup and delivery each require both endpoints and the correct flexibility. Score is the fraction of those six
 * that matched (a null expected value matches only a null actual value, so "correctly reported
 * as not stated" counts as correct).
 */
export const extractQuoteFieldScorer: Scorer<QuoteExtraction, ExtractQuoteExpected> = (
  output,
  expected,
) => {
  const mismatches: string[] = [];
  let correct = 0;

  if (output.vendor.role.value === expected.vendorRole) correct += 1;
  else
    mismatches.push(
      `vendorRole: expected "${expected.vendorRole}", got "${output.vendor.role.value}"`,
    );

  if (output.quoteType.value === expected.quoteType) correct += 1;
  else
    mismatches.push(`quoteType: expected "${expected.quoteType}", got "${output.quoteType.value}"`);

  if (output.valuation.value === expected.valuation) correct += 1;
  else
    mismatches.push(`valuation: expected "${expected.valuation}", got "${output.valuation.value}"`);

  const actualTotalCents = output.total?.value.amountCents ?? null;
  if (
    output.total &&
    (output.total.value.currency !== "USD" ||
      !Number.isSafeInteger(actualTotalCents) ||
      output.total.value.amountCents < 0 ||
      output.total.value.amountCents > 999_999_999)
  ) {
    mismatches.push("totalCents requires a supported USD value");
  } else if (moneyMatches(actualTotalCents, expected.totalCents)) correct += 1;
  else mismatches.push(`totalCents: expected ${expected.totalCents}, got ${actualTotalCents}`);

  for (const stop of stops) {
    const actual = output[`${stop}Window`]?.value ?? null;
    const reference = expectedWindow(expected, stop);
    if (matchesWindow(actual, reference)) {
      correct++;
      continue;
    }
    const errors = [];
    if (actual?.earliestOn !== reference?.earliestOn) errors.push(`${stop}EarliestOn`);
    if (actual?.latestOn !== reference?.latestOn) errors.push(`${stop}LatestOn`);
    if (actual?.flexibility !== reference?.flexibility) errors.push(`${stop}Flexibility`);
    mismatches.push(`Recheck ${errors.join(", ")}`);
  }

  const score = correct / EXTRACT_QUOTE_FIELD_COUNT;
  return mismatches.length > 0 ? { score, notes: mismatches.join("; ") } : { score };
};
