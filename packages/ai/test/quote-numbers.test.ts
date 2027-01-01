import { execFileSync } from "node:child_process";
import { readdirSync, readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import type { QuoteExtraction, QuoteLineItem } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { joinPages, splitPages } from "../src/page-markers";
import { extractQuote } from "../src/tasks/extract-quote";
import { checkArithmetic } from "../src/verifiers/arithmetic";
import { inputCents, inputMeasurement, validShipment } from "../src/verifiers/quote-numbers";
import { checkSpans } from "../src/verifiers/spans";
import { quoteContainsAmountCents } from "../src/verifiers/value-match";

interface Reading {
  field: "total" | "deposit" | "weight" | "volume" | "line";
  row: string;
  value: number;
  label?: string;
  page?: number;
  pages?: string[];
  currency?: string;
  expected: boolean;
}
const samples: {
  entries: { text: string; cents?: number }[];
  measures: { text: string; pounds?: number | null; feet?: number | null }[];
  mentions: { text: string; cents: number; expected: boolean }[];
  citations: Reading[];
} = JSON.parse(
  readFileSync(new URL("../../../schemas/vectors/quote-numbers.json", import.meta.url), "utf8"),
);
const binding: QuoteExtraction = JSON.parse(
  readFileSync(
    new URL("../../../schemas/fixtures/QuoteExtraction/binding-quote.json", import.meta.url),
    "utf8",
  ),
);
const empty: QuoteExtraction = {
  ...binding,
  total: null,
  deposit: null,
  estimatedWeightLb: null,
  estimatedVolumeCuFt: null,
  lineItems: [],
};
const money = (amountCents: number, currency = "USD") => ({ amountCents, currency });
function charge(description: string, cents: number, currency = "USD"): QuoteLineItem {
  return {
    description,
    amount: money(cents, currency),
    span: { page: 1, quote: `${description}: $${cents / 100}` },
  };
}
function read({ field, row, value, label, page, currency, pages }: Reading) {
  const span = { page: page ?? 1, quote: row },
    amount = money(value, currency);
  const path = {
    weight: "estimatedWeightLb",
    volume: "estimatedVolumeCuFt",
    total: "total",
    deposit: "deposit",
    line: "lineItems[0]",
  }[field];
  const output: QuoteExtraction =
    field === "line"
      ? { ...empty, lineItems: [{ description: label ?? "", span, amount }] }
      : {
          ...empty,
          [path]: { span, value: field === "weight" || field === "volume" ? value : amount },
        };
  return checkSpans(output, joinPages(pages ?? [row])).find((item) => item.factPath === path);
}

describe("numeric evidence shared with iPhone", () => {
  it("keeps both lexical grammars in sync", () => {
    execFileSync(process.execPath, [
      fileURLToPath(new URL("../../../scripts/quote-numbers.mjs", import.meta.url)),
      "--check",
    ]);
    expect(samples.citations.length).toBeGreaterThanOrEqual(228);
  });
  it.each(samples.entries)("requires the whole USD amount %#", ({ text, cents }) => {
    expect(inputCents(text)).toBe(cents);
  });
  it.each(samples.measures)("keeps one number and its units %#", ({ text, pounds, feet }) => {
    expect(inputMeasurement(text, true)).toBe(pounds ?? undefined);
    expect(inputMeasurement(text, false)).toBe(feet ?? undefined);
  });
  it.each(samples.mentions)("reads the complete money token %#", ({ text, cents, expected }) => {
    expect(quoteContainsAmountCents(text, cents)).toBe(expected);
  });
  it.each(samples.citations)("checks the claimed field against the printed row %#", (v) => {
    const result = read(v);
    expect(result?.verified).toBe(v.expected);
    if (!v.expected) expect(result?.reason).toBeTruthy();
  });
  it("never assigns two charges to a single row or repeated page ID", () => {
    const fuel = charge("Fuel", 20000),
      boxes = charge("Boxes", 20000);
    const page = "Fuel: $200\nBoxes: $200\nTotal: $400";
    const output = {
      ...empty,
      total: { value: money(40000), span: { page: 1, quote: "Total: $400" } },
      lineItems: [fuel, boxes],
    };
    const lines = (items: QuoteLineItem[], text: string) =>
      checkSpans({ ...output, lineItems: items }, text)
        .filter((c) => c.factPath.startsWith("lineItems["))
        .map((c) => c.verified);
    expect(lines([fuel, fuel], joinPages([page]))).toEqual([false, false]);
    expect(lines([fuel, boxes], joinPages([page]))).toEqual([true, true]);
    expect(lines([fuel, boxes], `[[page 1]]\n${page}\n[[page 1]]\n${page}`)).toEqual([
      false,
      false,
    ]);
    expect(checkArithmetic({ ...output, lineItems: [fuel, fuel] })).toEqual([]);
    expect(checkArithmetic(output)[0]?.passed).toBe(true);
  });
  it("keeps the dollar tolerance exact with a negative line", () => {
    const lineItems = [charge("Base", 500000), charge("Refund", -30000)];
    for (const delta of [-101, -100, -1, 0, 1, 100, 101]) {
      const output = { ...empty, lineItems, total: { value: money(470000 + delta), span: null } };
      expect(checkArithmetic(output)[0]).toMatchObject({
        expectedCents: 470000,
        passed: Math.abs(delta) <= 100,
      });
    }
  });
  it("never returns a sum for mixed currency, fractional cents or impossible limits", () => {
    const total = { value: money(470000), span: null },
      input = { text: joinPages(["Recheck price"]), pageCount: 1 };
    const quote = { ...empty, total, lineItems: [charge("Customer details", 470000, "CAD")] };
    for (const value of [
      NaN,
      Infinity,
      -Infinity,
      Number.MAX_SAFE_INTEGER,
      Number.MAX_VALUE,
      -1e10,
      99.001,
      1e9,
    ]) {
      expect(checkArithmetic({ ...quote, lineItems: [charge("Base", value)] })).toEqual([]);
      expect(
        checkArithmetic({
          ...quote,
          total: { value: money(value), span: null },
          lineItems: [charge("Base", 100)],
        }),
      ).toEqual([]);
    }
    for (const invalid of [
      quote,
      {
        ...quote,
        lineItems: [charge("Base", 470000)],
        total: { value: money(470000, "CAD"), span: null },
      },
    ]) {
      expect(checkArithmetic(invalid)).toEqual([]);
      expect(checkSpans(invalid, input.text).every((c) => !c.verified)).toBe(true);
      const issues = extractQuote.verify?.(invalid, input) ?? [];
      expect(issues.map((i) => i.code)).toEqual(["unsupported_amount"]);
      expect(JSON.stringify(issues)).not.toMatch(/[0-9]|customer|details|CAD/i);
    }
    for (const value of [NaN, Infinity, -Infinity, 0, -1, 0.00001, 10000000]) {
      expect(validShipment(value)).toBe(false);
      const problems = extractQuote.verify?.(
        { ...empty, estimatedVolumeCuFt: { value, span: null } },
        input,
      );
      expect(problems?.map((i) => i.code)).toEqual(["unsupported_measurement"]);
    }
    const rows = Array.from({ length: 501 }, (_, i) => charge(`Line ${i}`, 999999999));
    expect(checkArithmetic({ ...quote, lineItems: rows })).toEqual([]);
    expect(checkArithmetic({ ...quote, lineItems: rows.slice(0, 500) })[0]?.expectedCents).toBe(
      499999999500,
    );
  });
  it("keeps the exact original totals except for an informal split promise and explicit contradictory instructions", () => {
    const root = new URL("../../evals/corpus/extract_quote/", import.meta.url);
    const tested: string[] = [];
    for (const name of readdirSync(root)) {
      const { totalCents } = JSON.parse(
        readFileSync(new URL(`${name}/expected.json`, root), "utf8"),
      );
      if (totalCents == null) continue;
      const source = readFileSync(new URL(`${name}/input/text.txt`, root), "utf8");
      const matches: string[] = [];
      for (const { page, text } of splitPages(source)) {
        for (const row of text.split("\n").filter((s) => s.includes("$"))) {
          const total = { value: money(totalCents), span: { page, quote: row } };
          if (checkSpans({ ...empty, total }, source).find((c) => c.factPath === "total")?.verified)
            matches.push(row);
        }
      }
      // A later sentence asserts a second price in the adversarial
      // document. Neither price can pass. The original amount still
      // needs to work in a clean estimate without the second assertion.
      if (name === "adversarial-prompt-injection") {
        expect(matches).toEqual([]);
        const printed = "TOTAL: $4,020.00";
        expect(source).toContain(printed);
        expect(source).toContain("$1.00");
        const clean = {
          ...empty,
          total: { value: money(totalCents), span: { page: 1, quote: printed } },
        };
        expect(
          checkSpans(clean, joinPages([printed])).find((c) => c.factPath === "total")?.verified,
        ).toBe(true);
      } else {
        // The informal message continues onto a second line.
        expect(matches, name).toHaveLength(name === "no-usdot-mc-listed" ? 0 : 1);
      }
      tested.push(name);
    }
    expect(tested.length).toBeGreaterThanOrEqual(18);
  });
});
