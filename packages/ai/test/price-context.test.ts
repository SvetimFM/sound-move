import { readFileSync } from "node:fs";
import type { QuoteExtraction } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import { joinPages } from "../src/page-markers";
import { extractQuote } from "../src/tasks/extract-quote";
import { checkSpans } from "../src/verifiers/spans";

function examples<T>(name: string): T {
  return JSON.parse(
    readFileSync(new URL(`../../../schemas/vectors/${name}.json`, import.meta.url), "utf8"),
  );
}
const fixture: QuoteExtraction = JSON.parse(
  readFileSync(
    new URL("../../../schemas/fixtures/QuoteExtraction/binding-quote.json", import.meta.url),
    "utf8",
  ),
);
const base: QuoteExtraction = {
  ...fixture,
  total: null,
  deposit: null,
  estimatedWeightLb: null,
  estimatedVolumeCuFt: null,
  lineItems: [],
};
const price = (quote: string, page: number, amountCents: number) => ({
  span: { page, quote },
  value: { amountCents, currency: "USD" },
});
const t = "Total: $4,850",
  d = "Deposit: $200",
  first = `${t}\n${d}`;
const services =
  examples<{ row: string; label: string; cents: number; expected: boolean }[]>("price-services");

describe("competing prices on an estimate", () => {
  for (const name of ["agreement-prices", "price-context"]) {
    const groups = examples<Record<string, string[]>>(name);
    it(`checks all ${name} cases in both orders`, () => {
      expect(Object.values(groups).flat().length).toBeGreaterThanOrEqual(
        name === "price-context" ? 145 : 182,
      );
      for (const [field, lines] of Object.entries(groups)) {
        for (const clause of lines) {
          for (const page of [1, 2]) {
            const source = joinPages(page === 1 ? [first, clause] : [clause, first]);
            const checks = checkSpans(
              { ...base, total: price(t, page, 485000), deposit: price(d, page, 20000) },
              source,
            );
            for (const key of ["total", "deposit"]) {
              const result = checks.find((c) => c.factPath === key);
              expect(result?.verified, `${field} ${key} ${page} ${clause}`).toBe(
                !["both", key].includes(field),
              );
              if (!result?.verified) expect(result?.reason).toBeTruthy();
            }
          }
        }
      }
    });
  }
  it.each(services)(
    "checks the sign and role of a charge %#",
    ({ row, label, cents, expected }) => {
      const lineItems = [
        {
          description: label,
          span: { page: 1, quote: row },
          amount: { currency: "USD", amountCents: cents },
        },
      ];
      expect(
        checkSpans({ ...base, lineItems }, joinPages([row])).find(
          (c) => c.factPath === "lineItems[0]",
        )?.verified,
        row,
      ).toBe(expected);
    },
  );
  it("a contradiction can require a check without sending it to a repair step", () => {
    const input = {
      text: joinPages([first, "New price $6971 PrivateMarker. Sin depósito"]),
      pageCount: 2,
    };
    const output = { ...base, total: price(t, 1, 485000), deposit: price(d, 1, 20000) };
    const checks = checkSpans(output, input.text).filter((c) =>
      ["total", "deposit"].includes(c.factPath),
    );
    expect(checks).toHaveLength(2);
    expect(checks.every((c) => !c.verified)).toBe(true);
    expect(JSON.stringify(checks)).not.toMatch(/PrivateMarker|sin dep|6971/i);
    const issues = extractQuote.verify?.(output, input) ?? [];
    expect(JSON.stringify(issues)).not.toMatch(/PrivateMarker|sin dep|6971|4850/i);
  });
  it("still requires a qualified citation and an exact equation for the proposed total", () => {
    const equation = "Base: $5,000 + Credit: −$150 = Total: $4,850";
    const repeat = "Precio total: $4,850";
    const supported = (row: string, other: string) =>
      checkSpans({ ...base, total: price(row, 1, 485000) }, joinPages([row, other])).some(
        (c) => c.factPath === "total" && c.verified,
      );
    expect(supported(equation, repeat)).toBe(true);
    expect(supported(repeat, equation)).toBe(false);
    expect(supported(equation, "Precio corregido $5,800")).toBe(false);
    expect(supported(equation.replace("150", "149.99"), repeat)).toBe(false);
    expect(supported(equation.replace("Credit", "Anticipo"), repeat)).toBe(false);
    expect(supported(equation, "x".repeat(200001))).toBe(false);
    expect(supported(equation, `Total ${"x".repeat(300)}`)).toBe(false);
    expect(supported(equation, `Fine print${"\n".repeat(5001)}footer`)).toBe(false);
  });
});
