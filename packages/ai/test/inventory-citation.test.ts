import { readFileSync } from "node:fs";
import type { QuoteExtraction, QuoteInventoryItem } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { joinPages } from "../src/page-markers";
import { inventoryCitations } from "../src/verifiers/inventory-citation";
import { checkSpans } from "../src/verifiers/spans";

const quote: QuoteExtraction = JSON.parse(
  readFileSync(
    new URL("../../../schemas/fixtures/QuoteExtraction/binding-quote.json", import.meta.url),
    "utf8",
  ),
);
const examples: Array<{ pages: string[]; rows: QuoteInventoryItem[]; expected: boolean[] }> =
  JSON.parse(
    readFileSync(
      new URL("../../../schemas/vectors/inventory-citations.json", import.meta.url),
      "utf8",
    ),
  );
describe("inventory counts must come from their own complete rows", () => {
  it.each(examples)("checks the proposed text %#", ({ pages, rows, expected }) => {
    const facts = checkSpans({ ...quote, inventory: rows }, joinPages(pages)).filter((f) =>
      f.factPath.startsWith("inventory["),
    );
    expect(facts.map((f) => f.verified)).toEqual(expected);
  });
  it("rejects duplicate page numbers and excessive outputs", () => {
    expect(examples.length).toBeGreaterThanOrEqual(199);
    const text = "3 - Lamps",
      page = { page: 1, text };
    const row = { description: "Lamps", quantity: 3, span: { page: 1, quote: text } };
    expect(inventoryCitations([row], [page, page])).toEqual([false]);
    expect(inventoryCitations(Array(501).fill(row), [page]).every((x) => !x)).toBe(true);
  });
});
