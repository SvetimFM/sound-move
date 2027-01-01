/**
 * The arithmetic verifier (docs/architecture/ai-layer.md, "Structured outputs and verification":
 * "arithmetic (line items sum to the total)").
 */
import type { ArithmeticCheck, QuoteExtraction } from "@homer/contracts";
import { compact, supportedMoney } from "./quote-numbers";

// Limit the work per extraction. Even the sum of all possible magnitudes is
// far below Number.MAX_SAFE_INTEGER, and within the iPhone's Int range.
export const maximumLines = 500;
export function supportedBreakdown(output: QuoteExtraction): boolean {
  if (
    (output.total && !supportedMoney(output.total.value)) ||
    output.lineItems.length > maximumLines
  )
    return false;
  const seen = new Set<string>();
  for (const line of output.lineItems) {
    if (!supportedMoney(line.amount, true)) return false;
    if (!line.span) continue;
    const identity = compact(line.span.quote).toLowerCase();
    if (!/[0-9]/.test(identity)) continue;
    if (seen.has(identity)) return false;
    seen.add(identity);
  }
  return true;
}

/** Flat cents tolerance for line-items-vs-total: absorbs small rounding differences (for
 * example a per-cubic-foot rate that doesn't divide evenly) without masking a wrong total. */
export const ARITHMETIC_TOLERANCE_CENTS = 100;

/**
 * Checks the line items sum to the stated total, within ARITHMETIC_TOLERANCE_CENTS. Returns no
 * checks when there is nothing to compare: no total stated, or no line-item breakdown given
 * (docs/briefs/phase-1b-gateway-quote-extraction.md names "missing or ambiguous fees" as a
 * corpus case this needs to tolerate rather than flag as a mismatch).
 */
export function checkArithmetic(output: QuoteExtraction): ArithmeticCheck[] {
  if (output.total === null || output.lineItems.length === 0 || !supportedBreakdown(output)) {
    return [];
  }

  const expectedCents = output.lineItems.reduce((sum, item) => sum + item.amount.amountCents, 0);
  const actualCents = output.total.value.amountCents;
  const passed = Math.abs(expectedCents - actualCents) <= ARITHMETIC_TOLERANCE_CENTS;

  return [
    {
      description: "line items vs total",
      expectedCents,
      actualCents,
      toleranceCents: ARITHMETIC_TOLERANCE_CENTS,
      passed,
    },
  ];
}
