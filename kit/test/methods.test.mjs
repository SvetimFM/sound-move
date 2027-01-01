import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as O from "../src/methods.mjs";
import * as P from "../src/pages.mjs";
import * as Z from "../src/prices.mjs";
import * as W from "../src/rates.mjs";
import * as R from "../src/records.mjs";
import * as U from "../src/ui.mjs";
import { decided, fields } from "./decisions.mjs";
import { familyMove } from "./family.mjs";
import { apply, dataFor, guide, reopen, sheet, show } from "./helpers.mjs";

const vector = (name) =>
  JSON.parse(readFileSync(new URL(`../../schemas/vectors/${name}.json`, import.meta.url), "utf8"));
const edit = (b) => ({
  ...b.profile,
  pickup: b.profile.pickupOn,
  delivery: b.profile.deliveryOn,
  pickupOn: undefined,
  deliveryOn: undefined,
});
const plan = (answer) => ({ ...fields, ...answer });
const status = (b, answers) => {
  const state = F.record("ways", b).ways(dataFor(answers));
  return [state.status, state.rows, state.consequence].map(U.content).join(" ");
};

test("native and offline comparisons agree on 36 independent planning cases", () => {
  const cases = vector("moving-methods");
  assert.equal(cases.length, 36);
  for (const row of cases) {
    const a = { ...O.blank(), ...row };
    let invalid = false;
    try {
      a.budget = E.readUSD(row.budget ?? "");
    } catch {
      invalid = true;
      a.budget = null;
    }
    const result = O.compare(a, row.prices ?? [], { ...row, invalid });
    assert.equal(result.reason, row.reason, row.name);
    assert.equal(result.focus, row.focus, row.name);
    if (row.limit)
      assert.equal(result.rows.find((r) => r.method === "rental").limit, row.limit, row.name);
  }
});
test("all 243 combinations keep open answers distinct from explicit limits", () => {
  for (let i = 0; i < 243; i++) {
    const a = O.blank();
    for (const [pos, key] of O.ANSWERS.entries())
      a[key] = [false, null, true][Math.floor(i / 3 ** pos) % 3];
    const r = O.compare(a, []).rows;
    const blocked = (k) => r.find((o) => o.method === k).blocked.length > 0;
    assert.equal(blocked("professional"), false);
    assert.equal(blocked("self_move"), a.canDrive === false || a.vehicle === false);
    assert.equal(blocked("rental"), a.canDrive === false);
    assert.equal(blocked("container"), a.placement === false);
    assert.equal(r.find((o) => o.method === "container").open.length, a.placement === null ? 1 : 0);
  }
});
test("a saved choice round trips and a private spending limit stays out of calendars and printed sheets", () => {
  const b = decided(),
    v = vector("seattle-choices");
  assert.equal(v.format, R.DECISIONS);
  assert.deepEqual(JSON.parse(E.serialize(b)), v);
  assert.deepEqual(reopen(b), b);
  assert.equal(b.choices.budget.amountCents, 279649);
  assert.deepEqual(
    E.tasks(b)
      .filter((t) => t.key.startsWith("plan-") && t.done)
      .map((t) => t.key)
      .sort(),
    ["plan-load", "plan-pack"],
  );
  for (const type of ["plan", "costs", "labels", "movers", "money", "truck"])
    assert.doesNotMatch(U.content(P.paper(b, type)), /2,?796|279649|budget/i);
  // Compare all fields except each randomly generated event UUID, which
  // can contain the four digits of the budget by coincidence.
  const publicFields = (move) => {
    const calendar = E.calendar(move, new Date("2028-01-01T00:00:00Z"));
    const lines = calendar.split("\r\n");
    const ids = lines.filter((line) => line.startsWith("UID:"));
    assert.equal(ids.length, E.calendarRows(move).length);
    assert.ok(ids.length);
    for (const id of ids)
      assert.match(
        id,
        /^UID:[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}@homer\.invalid$/,
      );
    return lines.filter((line) => !line.startsWith("UID:")).join("\r\n");
  };
  const withoutBudget = E.update(b, (n) => {
    n.choices.budget = null;
  });
  assert.equal(publicFields(b), publicFields(withoutBudget));
  assert.doesNotMatch(publicFields(b), /2,?796|279649|budget/i);
  assert.match(sheet("ways", b), /2796\.49/);
  for (const name of ["plan", "transport", "costs"])
    assert.match(show(b, name), /Compare ways to move/);
  for (const [old, wire] of [
    [E.blank(), E.VERSION],
    [guide(), R.VERSION],
    [E.parseBook(familyMove()), R.PLANNER],
  ]) {
    assert.equal(JSON.parse(E.serialize(old)).format, wire);
    assert.deepEqual(reopen(old), old);
    const start = apply(old, "ways", plan({ budget: "0" }));
    assert.equal(reopen(start).choices.budget.amountCents, 0);
  }
});
test("only a compatible explicit choice can release the selected offer, including via Edit move", () => {
  const b = decided(),
    start = E.serialize(b);
  const rental = plan({ method: "rental", canDrive: "yes" });
  assert.match(status(b, rental), /clears the selected offer/);
  assert.throws(() => apply(b, "ways", rental), /Confirm clearing/);
  assert.throws(() => apply(b, "ways", { ...rental, canDrive: "no", release: true }), /conflicts/);
  assert.throws(() => apply(b, "profile", { ...edit(b), method: "rental" }), /Confirm clearing/);
  assert.throws(
    () => apply(b, "profile", { ...edit(b), method: "rental", release: true }),
    /conflicts/,
  );
  assert.throws(() => apply(b, "ways", plan({ budget: "22.000" })), /USD/);
  assert.equal(E.serialize(b), start);
  const switched = reopen(apply(b, "ways", { ...rental, release: true }));
  assert.equal(switched.profile.method, "rental");
  assert.equal(switched.selected, null);
  assert.deepEqual(switched.entries, b.entries);
  assert.deepEqual(switched.offers, b.offers);
  assert.deepEqual(switched.bookings, b.bookings);
  assert.deepEqual(switched.worksheets.reservations, b.worksheets.reservations);
  assert.equal(switched.done.length, 0);
  assert.ok(E.tasks(switched).some((t) => t.key === "plan-load" && !t.done));
  assert.equal(E.priority(switched).section, "truck");
});
test("a changed home or packing requirement reopens tasks, a budget change alone keeps them", () => {
  const b = decided();
  for (const change of [{ toCity: "Kent" }, { differentSites: true }]) {
    const m = apply(b, "profile", { ...edit(b), ...change });
    assert.equal(m.choices.placement, null);
    assert.equal(m.done.length, 0);
    assert.ok(m.planning.costs.every((v) => v.changed.includes("trip")));
  }
  const another = apply(b, "ways", plan({ packing: "mover" }));
  assert.equal(another.done.length, 0);
  assert.ok(!E.tasks(another).some((t) => t.key === "supplies"));
  assert.ok(E.tasks(another).some((t) => t.key === "plan-pack" && !t.done));
  const same = apply(b, "ways", plan({ budget: "" }));
  assert.equal(same.choices.budget, null);
  assert.deepEqual(same.done, b.done);
  const pending = apply(
    E.blank(),
    "ways",
    plan({ method: "self_move", canDrive: "", vehicle: "" }),
  );
  const keys = E.tasks(pending).map((t) => t.key);
  for (const k of ["plan-driver", "plan-vehicle", "plan-days", "plan-pack", "plan-load"])
    assert.ok(keys.includes(k));
});
test("malformed choices and fabricated acknowledgements cannot enter a move", () => {
  const saved = vector("seattle-choices");
  for (const mutate of [
    (o) => {
      o.choices.extra = true;
    },
    (o) => {
      delete o.choices.vehicle;
    },
    (o) => {
      o.choices.budget.amountCents = -1;
    },
    (o) => {
      o.choices.budget.amountCents = 1000000000;
    },
    (o) => {
      o.choices.firmDays = 1;
    },
    (o) => {
      o.choices.hiredLoading = "no";
    },
    (o) => {
      o.choices.budget.currency = "CAD";
    },
    (o) => {
      o.choices.packing = "none";
    },
    (o) => {
      o.move.done.push("plan-driver");
    },
    (o) => {
      o.move.profile.method = "rental";
      o.move.selected = null;
    },
    (o) => {
      o.format = R.PLANNER;
    },
    (o) => {
      o.move.choices = o.choices;
      delete o.choices;
    },
  ]) {
    const obj = structuredClone(saved);
    mutate(obj);
    assert.throws(() => E.parseBook(JSON.stringify(obj)));
  }
});
test("worksheet pricing is live, incomplete after a scope change and pending review after a reopen", () => {
  let b = apply(E.blank(), "profile", {
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Everett",
    toState: "WA",
    method: "rental",
    pickup: "2028-05-02",
  });
  b = apply(b, "list", { type: "item", room: "Hall", lines: "Lamp" });
  const answers = plan({
    method: "rental",
    canDrive: "yes",
    priority: "cost",
    packing: "household",
    hiredLoading: "",
    firmDays: "",
    budget: "50",
  });
  b = apply(b, "ways", answers);
  b = apply(b, "costOption", { method: "rental", title: "Weekend" });
  const id = Z.costs(b)[0].id;
  b = apply(
    b,
    "rate",
    { basis: "fixed", category: "transport", part: "whole_move", rateLow: "60" },
    id,
  );
  b = apply(
    b,
    "coverage",
    { ...Object.fromEntries(Object.keys(W.AREAS).map((k) => [k, true])), aligned: true },
    id,
  );
  assert.match(status(b, answers), /Weekend · \$60\.00/);
  assert.match(status(b, answers), /above your limit/);
  assert.match(status(b, { ...answers, budget: "60" }), /Within your limit/);
  assert.match(status(reopen(b), answers), /Recheck this imported/);
  for (const change of [{ packing: "mover" }, { hiredLoading: "yes" }, { firmDays: "yes" }]) {
    const input = { ...answers, ...change };
    assert.doesNotMatch(status(b, input), /60\.00/);
    const after = apply(b, "ways", input);
    assert.equal(Z.review(after, Z.costs(after)[0]).comparable, null);
  }
  const keep = apply(b, "ways", { ...answers, budget: "60.00" });
  assert.deepEqual(Z.review(keep, Z.costs(keep)[0]).comparable, [6000, 6000]);
});
