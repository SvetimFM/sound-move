import assert from "node:assert/strict";
import test from "node:test";
import * as Clock from "../src/clockbook.mjs";
import * as Crew from "../src/crew.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as U from "../src/ui.mjs";
import { withHourlyEntries } from "./family.mjs";
import { dataFor, reopen } from "./helpers.mjs";

const first = new Date("2028-03-15T10:00:21-07:00");
const now = new Date("2028-03-15T11:01:05-07:00");
const view = (panel) => U.content(F.sheet(panel));
const values = {
  outside: "0",
  drive: "exclude",
  wait: "unknown",
  chargedAmount: "321.98",
  checkedRate: true,
};
const step = (b, panel, act, extra = "", data = {}) =>
  Clock.step(b, panel, act, extra, dataFor(data), now);
const source = (b) => E.crewRates(b, b.shifts[0].shift);
const prompt = (b) => step(b, Clock.details(b, b.shifts[0]), "rate", source(b)[0].id).panel;

function log(part = "pickup") {
  const b = E.parseBook(withHourlyEntries());
  const row = E.startCrew(b, Crew.stamp("work", first), part);
  const after = E.editCrew(row, row.shifts[0], { type: "mark", mark: Crew.stamp("end", now) }, now);
  return E.editCrew(
    after,
    after.shifts[0],
    {
      type: "details",
      part,
      offerId: null,
      bill: { ...Crew.blank(), chargedAmount: E.readUSD("321.98"), drive: "exclude" },
    },
    now,
  );
}
function recheck(b, option = "Rental with help") {
  const original = b.planning.costs[1];
  const form = F.record("costOption", b, original.id, "");
  const data = { title: option, method: "rental", again: true };
  for (const id of original.sheet.reservationIds) data[`booking-${id}`] = true;
  return E.update(b, (n) => form.apply(n, dataFor(data)));
}

test("the resident reviews an exact hourly line and supplies the actual worker count", () => {
  const saved = log();
  assert.deepEqual(source(saved), []);
  const b = recheck(saved);
  const pending = prompt(b),
    summary = view(pending);
  const rates = source(b);
  assert.equal(rates.length, 1);
  const line = rates[0];
  assert.equal(line.title, "2 · Rental with help · line 4");
  assert.deepEqual(line.terms, {
    minimum: 65,
    basis: "worker",
    rate: { amountCents: 5537, currency: "USD" },
    increment: null,
    recording: "nearest",
  });
  assert.match(
    summary,
    /Loading · Each worker per hour · \$55.37 · Nearest 15 minutes · Minimum 65 min/,
  );
  assert.match(summary, /name="workers"[^>]*value=""/);
  assert.match(summary, /name="outside"[^>]*value=""/);
  assert.match(summary, /321.98/);
  assert.doesNotMatch(summary, /null|undefined|180.00|2 at this rate|checkedRate"[^>]*checked/);
  assert.match(view(Clock.details(b, b.shifts[0])), /Use an hourly rate from planning/);
  assert.deepEqual(source(reopen(b)), []);
  const original = E.serialize(b);
  for (const [key, val] of Object.entries({
    minimum: 0,
    part: "pickup",
    basis: "worker",
    rate: "55.37",
    increment: 15,
    offerId: b.selected,
    recording: "nearest",
  })) {
    assert.throws(() => step(b, pending, "save", "", { ...values, [key]: val }), /Reopen/);
  }
  assert.throws(
    () => step(b, pending, "save", "", { ...values, checkedRate: false }),
    /written terms/,
  );
  const hidden = Clock.termsAction(dataFor(values), line);
  hidden.bill.minimum = 0;
  assert.throws(() => E.editCrew(b, b.shifts[0], hidden), /worksheet or move changed/);
  const variable = step(b, pending, "save", "", { ...values, varies: true });
  assert.equal(Crew.review(variable.next.shifts[0].shift).price, null);
  const partial = step(b, pending, "save", "", values);
  assert.equal(Crew.review(partial.next.shifts[0].shift).price, null);
  const chosen = step(b, pending, "save", "", { ...values, workers: 3 });
  assert.equal(E.serialize(b), original);
  const active = chosen.next.shifts[0].shift;
  assert.deepEqual(active.marks, b.shifts[0].shift.marks);
  assert.equal(active.part, "pickup");
  assert.equal(active.offerId, null);
  assert.equal(active.bill.chargedAmount.amountCents, 32198);
  const review = Crew.review(active);
  assert.deepEqual(review.price.cents, [17995, 17996]);
  assert.match(view(chosen.panel), /\$179\.95–\$179\.96/);
  assert.doesNotMatch(view(chosen.panel), /Use an hourly rate from planning/);
  const message = Clock.requestText(review, { comparison: true, billed: true, observed: true });
  assert.doesNotMatch(message, /Rental with help/);
  assert.doesNotMatch(U.content(Clock.paper(chosen.next.shifts[0])), /Rental with help/);
  const { shifts: _, ...before } = b,
    { shifts: __, ...after } = chosen.next;
  assert.deepEqual(before, after);
  assert.deepEqual(reopen(chosen.next).shifts[0].shift, active);
});

test("a different stage, range, minimum, version or recalculated worksheet cannot be substituted", () => {
  const b = recheck(log("delivery"));
  const line = source(b)[0];
  assert.equal(line.terms.basis, "crew");
  assert.equal(line.terms.rate.amountCents, 18000);
  assert.equal(line.terms.minimum, 60);
  const preview = prompt(b);
  assert.doesNotMatch(view(preview), /name="workers"|name="varies"/);
  const price = step(b, preview, "save", "", values);
  assert.deepEqual(Crew.review(price.next.shifts[0].shift).price.cents, [18000, 18000]);
  assert.throws(() => step(b, preview, "save", "", { ...values, workers: 3 }), /worker/);
  const modified = recheck(b, "Similar terms");
  assert.throws(() => step(modified, preview, "save", "", values), /worksheet or move/);
  const stale = E.update(b, (n) => {
    n.profile.toCity = "Seattle";
  });
  assert.deepEqual(source(stale), []);
  const back = E.update(stale, (n) => {
    n.profile.toCity = b.profile.toCity;
  });
  assert.deepEqual(source(back), []);
  for (const patch of [
    { rateHigh: E.readUSD("188.00") },
    { part: "unpacking" },
    { category: "travel" },
  ]) {
    const c = E.update(b, (n) => Object.assign(n.planning.costs[1].sheet.lines[4], patch));
    assert.deepEqual(source(c), []);
  }
  for (const patch of [
    { minimum: 0 },
    { rate: E.readUSD("165.00") },
    { basis: "crew" },
    { recording: "minute" },
  ]) {
    const c = E.update(b, (n) => Object.assign(n.shifts[0].shift.bill, patch));
    assert.deepEqual(source(c), []);
  }
  const linked = E.update(b, (n) => {
    n.shifts[0].shift.offerId = n.selected;
  });
  assert.ok(linked.selected);
  assert.deepEqual(source(linked), []);
  const other = E.update(b, (n) => {
    n.planning.costs.splice(1, 1);
  });
  assert.throws(() => step(other, preview, "save", "", values), /worksheet or move/);
  const erased = E.update(price.next, (n) => {
    n.planning.costs.splice(1, 1);
  });
  assert.deepEqual(erased.shifts, price.next.shifts);
  const unchanged = E.update(b, () => {});
  assert.deepEqual(step(unchanged, preview, "save", "", values).next.shifts, price.next.shifts);
});

test("minute and custom round up rules stay distinct. Two lines with one title stay numbered", () => {
  const b = recheck(log());
  const c = E.update(b, (n) => {
    const sheet = n.planning.costs[1].sheet;
    const row = sheet.lines[3];
    sheet.lines.push({ ...row, basis: "worker_time", increment: 1 });
    sheet.lines.push({ ...row, basis: "worker_time", increment: 30, minimum: 90 });
  });
  const choices = source(c);
  assert.deepEqual(
    choices.map((r) => r.terms.recording),
    ["nearest", "minute", "up"],
  );
  assert.deepEqual(
    choices.map((r) => r.terms.increment),
    [null, null, 30],
  );
  assert.equal(new Set(choices.map((r) => r.title)).size, 3);
  const original = Clock.details(c, c.shifts[0]);
  assert.match(view(original), /Round up in 30-minute steps/);
  assert.match(view(original), /By the minute/);
  const up = step(c, original, "rate", choices[2].id).panel;
  const actual = step(c, up, "save", "", { ...values, workers: 1 });
  const bill = actual.next.shifts[0].shift.bill;
  assert.equal(bill.increment, 30);
  assert.equal(bill.minimum, 90);
});
