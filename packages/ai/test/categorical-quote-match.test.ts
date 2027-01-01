import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import {
  QUOTE_BASIS_KEYWORD_TABLE,
  QUOTE_TYPE_KEYWORD_TABLE,
  VALUATION_KEYWORD_TABLE,
  VENDOR_ROLE_KEYWORD_TABLE,
} from "../src/verifiers/spans";
import { quoteSupportsCategoricalValue } from "../src/verifiers/value-match";

/**
 * Fix round 1 item A1 ("categorical and free-text facts need value checks"):
 * schemas/vectors/categorical-quote-match.json is the shared contract both this and the Swift
 * port in HomerDomain's QuoteSpanVerificationTests.swift must satisfy - run against the *real*
 * production tables (QUOTE_TYPE_KEYWORD_TABLE etc.), not a re-typed copy, so a change to either
 * side's table is caught here.
 */
const vectorsPath = join(
  dirname(fileURLToPath(import.meta.url)),
  "..",
  "..",
  "..",
  "schemas",
  "vectors",
  "categorical-quote-match.json",
);

interface CategoricalCase {
  readonly name: string;
  readonly table: "quoteType" | "basis" | "valuation" | "vendorRole";
  readonly value: string;
  readonly quote: string;
  /** Fix round 2 item 1: about 40 characters of page text immediately before the quote's own
   * start - a negation may sit just outside the model's cited span. Defaults to empty. */
  readonly precedingContext?: string;
  readonly expected: boolean;
}

function loadVectors(): readonly CategoricalCase[] {
  const parsed = JSON.parse(readFileSync(vectorsPath, "utf8")) as { cases: CategoricalCase[] };
  return parsed.cases;
}

const TABLES = {
  quoteType: QUOTE_TYPE_KEYWORD_TABLE,
  basis: QUOTE_BASIS_KEYWORD_TABLE,
  valuation: VALUATION_KEYWORD_TABLE,
  vendorRole: VENDOR_ROLE_KEYWORD_TABLE,
};

describe("quoteSupportsCategoricalValue (shared vectors)", () => {
  const vectors = loadVectors();
  it("has at least one case per table and at least one negation case", () => {
    const tables = new Set(vectors.map((c) => c.table));
    expect(tables).toEqual(new Set(["quoteType", "basis", "valuation", "vendorRole"]));
    expect(vectors.some((c) => c.name.includes("non-binding"))).toBe(true);
  });

  for (const testCase of vectors) {
    it(`${testCase.table}: ${testCase.name}`, () => {
      const table = TABLES[testCase.table];
      const actual = quoteSupportsCategoricalValue(
        testCase.quote,
        testCase.value,
        table,
        testCase.precedingContext ?? "",
      );
      expect(actual).toBe(testCase.expected);
    });
  }
});
