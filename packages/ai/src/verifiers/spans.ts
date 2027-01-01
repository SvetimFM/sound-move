/**
 * The span verifier (docs/architecture/ai-layer.md, "Structured outputs and verification":
 * "verbatim span present in the source (whitespace-normalized)"). Produces one FactSpanCheck per
 * fact-bearing field in a QuoteExtraction, whether or not that fact carried a span at all.
 *
 * Security review H1 ("spans can't be gamed") and N2 (tightened further): a quote that is
 * technically present on the page is not enough to call a fact verified. Several further checks
 * apply before a span counts as verified:
 *  - the normalized quote must be a real, specific citation - at least 4 characters and
 *    containing a letter or digit, not an empty/whitespace-only or single-punctuation "quote"
 *    that would trivially match almost anywhere;
 *  - for a value-bearing fact (money, a plain number, a date, a USDOT/MC number or the vendor
 *    name), a normalized quote over 300 characters is unverified outright, win or lose on the
 *    value check below - a long enough quote (up to a whole page) would eventually contain almost
 *    any value by chance, which would make the value check itself gameable (schemas/ai/
 *    Span.schema.json's description carries this as guidance, not a schema `maxLength`, since a
 *    non-value-bearing citation - a service description, an inventory line - may legitimately be
 *    longer);
 *  - for money, number, date, identifier and vendor-name facts, the fact's own value must also
 *    appear inside the quote (packages/ai/src/verifiers/value-match.ts) - a quote can be genuine,
 *    verbatim text from the document and still support a *different* value than the one actually
 *    reported.
 */
import type { FactSpanCheck, QuoteExtraction, Span } from "@homer/contracts";
import { normalizeSpanText, splitPages, startsAtPageOne } from "../page-markers";
import { inventoryCitations } from "./inventory-citation";
import { numericCitations } from "./numeric-citation";
import { scheduleCitations } from "./schedule-citation";
import { supportsValuation } from "./valuation";
import type { CategoricalKeywordTable } from "./value-match";
import {
  quoteContainsAmountCents,
  quoteContainsExactDigits,
  quoteContainsNumber,
  quoteContainsText,
  quoteSupportsCategoricalValue,
} from "./value-match";

type ValueCheck =
  | { readonly kind: "money"; readonly amountCents: number }
  | { readonly kind: "number"; readonly value: number }
  | { readonly kind: "date"; readonly supported: boolean }
  | { readonly kind: "digits"; readonly value: string }
  | { readonly kind: "text"; readonly value: string }
  | {
      readonly kind: "categorical";
      readonly value: string;
      readonly table: CategoricalKeywordTable;
    }
  | { readonly kind: "neverVerified" };

/**
 * Fix round 1 item A1: `quoteType`'s keyword table, with negation guards so the substring
 * "binding" inside "non-binding"/"nonbinding"/"not binding" never supports the `binding` value
 * itself. `hourly` and `unknown` are deliberately not full prose matches here - "hourly" is a
 * literal, unambiguous word a quote either uses or doesn't, and `unknown` (no table entry) can
 * never be confirmed by keyword, which is correct: an asserted-but-cited "unknown" still needs
 * human review, same as any other unconfirmed categorical claim.
 */
export const QUOTE_TYPE_KEYWORD_TABLE: CategoricalKeywordTable = {
  binding: {
    keywords: ["binding"],
    // Fix round 2 item 1 adds "isn't binding"/"isnt binding" - a contraction, not textually
    // "not binding", so the original three phrases alone never caught it.
    negatedBy: ["non-binding", "nonbinding", "not binding", "isn't binding", "isnt binding"],
  },
  nonbinding: {
    keywords: ["non-binding", "nonbinding", "not binding", "isn't binding", "isnt binding"],
  },
  binding_not_to_exceed: {
    keywords: ["not to exceed", "not-to-exceed"],
  },
  hourly: {
    keywords: ["hourly", "per hour"],
  },
};

/** Fix round 1 item A1: `basis`'s keyword table - "same pattern" as `quoteType`. */
export const QUOTE_BASIS_KEYWORD_TABLE: CategoricalKeywordTable = {
  weight: {
    keywords: ["per pound", "per lb", "hundredweight", "cwt", "weight"],
  },
  volume: {
    keywords: ["cubic foot", "cubic feet", "cu ft", "cuft", "volume"],
  },
  flat_rate: {
    keywords: ["flat rate", "flat-rate", "flat fee", "fixed price"],
  },
  hourly: {
    keywords: ["hourly", "per hour", "/hr"],
  },
};

/** Valuation terms need a separate contextual check before user review. */
export const VALUATION_KEYWORD_TABLE: CategoricalKeywordTable = {
  released_value: {
    keywords: ["released value", "release value protection"],
  },
  full_value: {
    keywords: ["full value"],
    // Fix round 2 item 1: "You declined full value protection" literally contains the keyword
    // phrase "full value" - without this, the model's own citation of that sentence would
    // wrongly support full_value instead of rejecting it.
    negatedBy: ["declined", "decline", "waived", "waive", "no full value"],
  },
};

/**
 * Fix round 2 item 1: `vendor.role`'s keyword table - the same pattern as `quoteType`/`basis`/
 * `valuation`, replacing the previous unconditional "vendor.role can never be verified by
 * keyword" rule. `carrier` is still always review-only in practice (`CommitPolicy`'s asymmetric
 * commit policy forces it there regardless of this table's own verdict - getting a carrier/broker
 * call wrong the "carrier" direction would make the user believe the mover is directly, fully
 * liable when it might only be a broker); `broker` may auto-commit once this table and the usual
 * span/OCR checks pass - the lower-risk direction to call automatically.
 */
export const VENDOR_ROLE_KEYWORD_TABLE: CategoricalKeywordTable = {
  carrier: {
    keywords: ["carrier"],
    negatedBy: ["not a carrier", "non-carrier", "not the carrier"],
  },
  broker: {
    keywords: ["broker", "brokers"],
    negatedBy: ["not a broker", "non-broker"],
  },
};

/** Fix round 2 item 1: the ~40 characters of `pageText` immediately before `normalizedQuote`'s
 * own first occurrence - a model's cited span can start *after* the word that actually negates
 * it ("This is a non-binding estimate" cited as just "binding estimate"), which checking the
 * quote text alone can never catch. Matches `ClassERedaction`'s own `labelToValueGap` precedent
 * for "about 40 characters" as the shared convention for "a negation word might sit just outside
 * the cited span" in this codebase. */
function precedingPageContext(normalizedQuote: string, pageText: string): string {
  const index = pageText.indexOf(normalizedQuote);
  if (index <= 0) return "";
  return pageText.slice(Math.max(0, index - 40), index);
}

const MIN_VERIFIABLE_QUOTE_LENGTH = 4;
const HAS_LETTER_OR_DIGIT = /[a-zA-Z0-9]/;
// Security review N2: "a quote longer than 300 characters (normalized) is unverified for
// value-bearing facts" - deliberately a verifier-side policy only (schemas/ai/Span.schema.json
// documents it as guidance, with no schema `maxLength`), so a long non-value-bearing citation
// (an included-service description, a cancellation-terms paragraph) is unaffected.
const MAX_VALUE_QUOTE_LENGTH = 300;

/** A normalized quote too short, or with no letters or digits, can't be a real citation - it
 * would trivially "match" almost any page (security review H1). */
function isTrivialQuote(normalizedQuote: string): boolean {
  return (
    normalizedQuote.length < MIN_VERIFIABLE_QUOTE_LENGTH ||
    !HAS_LETTER_OR_DIGIT.test(normalizedQuote)
  );
}

function valueAppearsInQuote(
  normalizedQuote: string,
  pageText: string,
  check: ValueCheck | undefined,
): boolean {
  if (!check) return true;
  switch (check.kind) {
    case "money":
      return quoteContainsAmountCents(normalizedQuote, check.amountCents);
    case "number":
      return quoteContainsNumber(normalizedQuote, check.value);
    case "date":
      return check.supported;
    case "digits":
      return quoteContainsExactDigits(normalizedQuote, check.value);
    case "text":
      return quoteContainsText(normalizedQuote, check.value);
    case "categorical": {
      if (check.value === "released_value" || check.value === "full_value") {
        return supportsValuation(normalizedQuote, pageText, check.value);
      }
      const precedingContext = precedingPageContext(normalizedQuote, pageText);
      return quoteSupportsCategoricalValue(
        normalizedQuote,
        check.value,
        check.table,
        precedingContext,
      );
    }
    case "neverVerified":
      // Hook for a future caller with independent confirmation that doesn't come from keyword-
      // matching the quote at all (phase 1d's FMCSA registry lookup, for `vendor.role` - see
      // `vendorRoleConfirmedByRegistry` below) - a span being genuinely on the page says nothing
      // on its own about a fact only an external source can really confirm. No caller in this
      // phase constructs this `ValueCheck` kind directly any more (`vendor.role` moved to a real
      // `categorical` check against `VENDOR_ROLE_KEYWORD_TABLE` - fix round 2 item 1), but the
      // kind stays available for a future fact that needs the same "never by keyword alone" rule.
      return false;
  }
}

function checkOneSpan(
  factPath: string,
  span: Span | null,
  normalizedPageText: ReadonlyMap<number, string>,
  valueCheck: ValueCheck | undefined,
): FactSpanCheck {
  if (span === null) {
    return { factPath, page: null, quote: null, verified: false, reason: "no span provided" };
  }

  const normalizedQuote = normalizeSpanText(span.quote);
  if (isTrivialQuote(normalizedQuote)) {
    return {
      factPath,
      page: span.page,
      quote: span.quote,
      verified: false,
      reason: "quote is too short, or has no letters or digits, to be a verifiable citation",
    };
  }

  const pageText = normalizedPageText.get(span.page);
  if (pageText === undefined) {
    return {
      factPath,
      page: span.page,
      quote: span.quote,
      verified: false,
      reason: `page ${span.page} not found in the source document`,
    };
  }

  if (!pageText.includes(normalizedQuote)) {
    return {
      factPath,
      page: span.page,
      quote: span.quote,
      verified: false,
      reason: "quote not found, whitespace-normalized, on the stated page",
    };
  }

  if (valueCheck && normalizedQuote.length > MAX_VALUE_QUOTE_LENGTH) {
    return {
      factPath,
      page: span.page,
      quote: span.quote,
      verified: false,
      reason: `quote exceeds ${MAX_VALUE_QUOTE_LENGTH} normalized characters, too long to verify a value-bearing fact`,
    };
  }

  if (!valueAppearsInQuote(normalizedQuote, pageText, valueCheck)) {
    return {
      factPath,
      page: span.page,
      quote: span.quote,
      verified: false,
      reason:
        valueCheck?.kind === "date"
          ? "Check the full line for this stop, both days, the year and any changes on later pages."
          : "the quote does not contain the fact's own stated value",
    };
  }

  return { factPath, page: span.page, quote: span.quote, verified: true, reason: null };
}

/** The same check for a list of passages with no value of their own to compare: is each quote
 * verbatim on the page it names? Used by mover_check, whose flags are only passages. */
export function checkPassages(
  passages: readonly { readonly factPath: string; readonly span: Span }[],
  sourceText: string,
): FactSpanCheck[] {
  const normalizedPageText = new Map(
    splitPages(sourceText, true).map((slice) => [slice.page, normalizeSpanText(slice.text)]),
  );
  return passages.map(({ factPath, span }) =>
    checkOneSpan(factPath, span, normalizedPageText, undefined),
  );
}

/**
 * Field paths are listed explicitly rather than walked generically: QuoteExtraction mixes
 * "Sourced*" wrapper fields (`value` + `span`) with plain structs that carry their own sibling
 * `span` (QuoteLineItem, QuoteService, QuoteInventoryItem), so a hand-written list is clearer and
 * safer than a generic shape-detector would be. `sourceText` is the DocumentText.text the
 * extraction ran against - every span's `page` is checked against it.
 *
 * Performance (M3): every page's text is split and normalized exactly once here, up front, and
 * reused for every fact's check below - not re-split/re-normalized per fact.
 *
 * `vendorRoleConfirmedByRegistry` (fix round 1 item A1's hook, default `false`): once phase 1d's
 * FMCSA lookup can independently confirm a vendor's carrier/broker role, a caller that already has
 * that confirmation passes `true` to fall back to the plain span-presence check instead of the
 * permanent `neverVerified` one below - no other caller in this phase sets it.
 */
export function checkSpans(
  output: QuoteExtraction,
  sourceText: string,
  options: { readonly vendorRoleConfirmedByRegistry?: boolean } = {},
): FactSpanCheck[] {
  const pages = splitPages(sourceText, true);
  const normalizedPageText = new Map(
    pages.map((slice) => [slice.page, normalizeSpanText(slice.text)] as const),
  );
  const numbers = numericCitations(output, pages);
  const schedules = scheduleCitations(output, startsAtPageOne(sourceText) ? pages : []);
  const checks: FactSpanCheck[] = [];
  const add = (factPath: string, span: Span | null, valueCheck?: ValueCheck): void => {
    const check = checkOneSpan(factPath, span, normalizedPageText, valueCheck);
    if (
      check.verified &&
      (valueCheck?.kind === "money" || valueCheck?.kind === "number") &&
      !numbers.has(factPath)
    ) {
      checks.push({
        ...check,
        verified: false,
        reason:
          valueCheck.kind === "money"
            ? "Check the complete price line, USD amount, sign and any competing or repeated charges."
            : "Check the complete shipment line and whether it states pounds or cubic feet.",
      });
    } else checks.push(check);
  };

  add(
    "vendor.name",
    output.vendor.name?.span ?? null,
    output.vendor.name ? { kind: "text", value: output.vendor.name.value } : undefined,
  );
  add(
    "vendor.usdot",
    output.vendor.usdot?.span ?? null,
    output.vendor.usdot ? { kind: "digits", value: output.vendor.usdot.value } : undefined,
  );
  add(
    "vendor.mcNumber",
    output.vendor.mcNumber?.span ?? null,
    output.vendor.mcNumber ? { kind: "digits", value: output.vendor.mcNumber.value } : undefined,
  );
  add(
    "vendor.role",
    output.vendor.role.span,
    // Fix round 2 item 1: a real categorical check against VENDOR_ROLE_KEYWORD_TABLE, not the
    // unconditional "never verified" this used to be - CommitPolicy's asymmetric commit policy
    // is what actually keeps `carrier` review-only regardless of this check's own verdict;
    // `broker` may now auto-commit once this (and the usual span/OCR checks) passes.
    options.vendorRoleConfirmedByRegistry
      ? undefined
      : { kind: "categorical", value: output.vendor.role.value, table: VENDOR_ROLE_KEYWORD_TABLE },
  );
  add("quoteType", output.quoteType.span, {
    kind: "categorical",
    value: output.quoteType.value,
    table: QUOTE_TYPE_KEYWORD_TABLE,
  });
  add(
    "total",
    output.total?.span ?? null,
    output.total ? { kind: "money", amountCents: output.total.value.amountCents } : undefined,
  );
  output.lineItems.forEach((item, index) => {
    add(`lineItems[${index}]`, item.span, { kind: "money", amountCents: item.amount.amountCents });
  });
  output.includedServices.forEach((item, index) => {
    add(`includedServices[${index}]`, item.span, { kind: "text", value: item.description });
  });
  output.excludedServices.forEach((item, index) => {
    add(`excludedServices[${index}]`, item.span, { kind: "text", value: item.description });
  });
  const counts = inventoryCitations(output.inventory, pages);
  output.inventory.forEach((item, index) => {
    const check = checkOneSpan(`inventory[${index}]`, item.span, normalizedPageText, {
      kind: "text",
      value: item.description,
    });
    checks.push(
      check.verified && !counts[index]
        ? {
            ...check,
            verified: false,
            reason: "check the complete inventory row, quantity and any repeated or excluded items",
          }
        : check,
    );
  });
  add("basis", output.basis.span, {
    kind: "categorical",
    value: output.basis.value,
    table: QUOTE_BASIS_KEYWORD_TABLE,
  });
  add(
    "estimatedWeightLb",
    output.estimatedWeightLb?.span ?? null,
    output.estimatedWeightLb
      ? { kind: "number", value: output.estimatedWeightLb.value }
      : undefined,
  );
  add(
    "estimatedVolumeCuFt",
    output.estimatedVolumeCuFt?.span ?? null,
    output.estimatedVolumeCuFt
      ? { kind: "number", value: output.estimatedVolumeCuFt.value }
      : undefined,
  );
  add("valuation", output.valuation.span, {
    kind: "categorical",
    value: output.valuation.value,
    table: VALUATION_KEYWORD_TABLE,
  });
  add(
    "pickupWindow",
    output.pickupWindow?.span ?? null,
    output.pickupWindow
      ? {
          kind: "date",
          supported: schedules.has("pickupWindow"),
        }
      : undefined,
  );
  add(
    "deliveryWindow",
    output.deliveryWindow?.span ?? null,
    output.deliveryWindow
      ? {
          kind: "date",
          supported: schedules.has("deliveryWindow"),
        }
      : undefined,
  );
  add(
    "deposit",
    output.deposit?.span ?? null,
    output.deposit ? { kind: "money", amountCents: output.deposit.value.amountCents } : undefined,
  );
  add(
    "cancellationTerms",
    output.cancellationTerms?.span ?? null,
    output.cancellationTerms ? { kind: "text", value: output.cancellationTerms.value } : undefined,
  );

  return checks;
}
