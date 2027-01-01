import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Y from "../src/costs.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as Z from "../src/prices.mjs";
import * as W from "../src/rates.mjs";
import * as U from "../src/ui.mjs";
import { withHourlyEntries } from "./family.mjs";
import { dataFor, reopen } from "./helpers.mjs";

const file = (name) => readFileSync(new URL(`../../schemas/vectors/${name}.json`, import.meta.url));
const base = { basis: "crew_time", rateLow: "180", low: "61", travelLow: "0", minimum: "60" };
const calculate = (overrides) => W.calculate(Z.line(dataFor({ ...base, ...overrides })));

test("hourly shift rounding, minimums, extreme values and exact cross-shift totals", () => {
  const { rates, cases } = JSON.parse(file("hourly-recording"));
  assert.equal(cases.length, 127);
  for (const example of cases) {
    const entries = example.lines.map((name) => rates[name]);
    if (example.low === undefined) {
      assert.throws(() => W.total(entries), example.name);
    } else {
      assert.deepEqual(W.total(entries), [example.low, example.high], example.name);
      assert.deepEqual(W.total(entries.toReversed()), [example.low, example.high], example.name);
    }
  }
  for (let total = 1; total <= 1440; total++) {
    const result = calculate({ recording: "nearest", low: total, minimum: 1 });
    const rounded = Math.floor(total / 15) * 15 + (total % 15 >= 8 ? 15 : 0);
    assert.deepEqual(result.shift.recorded, [rounded, rounded]);
    assert.deepEqual(result.shift.billed, [Math.max(rounded, 1), Math.max(rounded, 1)]);
  }
});

test("an hour of service needs a written method, with no hidden carryover", () => {
  for (const patch of [
    {},
    { recording: "unknown" },
    { recording: "up" },
    { recording: "up", increment: 1 },
    { recording: "nearest", increment: 15 },
    { recording: "minute", increment: 1 },
    { recording: "nearest", minimum: 0, low: "7" },
    { basis: "crew_quarter", recording: "nearest" },
    { basis: "worker_time", recording: "nearest" },
    { basis: "crew_time", recording: "nearest", count: 3 },
  ])
    assert.throws(() => calculate(patch));
  assert.throws(() => Z.line(dataFor({ basis: "fixed", recording: "nearest", rateLow: 10 })));
  for (const [recording, minutes] of [
    ["nearest", 60],
    ["minute", 61],
    ["up", 75],
  ]) {
    const settings = recording === "up" ? { recording, increment: 15 } : { recording };
    const result = calculate(settings);
    assert.equal(result.shift.recording, recording);
    assert.ok(result.method.includes(`${minutes} billed min`));
    assert.deepEqual(result.cents, [300 * minutes, 300 * minutes]);
    assert.deepEqual(calculate({ ...settings, basis: "worker_time", count: 3 }).cents, [
      900 * minutes,
      900 * minutes,
    ]);
  }
  assert.deepEqual(calculate({ recording: "nearest", minimum: 65 }).shift.billed, [65, 65]);
  assert.deepEqual(
    calculate({ recording: "nearest", travelLow: 6, travelHigh: 7 }).shift.billed,
    [60, 75],
  );
  assert.deepEqual(
    calculate({ recording: "nearest", low: 22, travelLow: 22, minimum: 0 }).shift.billed,
    [45, 45],
  );
});

test("editing reopens the cost area while both kinds of hourly rate survive the browser and iOS file", () => {
  const book = E.parseBook(withHourlyEntries());
  const bytes = file("seattle-hourly");
  assert.deepEqual(E.parseBytes(bytes), book);
  const r = Z.costs(book)[1];
  assert.ok(!r.sheet.aligned && !r.sheet.checked.includes("labor"));
  assert.ok(r.sheet.checked.includes("travel"));
  assert.deepEqual(W.total(r.sheet.lines), [63736, 98535]);
  assert.equal(Z.review(book, r).comparable, null);
  const copy = reopen(book);
  const rows = Z.costs(copy)[1];
  for (const [index, unit] of [
    [3, "worker_time"],
    [4, "crew_time"],
  ]) {
    const line = rows.sheet.lines[index];
    assert.equal(W.unit(line.basis), unit);
    assert.equal(W.rule(line), "nearest");
    assert.equal(line.increment, 15);
    const form = U.content(F.sheet(F.record("rate", copy, r.id, String(index))));
    assert.match(form, /value="nearest" selected/);
    assert.ok(form.includes(`value="${unit}" selected`));
    assert.doesNotMatch(form, /name="increment"/);
  }
  const old = E.parseBytes(file("seattle-planner"));
  for (const [index, rule] of [
    [3, "up"],
    [4, "minute"],
  ]) {
    const form = U.content(F.sheet(F.record("rate", old, r.id, String(index))));
    assert.ok(form.includes(`value="${rule}" selected`));
    assert.equal(form.includes('name="increment"'), rule === "up");
  }
  const forged = JSON.parse(bytes);
  forged.planning.costs[1].sheet.lines[4].increment = 10;
  assert.throws(() => E.parseBook(JSON.stringify(forged)));
});

test("local rate questions stay separate from hired labor and interstate guidance", () => {
  for (const distance of ["", "55", "0", "55.2"]) {
    const body = U.content(Y.guidance("washington", distance));
    assert.match(body, /nearest 15 minutes/);
    assert.match(body, /overtime/);
    assert.match(body, /utc\.wa\.gov\/MovingCompanies/);
    assert.match(body, /labor-only/);
    assert.ok(!body.includes("$"));
  }
  for (const [route, miles] of [
    ["washington", "56"],
    ["interstate", "12"],
    ["other_state", "1"],
    ["unknown", ""],
  ]) {
    assert.doesNotMatch(U.content(Y.guidance(route, miles)), /nearest 15|overtime|MovingCompanies/);
  }
});
