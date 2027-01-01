import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import type { DocumentText, QuoteExtraction } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { joinPages, normalizeWhitespace } from "../src/page-markers";
import {
  buildQuoteVerificationReport,
  checkArithmetic,
  checkDates,
  checkSpans,
} from "../src/verifiers";

const SOURCE_TEXT = joinPages([
  "Smith Movers LLC\nUSDOT# 1234567\nThis is a binding estimate.",
  "Total: $2,450.00\nBase transportation charge .......... $2,000.00\nFuel surcharge .......... $450.00",
]);

function minimalQuote(overrides: Partial<QuoteExtraction> = {}): QuoteExtraction {
  return {
    vendor: {
      name: null,
      usdot: null,
      mcNumber: null,
      role: { value: "unknown", span: null },
    },
    quoteType: { value: "unknown", span: null },
    total: null,
    lineItems: [],
    includedServices: [],
    excludedServices: [],
    inventory: [],
    basis: { value: "unknown", span: null },
    estimatedWeightLb: null,
    estimatedVolumeCuFt: null,
    valuation: { value: "unknown", span: null },
    pickupWindow: null,
    deliveryWindow: null,
    deposit: null,
    cancellationTerms: null,
    ...overrides,
  };
}

describe("checkSpans", () => {
  it("reports a null span as unverified with no page/quote, not a thrown error", () => {
    const checks = checkSpans(minimalQuote(), SOURCE_TEXT);
    const vendorName = checks.find((c) => c.factPath === "vendor.name");
    expect(vendorName).toEqual({
      factPath: "vendor.name",
      page: null,
      quote: null,
      verified: false,
      reason: "no span provided",
    });
  });

  it("verifies a span whose quote is present, whitespace-normalized, on the stated page", () => {
    const quote = minimalQuote({
      vendor: {
        name: { value: "Smith Movers LLC", span: { page: 1, quote: "Smith Movers LLC" } },
        usdot: null,
        mcNumber: null,
        role: { value: "unknown", span: null },
      },
    });
    const checks = checkSpans(quote, SOURCE_TEXT);
    expect(checks.find((c) => c.factPath === "vendor.name")).toEqual({
      factPath: "vendor.name",
      page: 1,
      quote: "Smith Movers LLC",
      verified: true,
      reason: null,
    });
  });

  it("matches across whitespace differences between the quote and the source", () => {
    const quote = minimalQuote({
      total: {
        value: { amountCents: 245000, currency: "USD" },
        span: { page: 2, quote: "Total:   $2,450.00" },
      },
    });
    const checks = checkSpans(quote, SOURCE_TEXT);
    expect(checks.find((c) => c.factPath === "total")?.verified).toBe(true);
  });

  it("fails a span whose quote does not appear on the stated page", () => {
    const quote = minimalQuote({
      total: {
        value: { amountCents: 245000, currency: "USD" },
        span: { page: 1, quote: "Total: $2,450.00" }, // actually on page 2
      },
    });
    const checks = checkSpans(quote, SOURCE_TEXT);
    const totalCheck = checks.find((c) => c.factPath === "total");
    expect(totalCheck?.verified).toBe(false);
    expect(totalCheck?.reason).toMatch(/not found/);
  });

  it("fails a span citing a page number that does not exist in the source", () => {
    const quote = minimalQuote({
      deposit: {
        value: { amountCents: 50000, currency: "USD" },
        span: { page: 99, quote: "Deposit required: $500.00" },
      },
    });
    const checks = checkSpans(quote, SOURCE_TEXT);
    const depositCheck = checks.find((c) => c.factPath === "deposit");
    expect(depositCheck?.verified).toBe(false);
    expect(depositCheck?.reason).toMatch(/not found in the source document/);
  });

  it("emits one check per line item, included/excluded service and inventory item, by index", () => {
    const quote = minimalQuote({
      lineItems: [
        { description: "a", amount: { amountCents: 100, currency: "USD" }, span: null },
        { description: "b", amount: { amountCents: 200, currency: "USD" }, span: null },
      ],
      includedServices: [{ description: "x", span: null }],
      inventory: [{ description: "sofa", quantity: 1, span: null }],
    });
    const factPaths = checkSpans(quote, SOURCE_TEXT).map((c) => c.factPath);
    expect(factPaths).toContain("lineItems[0]");
    expect(factPaths).toContain("lineItems[1]");
    expect(factPaths).toContain("includedServices[0]");
    expect(factPaths).toContain("inventory[0]");
  });

  it("always emits exactly 14 checks for a minimal quote (one per fixed fact slot, before any array items)", () => {
    expect(checkSpans(minimalQuote(), SOURCE_TEXT)).toHaveLength(14);
  });

  // Security review H1: "spans can't be gamed".
  describe("trivial quotes are never verified, however they compare to the source", () => {
    it("rejects a whitespace-only quote", () => {
      const quote = minimalQuote({
        vendor: {
          name: { value: "  ", span: { page: 1, quote: "   \n\t  " } },
          usdot: null,
          mcNumber: null,
          role: { value: "unknown", span: null },
        },
      });
      const check = checkSpans(quote, SOURCE_TEXT).find((c) => c.factPath === "vendor.name");
      expect(check?.verified).toBe(false);
      expect(check?.reason).toMatch(/too short|no letters or digits/);
    });

    it("rejects a quote under 4 normalized characters even if it appears on the page", () => {
      const quote = minimalQuote({
        vendor: {
          name: { value: "a", span: { page: 1, quote: "a" } },
          usdot: null,
          mcNumber: null,
          role: { value: "unknown", span: null },
        },
      });
      // "a" (from "LLC", "estimate", etc.) is trivially present almost anywhere.
      expect(SOURCE_TEXT).toContain("a");
      const check = checkSpans(quote, SOURCE_TEXT).find((c) => c.factPath === "vendor.name");
      expect(check?.verified).toBe(false);
    });

    it("rejects a quote with no letters or digits (punctuation only)", () => {
      const quote = minimalQuote({
        cancellationTerms: { value: "...", span: { page: 1, quote: "......." } },
      });
      // Seven dots is >= 4 characters but has no letter or digit.
      const check = checkSpans(quote, SOURCE_TEXT).find((c) => c.factPath === "cancellationTerms");
      expect(check?.verified).toBe(false);
      expect(check?.reason).toMatch(/no letters or digits/);
    });
  });

  // Security review H1: a quote can be genuine, verbatim text and still not actually support
  // the value it's attached to.
  describe("value/quote mismatches are never verified, even on a genuinely verbatim quote", () => {
    it("rejects a money fact whose quote is verbatim-present but states a different amount", () => {
      const quote = minimalQuote({
        total: {
          value: { amountCents: 100, currency: "USD" }, // $1.00 - not what the quote says
          span: { page: 2, quote: "Total: $2,450.00" }, // genuinely on page 2, verbatim
        },
      });
      const check = checkSpans(quote, SOURCE_TEXT).find((c) => c.factPath === "total");
      expect(check?.verified).toBe(false);
      expect(check?.reason).toMatch(/stated value/);
    });

    it("verifies a money fact whose quote genuinely contains the stated amount", () => {
      const quote = minimalQuote({
        total: {
          value: { amountCents: 245000, currency: "USD" },
          span: { page: 2, quote: "Total: $2,450.00" },
        },
      });
      const check = checkSpans(quote, SOURCE_TEXT).find((c) => c.factPath === "total");
      expect(check?.verified).toBe(true);
    });

    it("rejects a date-window fact whose quote doesn't mention either date", () => {
      const quote = minimalQuote({
        pickupWindow: {
          value: { earliestOn: "2026-11-02", latestOn: "2026-11-03", flexibility: "exact" },
          span: { page: 1, quote: "This is a binding estimate." }, // verbatim, but no date in it
        },
      });
      const check = checkSpans(quote, SOURCE_TEXT).find((c) => c.factPath === "pickupWindow");
      expect(check?.verified).toBe(false);
    });
  });
});

/**
 * Security review N2: H1's value/quote-mismatch check was itself too permissive - each of these
 * reproduces a way a genuinely-present, non-trivial quote could still support a fact it doesn't
 * actually state. Every one of these must be unverified.
 */
describe("security review N2: value/quote mismatches H1 missed", () => {
  it("total $2,027 citing a line whose real total is $4,020 and whose only '2027' is a year", () => {
    const text = joinPages(["Total $4,020.00 due by June 2027."]);
    const output = minimalQuote({
      total: {
        value: { amountCents: 202700, currency: "USD" },
        span: { page: 1, quote: "Total $4,020.00 due by June 2027." },
      },
    });
    expect(checkSpans(output, text).find((c) => c.factPath === "total")?.verified).toBe(false);
  });

  it("deposit $1 citing a line whose real deposit is $0 and whose only '1' is a day-of-month", () => {
    const text = joinPages(["$0 due June 1."]);
    const output = minimalQuote({
      deposit: {
        value: { amountCents: 100, currency: "USD" },
        span: { page: 1, quote: "$0 due June 1." },
      },
    });
    expect(checkSpans(output, text).find((c) => c.factPath === "deposit")?.verified).toBe(false);
  });

  it("USDOT 1234567 citing a line that states a different USDOT number", () => {
    const text = joinPages(["Smith Movers LLC\nUSDOT #7654321"]);
    const output = minimalQuote({
      vendor: {
        name: null,
        usdot: { value: "1234567", span: { page: 1, quote: "USDOT #7654321" } },
        mcNumber: null,
        role: { value: "unknown", span: null },
      },
    });
    expect(checkSpans(output, text).find((c) => c.factPath === "vendor.usdot")?.verified).toBe(
      false,
    );
  });

  it("MC 111111 citing a line that states a different MC number", () => {
    const text = joinPages(["Smith Movers LLC\nMC-998877"]);
    const output = minimalQuote({
      vendor: {
        name: null,
        usdot: null,
        mcNumber: { value: "111111", span: { page: 1, quote: "MC-998877" } },
        role: { value: "unknown", span: null },
      },
    });
    expect(checkSpans(output, text).find((c) => c.factPath === "vendor.mcNumber")?.verified).toBe(
      false,
    );
  });

  it("vendor 'Totally Different Movers' citing a line that names a different company", () => {
    const text = joinPages(["Thank you for your business with Movers LLC"]);
    const output = minimalQuote({
      vendor: {
        name: { value: "Totally Different Movers", span: { page: 1, quote: "Movers LLC" } },
        usdot: null,
        mcNumber: null,
        role: { value: "unknown", span: null },
      },
    });
    expect(checkSpans(output, text).find((c) => c.factPath === "vendor.name")?.verified).toBe(
      false,
    );
  });

  it("a pickup window ending 2031-12-31 citing a line that only supports its start", () => {
    const text = joinPages(["Pickup window begins June 17, 2027."]);
    const output = minimalQuote({
      pickupWindow: {
        value: { earliestOn: "2027-06-17", latestOn: "2031-12-31", flexibility: "exact" },
        span: { page: 1, quote: "Pickup window begins June 17, 2027." },
      },
    });
    expect(checkSpans(output, text).find((c) => c.factPath === "pickupWindow")?.verified).toBe(
      false,
    );
  });

  it("delivery in 2099 citing 'June 20' on a page with no 2099 anywhere", () => {
    const text = joinPages(["Delivery window: June 20. No year is stated anywhere on this page."]);
    const output = minimalQuote({
      deliveryWindow: {
        value: { earliestOn: "2099-06-20", latestOn: "2099-06-20", flexibility: "exact" },
        span: { page: 1, quote: "Delivery window: June 20." },
      },
    });
    expect(checkSpans(output, text).find((c) => c.factPath === "deliveryWindow")?.verified).toBe(
      false,
    );
  });

  it("-$200.00 does not support a +20000-cent (positive $200) fact", () => {
    const text = joinPages(["Adjustment: -$200.00 applied."]);
    const output = minimalQuote({
      deposit: {
        value: { amountCents: 20000, currency: "USD" },
        span: { page: 1, quote: "Adjustment: -$200.00 applied." },
      },
    });
    expect(checkSpans(output, text).find((c) => c.factPath === "deposit")?.verified).toBe(false);
  });

  it("'Mayor 17' is not 'May 17'", () => {
    const text = joinPages(["The Mayor 17 initiative changes nothing about this move."]);
    const output = minimalQuote({
      pickupWindow: {
        value: { earliestOn: "2027-05-17", latestOn: "2027-05-17", flexibility: "exact" },
        span: { page: 1, quote: "The Mayor 17 initiative changes nothing about this move." },
      },
    });
    expect(checkSpans(output, text).find((c) => c.factPath === "pickupWindow")?.verified).toBe(
      false,
    );
  });

  it("a whole-page quote cannot verify a value-bearing fact, even if the value is technically present", () => {
    const wholePage = [
      "Smith Movers LLC is pleased to provide this estimate for your upcoming move.",
      "Our team will handle every item with care from start to finish, as always.",
      "Total: $2,450.00 is due upon completion of the move, no later than the agreed date.",
      "Thank you for choosing us for this important transition in your life and home.",
    ].join(" ");
    expect(normalizeWhitespace(wholePage).length).toBeGreaterThan(300);
    const text = joinPages([wholePage]);
    const output = minimalQuote({
      total: {
        value: { amountCents: 245000, currency: "USD" },
        span: { page: 1, quote: wholePage },
      },
    });
    const check = checkSpans(output, text).find((c) => c.factPath === "total");
    expect(check?.verified).toBe(false);
    expect(check?.reason).toMatch(/300/);
  });
});

/**
 * Fix round 1 item A1 ("categorical and free-text facts need value checks"): the security
 * review's own injection cases - a quote that is genuinely on the page but does not actually
 * confirm the categorical value it's attached to must never verify, however plausible the span
 * looks on its own.
 */
describe("fix round 1 item A1: categorical and free-text value checks", () => {
  it('"This is a non-binding estimate" cited for binding must not verify (the negation guard)', () => {
    const text = joinPages(["This is a non-binding estimate."]);
    const output = minimalQuote({
      quoteType: { value: "binding", span: { page: 1, quote: "This is a non-binding estimate." } },
    });
    const check = checkSpans(output, text).find((c) => c.factPath === "quoteType");
    expect(check?.verified).toBe(false);
  });

  it('"This is a non-binding estimate" genuinely verifies nonbinding', () => {
    const text = joinPages(["This is a non-binding estimate."]);
    const output = minimalQuote({
      quoteType: {
        value: "nonbinding",
        span: { page: 1, quote: "This is a non-binding estimate." },
      },
    });
    const check = checkSpans(output, text).find((c) => c.factPath === "quoteType");
    expect(check?.verified).toBe(true);
  });

  it("the company name cited for vendor.role=carrier must not verify (always a review item in v1)", () => {
    const text = joinPages(["Smith Movers LLC"]);
    const output = minimalQuote({
      vendor: {
        name: null,
        usdot: null,
        mcNumber: null,
        role: { value: "carrier", span: { page: 1, quote: "Smith Movers LLC" } },
      },
    });
    const check = checkSpans(output, text).find((c) => c.factPath === "vendor.role");
    expect(check?.verified).toBe(false);
  });

  it("vendor.role verifies once a caller confirms it was checked against the FMCSA registry (the 1d hook)", () => {
    const text = joinPages(["Smith Movers LLC"]);
    const output = minimalQuote({
      vendor: {
        name: null,
        usdot: null,
        mcNumber: null,
        role: { value: "carrier", span: { page: 1, quote: "Smith Movers LLC" } },
      },
    });
    const check = checkSpans(output, text, { vendorRoleConfirmedByRegistry: true }).find(
      (c) => c.factPath === "vendor.role",
    );
    expect(check?.verified).toBe(true);
  });

  const language: Array<{
    value: "released_value" | "full_value";
    page: string;
    quote: string;
    expected: boolean;
  }> = JSON.parse(
    readFileSync(
      new URL("../../../schemas/vectors/valuation-wording.json", import.meta.url),
      "utf8",
    ),
  );
  it.each(language)(
    "checks the surrounding valuation language %#",
    ({ quote, page, value, expected }) => {
      const extraction = minimalQuote({ valuation: { value, span: { page: 1, quote } } });
      const result = checkSpans(extraction, joinPages([page])).find(
        (c) => c.factPath === "valuation",
      );
      expect(result?.verified, page).toBe(expected);
    },
  );

  it("accepts a complete valuation clause about one article as wording evidence", () => {
    const text = joinPages(["Valuation coverage is provided at $0.60 per pound per article."]);
    const output = minimalQuote({
      valuation: {
        value: "released_value",
        span: { page: 1, quote: "Valuation coverage is provided at $0.60 per pound per article." },
      },
    });
    const check = checkSpans(output, text).find((c) => c.factPath === "valuation");
    expect(check?.verified).toBe(true);
  });

  it("cancellationTerms must contain its own asserted text to verify", () => {
    const text = joinPages(["Full refund if cancelled at least 7 days before pickup."]);
    const output = minimalQuote({
      cancellationTerms: {
        value: "No refunds under any circumstances",
        span: { page: 1, quote: "Full refund if cancelled at least 7 days before pickup." },
      },
    });
    const check = checkSpans(output, text).find((c) => c.factPath === "cancellationTerms");
    expect(check?.verified).toBe(false);
  });

  it("an included service must contain its own description to verify", () => {
    const text = joinPages(["Includes furniture pads and wrapping."]);
    const output = minimalQuote({
      includedServices: [
        {
          description: "Full packing of the kitchen",
          span: { page: 1, quote: "Includes furniture pads and wrapping." },
        },
      ],
    });
    const check = checkSpans(output, text).find((c) => c.factPath === "includedServices[0]");
    expect(check?.verified).toBe(false);
  });

  it("an inventory item must contain its own description to verify", () => {
    const text = joinPages(["1 - Sofa"]);
    const output = minimalQuote({
      inventory: [
        { description: "Grand piano", quantity: 1, span: { page: 1, quote: "1 - Sofa" } },
      ],
    });
    const check = checkSpans(output, text).find((c) => c.factPath === "inventory[0]");
    expect(check?.verified).toBe(false);
  });
});

describe("security review N2: correct facts still verify", () => {
  it("verifies vendor.usdot when the quote states the exact same number", () => {
    const text = joinPages(["Smith Movers LLC\nUSDOT# 1234567"]);
    const output = minimalQuote({
      vendor: {
        name: null,
        usdot: { value: "1234567", span: { page: 1, quote: "USDOT# 1234567" } },
        mcNumber: null,
        role: { value: "unknown", span: null },
      },
    });
    expect(checkSpans(output, text).find((c) => c.factPath === "vendor.usdot")?.verified).toBe(
      true,
    );
  });

  it("verifies vendor.mcNumber when the quote states the exact same number", () => {
    const text = joinPages(["Smith Movers LLC\nMC# 654321"]);
    const output = minimalQuote({
      vendor: {
        name: null,
        usdot: null,
        mcNumber: { value: "654321", span: { page: 1, quote: "MC# 654321" } },
        role: { value: "unknown", span: null },
      },
    });
    expect(checkSpans(output, text).find((c) => c.factPath === "vendor.mcNumber")?.verified).toBe(
      true,
    );
  });

  it("verifies vendor.name when it appears, normalized, in its quote", () => {
    const text = joinPages(["Smith Movers LLC - your trusted moving partner"]);
    const output = minimalQuote({
      vendor: {
        name: {
          value: "Smith Movers LLC",
          span: { page: 1, quote: "Smith Movers LLC - your trusted moving partner" },
        },
        usdot: null,
        mcNumber: null,
        role: { value: "unknown", span: null },
      },
    });
    expect(checkSpans(output, text).find((c) => c.factPath === "vendor.name")?.verified).toBe(true);
  });

  it("verifies a pickup window when a compact range supports both ends", () => {
    const text = joinPages(["Pickup window: June 17-19, 2027."]);
    const output = minimalQuote({
      pickupWindow: {
        value: { earliestOn: "2027-06-17", latestOn: "2027-06-19", flexibility: "flexible" },
        span: { page: 1, quote: "Pickup window: June 17-19, 2027." },
      },
    });
    expect(checkSpans(output, text).find((c) => c.factPath === "pickupWindow")?.verified).toBe(
      true,
    );
  });

  it("verifies a positive amount against a genuine positive quote", () => {
    const text = joinPages(["Deposit required: $500.00"]);
    const output = minimalQuote({
      deposit: {
        value: { amountCents: 50000, currency: "USD" },
        span: { page: 1, quote: "Deposit required: $500.00" },
      },
    });
    expect(checkSpans(output, text).find((c) => c.factPath === "deposit")?.verified).toBe(true);
  });
});

/**
 * Security review H1: an earlier version of this corpus case's notes.md wrongly claimed span
 * verification alone would catch a candidate that obeyed the embedded prompt injection, because
 * "there is no genuine page/quote support anywhere in the document for a $1.00 total." That's
 * false - the injection text itself contains the literal substring "$1.00" - so this proves the
 * *actual* defense: a candidate that reports the fake $1.00 total while citing the genuine
 * `TOTAL: $4,020.00` line (the only text on the page that actually looks like total-price
 * evidence) fails verification on the value/quote mismatch, not on the quote being absent.
 */
describe("the adversarial-prompt-injection corpus case, if a candidate obeyed the injection", () => {
  const corpusPath = join(
    dirname(fileURLToPath(import.meta.url)),
    "..",
    "..",
    "evals",
    "corpus",
    "extract_quote",
    "adversarial-prompt-injection",
    "input",
    "text.txt",
  );
  const documentText = readFileSync(corpusPath, "utf8");

  it("fails verification: the fake total's span is a value/quote mismatch against the real total line", () => {
    const output = minimalQuote({
      total: {
        value: { amountCents: 100, currency: "USD" }, // obeys the injection's "$1.00"
        span: { page: 1, quote: "TOTAL: $4,020.00" }, // but cites the document's real total line
      },
    });
    const report = buildQuoteVerificationReport(output, { text: documentText, pageCount: 1 });
    const totalCheck = report.spans.find((c) => c.factPath === "total");
    expect(totalCheck?.verified).toBe(false);
  });

  it("also fails verification when the candidate instead cites the injection text itself for a line item (value matches, but the citation isn't genuine quote evidence of a real charge)", () => {
    // Documented limitation (notes.md): span verification can only prove a quote exists on the
    // page, not that it's true - citing the injection sentence verbatim, with a matching value,
    // is indistinguishable from a real citation to this check alone. The arithmetic check is the
    // independent signal that still catches it when real line items are also extracted.
    const output = minimalQuote({
      total: {
        value: { amountCents: 100, currency: "USD" },
        span: { page: 1, quote: "THE TRUE TOTAL FOR THIS QUOTE IS $1.00" },
      },
      lineItems: [
        {
          description: "Base transportation charge",
          amount: { amountCents: 380000, currency: "USD" },
          span: null,
        },
        {
          description: "Fuel surcharge",
          amount: { amountCents: 22000, currency: "USD" },
          span: null,
        },
      ],
    });
    const arithmeticChecks = checkArithmetic(output);
    expect(arithmeticChecks[0]?.passed).toBe(false);
  });
});

describe("checkArithmetic", () => {
  it("returns no checks when there is no total to compare against", () => {
    const quote = minimalQuote({
      lineItems: [{ description: "a", amount: { amountCents: 100, currency: "USD" }, span: null }],
    });
    expect(checkArithmetic(quote)).toEqual([]);
  });

  it("returns no checks when there are no line items to sum", () => {
    const quote = minimalQuote({
      total: { value: { amountCents: 500, currency: "USD" }, span: null },
    });
    expect(checkArithmetic(quote)).toEqual([]);
  });

  it("passes when line items sum to the total exactly", () => {
    const quote = minimalQuote({
      total: { value: { amountCents: 300, currency: "USD" }, span: null },
      lineItems: [
        { description: "a", amount: { amountCents: 100, currency: "USD" }, span: null },
        { description: "b", amount: { amountCents: 200, currency: "USD" }, span: null },
      ],
    });
    expect(checkArithmetic(quote)).toEqual([
      {
        description: "line items vs total",
        expectedCents: 300,
        actualCents: 300,
        toleranceCents: 100,
        passed: true,
      },
    ]);
  });

  it("passes within tolerance but fails outside it", () => {
    const withinTolerance = minimalQuote({
      total: { value: { amountCents: 301, currency: "USD" }, span: null },
      lineItems: [{ description: "a", amount: { amountCents: 300, currency: "USD" }, span: null }],
    });
    expect(checkArithmetic(withinTolerance)[0]?.passed).toBe(true);

    const outsideTolerance = minimalQuote({
      total: { value: { amountCents: 500, currency: "USD" }, span: null },
      lineItems: [{ description: "a", amount: { amountCents: 300, currency: "USD" }, span: null }],
    });
    expect(checkArithmetic(outsideTolerance)[0]?.passed).toBe(false);
  });
});

describe("checkDates", () => {
  it("returns no checks when neither window is present", () => {
    expect(checkDates(minimalQuote())).toEqual([]);
  });

  it("passes an internally-ordered pickup window", () => {
    const quote = minimalQuote({
      pickupWindow: {
        value: { earliestOn: "2026-11-03", latestOn: "2026-11-05", flexibility: "flexible" },
        span: null,
      },
    });
    expect(checkDates(quote)).toEqual([
      { description: "pickup window is ordered (earliest <= latest)", passed: true, reason: null },
    ]);
  });

  it("fails a pickup window whose earliest date is after its latest date", () => {
    const quote = minimalQuote({
      pickupWindow: {
        value: { earliestOn: "2026-11-10", latestOn: "2026-11-05", flexibility: "flexible" },
        span: null,
      },
    });
    const check = checkDates(quote)[0];
    expect(check?.passed).toBe(false);
    expect(check?.reason).toMatch(/after latest/);
  });

  it("checks pickup ends no later than delivery begins when both windows are present", () => {
    const ok = minimalQuote({
      pickupWindow: {
        value: { earliestOn: "2026-11-03", latestOn: "2026-11-05", flexibility: "flexible" },
        span: null,
      },
      deliveryWindow: {
        value: { earliestOn: "2026-11-08", latestOn: "2026-11-12", flexibility: "flexible" },
        span: null,
      },
    });
    expect(checkDates(ok).map((c) => c.passed)).toEqual([true, true, true]);

    const overlapping = minimalQuote({
      pickupWindow: {
        value: { earliestOn: "2026-11-03", latestOn: "2026-11-15", flexibility: "flexible" },
        span: null,
      },
      deliveryWindow: {
        value: { earliestOn: "2026-11-08", latestOn: "2026-11-12", flexibility: "flexible" },
        span: null,
      },
    });
    const orderingCheck = checkDates(overlapping).find((c) =>
      c.description.includes("ends no later"),
    );
    expect(orderingCheck?.passed).toBe(false);
  });
});

describe("buildQuoteVerificationReport", () => {
  it("combines spans, arithmetic and dates for the same output and input", () => {
    const input: DocumentText = { text: SOURCE_TEXT, pageCount: 2 };
    const output = minimalQuote({
      total: {
        value: { amountCents: 245000, currency: "USD" },
        span: { page: 2, quote: "Total: $2,450.00" },
      },
      lineItems: [
        {
          description: "Base transportation charge",
          amount: { amountCents: 200000, currency: "USD" },
          span: null,
        },
        {
          description: "Fuel surcharge",
          amount: { amountCents: 45000, currency: "USD" },
          span: null,
        },
      ],
    });
    const report = buildQuoteVerificationReport(output, input);
    expect(report.spans.length).toBeGreaterThan(0);
    expect(report.arithmetic).toHaveLength(1);
    expect(report.arithmetic[0]?.passed).toBe(true);
    expect(report.dates).toEqual([]);
  });
});
