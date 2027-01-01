import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import {
  quoteContainsAmountCents,
  quoteContainsDate,
  quoteContainsExactDigits,
  quoteContainsNumber,
  quoteContainsText,
} from "../src/verifiers/value-match";

/**
 * security review N2 / "shared with Swift later": schemas/vectors/value-quote-match.json is the
 * single source of truth both this and the eventual Swift port in HomerDomain must satisfy -
 * loaded and run here rather than re-typed as TS literals. It encodes, per case: a bare integer
 * is never money-shaped (needs `$`, a thousands comma, or a 1-2-digit decimal); money's sign is
 * read exactly; month matching needs word boundaries ("Mayor 17" isn't "May 17"); a yearless date
 * falls back to checking the fact's year appears anywhere on the page; compact ranges ("June
 * 17-19", "6/17-6/19") resolve both ends; USDOT/MC numbers need an exact digit-run match, not a
 * substring of a longer run; vendor-name matching is case-insensitive.
 */
const vectorsPath = join(
  dirname(fileURLToPath(import.meta.url)),
  "..",
  "..",
  "..",
  "schemas",
  "vectors",
  "value-quote-match.json",
);

type ValueMatchCase =
  | { name: string; kind: "money"; quote: string; amountCents: number; expected: boolean }
  | { name: string; kind: "number"; quote: string; value: number; expected: boolean }
  | {
      name: string;
      kind: "date";
      quote: string;
      isoDate: string;
      pageText: string;
      expected: boolean;
    }
  | { name: string; kind: "digits"; quote: string; value: string; expected: boolean }
  | { name: string; kind: "text"; quote: string; value: string; expected: boolean };

const vectors = JSON.parse(readFileSync(vectorsPath, "utf8")) as { cases: ValueMatchCase[] };

function byKind<K extends ValueMatchCase["kind"]>(kind: K): Extract<ValueMatchCase, { kind: K }>[] {
  return vectors.cases.filter(
    (testCase): testCase is Extract<ValueMatchCase, { kind: K }> => testCase.kind === kind,
  );
}

it("has at least one vector per value-match function", () => {
  expect(vectors.cases.length).toBeGreaterThanOrEqual(20);
  for (const kind of ["money", "number", "date", "digits", "text"] as const) {
    expect(byKind(kind).length).toBeGreaterThan(0);
  }
});

describe("quoteContainsAmountCents", () => {
  for (const testCase of byKind("money")) {
    it(`${testCase.name}: ${JSON.stringify(testCase.quote)} vs ${testCase.amountCents} -> ${testCase.expected}`, () => {
      expect(quoteContainsAmountCents(testCase.quote, testCase.amountCents)).toBe(
        testCase.expected,
      );
    });
  }
});

describe("quoteContainsNumber", () => {
  for (const testCase of byKind("number")) {
    it(`${testCase.name}: ${JSON.stringify(testCase.quote)} vs ${testCase.value} -> ${testCase.expected}`, () => {
      expect(quoteContainsNumber(testCase.quote, testCase.value)).toBe(testCase.expected);
    });
  }
});

describe("quoteContainsDate", () => {
  for (const testCase of byKind("date")) {
    it(`${testCase.name}: ${JSON.stringify(testCase.quote)} vs ${testCase.isoDate} -> ${testCase.expected}`, () => {
      expect(quoteContainsDate(testCase.quote, testCase.isoDate, testCase.pageText)).toBe(
        testCase.expected,
      );
    });
  }
});

describe("quoteContainsExactDigits", () => {
  for (const testCase of byKind("digits")) {
    it(`${testCase.name}: ${JSON.stringify(testCase.quote)} vs ${JSON.stringify(testCase.value)} -> ${testCase.expected}`, () => {
      expect(quoteContainsExactDigits(testCase.quote, testCase.value)).toBe(testCase.expected);
    });
  }
});

describe("quoteContainsText", () => {
  for (const testCase of byKind("text")) {
    it(`${testCase.name}: ${JSON.stringify(testCase.quote)} vs ${JSON.stringify(testCase.value)} -> ${testCase.expected}`, () => {
      expect(quoteContainsText(testCase.quote, testCase.value)).toBe(testCase.expected);
    });
  }
});
