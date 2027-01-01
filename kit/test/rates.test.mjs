import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as W from "../src/rates.mjs";

const examples = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/moving-costs.json", import.meta.url), "utf8"),
);

test("56 independent cross-platform calculations and rejection cases", () => {
  assert.ok(examples.cases.length >= 56);
  for (const row of examples.cases) {
    const lines = row.lines.map((k) => examples.rates[k]);
    if (row.low !== undefined) {
      assert.deepEqual(W.total(lines), [row.low, row.high], row.name);
      assert.deepEqual(W.total(lines.toReversed()), [row.low, row.high], row.name);
      for (const line of lines) assert.ok(W.calculate(line).method.includes("$"));
    } else assert.throws(() => W.total(lines), row.name);
  }
});

test("calculation validates unknown fields, empty and fractional values before arithmetic", () => {
  const sample = examples.rates.workers;
  for (const change of [
    { extra: 4 },
    { part: ["trip"] },
    { count: "2" },
    { low: 0.25 },
    { minimum: null },
    { basis: "constructor" },
    { rateLow: { currency: "USD", amountCents: "5500" } },
    { rateHigh: { currency: "USD", amountCents: 5500, extra: "unreviewed" } },
    { count: Infinity },
    { high: Number.MAX_SAFE_INTEGER },
  ])
    assert.throws(() => W.calculate({ ...sample, ...change }));
  assert.equal(W.display(null), "No known prices");
  assert.equal(W.display([0, 0]), "$0.00");
  assert.equal(W.display([75134, 125012]), "$751.34–$1,250.12");
});

test("hourly charges never round a shift twice or multiply a combined rate by crew size", () => {
  for (let work = 1; work < 721; work++) {
    const charge = W.calculate({ ...examples.rates.crew, low: work, high: work }).cents;
    const low = Math.max(8, Math.floor((work + 14) / 15)) * 4375;
    const high = Math.max(8, Math.floor((work + 20 + 14) / 15)) * 4625;
    assert.deepEqual(charge, [low, high]);
  }
});

test("the billing distance prompt is independent of equipment mileage and only applies within Washington", () => {
  assert.match(W.questions("washington"), /55.*56/);
  assert.doesNotMatch(W.questions("washington", 55), /weight/);
  assert.doesNotMatch(W.questions("washington", 56), /hourly/);
  for (const route of ["interstate", "unknown", "other"])
    assert.doesNotMatch(W.questions(route, 45), /Washington|55/);
});
