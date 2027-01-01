/**
 * The date verifier (docs/architecture/ai-layer.md, "Structured outputs and verification":
 * "dates (pickup before delivery, windows ordered)"). Dates are `YYYY-MM-DD` strings
 * (schemas/README.md rule 7), which compare correctly with plain string comparison.
 */
import type { DateCheck, QuoteExtraction } from "@homer/contracts";

function windowOrdered(label: string, earliestOn: string, latestOn: string): DateCheck {
  const passed = earliestOn <= latestOn;
  return {
    description: `${label} is ordered (earliest <= latest)`,
    passed,
    reason: passed ? null : `${label} earliest (${earliestOn}) is after latest (${latestOn})`,
  };
}

/** Checks each window present is internally ordered, and that pickup ends no later than
 * delivery begins when both windows are present. Skips whichever checks a null window makes
 * inapplicable - a quote missing one or both windows is not a date-consistency failure. */
export function checkDates(output: QuoteExtraction): DateCheck[] {
  const checks: DateCheck[] = [];

  if (output.pickupWindow) {
    checks.push(
      windowOrdered(
        "pickup window",
        output.pickupWindow.value.earliestOn,
        output.pickupWindow.value.latestOn,
      ),
    );
  }
  if (output.deliveryWindow) {
    checks.push(
      windowOrdered(
        "delivery window",
        output.deliveryWindow.value.earliestOn,
        output.deliveryWindow.value.latestOn,
      ),
    );
  }
  if (output.pickupWindow && output.deliveryWindow) {
    const pickupLatest = output.pickupWindow.value.latestOn;
    const deliveryEarliest = output.deliveryWindow.value.earliestOn;
    const passed = pickupLatest <= deliveryEarliest;
    checks.push({
      description: "pickup window ends no later than delivery window begins",
      passed,
      reason: passed
        ? null
        : `pickup latest (${pickupLatest}) is after delivery earliest (${deliveryEarliest})`,
    });
  }

  return checks;
}
