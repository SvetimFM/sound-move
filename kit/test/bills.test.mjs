import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import * as J from "../src/bills.mjs";
import { BILL_QUESTIONS, LINKS } from "../src/cautions.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, reopen, show } from "./helpers.mjs";

const time = "2026-12-26T10:55";
const figures = { bill: "7250", credit: "200", requested: "7050" };
const approvals = Object.fromEntries(BILL_QUESTIONS.map((q) => [`confirm-${q.key}`, true]));
function trip(toState = "WA", kind = "agreed", change = {}) {
  const b = E.blank();
  b.profile.fromState = "WA";
  b.profile.toState = toState;
  b.stage = "delivery";
  const terms = {
    ...E.terms("Fictional firm"),
    written: true,
    surveyed: true,
    quoteType: "nonbinding",
    identifier: toState === "WA" ? "HG12345" : "USDOT 12345",
    role: "carrier",
    total: E.amount(485000),
    deposit: E.amount(10000),
    terms: "Sensitive note",
    ...change,
  };
  const before = E.make({ kind: "estimate", terms, baselineId: null });
  const selected = E.make({ kind, terms: { ...terms }, baselineId: before.id });
  b.offers.push(before, selected);
  b.selected = selected.id;
  b.entries.push(
    ...[
      ["payment", 25000, before.id],
      ["refund", 5000, selected.id],
      ["payment", 100000, null],
      ["extra_requested", 240000, selected.id],
      ["expense", 1250, null],
    ].map(([kind, cents, offerId]) =>
      E.make({ kind, amount: E.amount(cents), reason: "Private receipt", offerId }),
    ),
  );
  return apply(
    b,
    "check",
    {
      result: "matched",
      registeredName: terms.vendor,
      registration: terms.identifier,
      authority: "carrier_active",
      phoneOffered: "206-555-0152",
      phoneListed: "1 (206) 555-0152",
      callback: "confirmed",
    },
    b.selected,
    "company",
  );
}
const render = (v) => U.content(v);

test("shared invoice cases preserve missing, zero, fractional cents and invalid USD", () => {
  const v = JSON.parse(
    readFileSync(new URL("../../schemas/vectors/delivery-bill.json", import.meta.url), "utf8"),
  );
  assert.ok(v.cases.length >= 27 && v.examples.length >= 11);
  for (const [i, row] of v.cases.entries()) {
    if (row.entry === "invalid") {
      assert.throws(() => J.compare(row, row.linked), /USD/);
      continue;
    }
    const result = J.compare(row, row.linked);
    for (const key of ["entry", "net", "difference", "creditDifference"])
      assert.equal(result[key], row[key] ?? null, `row ${i} ${key}`);
    assert.doesNotMatch(J.readBack(result), /110%/);
  }
  for (const { estimate, gross, ...expected } of v.examples)
    assert.deepEqual(J.interval(estimate, gross), expected);
  for (const invalid of [0, -1, 1.25, 1e9, NaN, Infinity, Number.MAX_SAFE_INTEGER]) {
    assert.equal(J.interval(invalid, 1000), null);
    assert.equal(J.interval(1000, invalid), null);
  }
});

test("an entire bill is distinct from the new request, linked payments and extra entries", () => {
  for (const state of ["WA", "OR"]) {
    const b = trip(state);
    const snapshot = E.serialize(b);
    assert.equal(J.obstacle(b), null);
    const s = J.sheet(b);
    const body = render(F.sheet(s));
    assert.ok(body.includes(state === "WA" ? LINKS.localEstimate : LINKS.federalEstimate));
    assert.doesNotMatch(body, /110%/);
    assert.ok(show(b, "money").includes('data-act="bill"'));
    const html = render(s.bill(dataFor(figures)));
    assert.match(html, /\$7,050\.00/);
    assert.match(html, /\$200\.00/);
    assert.match(html, /1 other payment/);
    assert.doesNotMatch(html, /Private receipt|Sensitive note|HG12345|USDOT 12345|2,400|110%/);
    const all = dataFor({ ...figures, ...approvals });
    for (const key of Object.keys(approvals)) {
      const missing = dataFor({ ...figures, ...approvals, [key]: false });
      assert.equal(render(s.example(missing)), "");
    }
    const reference = render(s.example(all, b));
    assert.match(reference, /110% arithmetic/);
    assert.match(reference, /\$5,335\.00/);
    assert.match(reference, /\$1,915\.00 above/);
    assert.doesNotMatch(reference, /2,400|owe \$|pay \$/i);
    assert.equal(E.serialize(b), snapshot);
    assert.doesNotMatch(
      render(s.example(dataFor({ ...figures, ...approvals, bill: "7250.01" }))),
      /110%/,
    );
    assert.doesNotMatch(render(s.example(all, reopen(b))), /110%/);
    s.reset();
    assert.doesNotMatch(render(s.example(all)), /110%/);
    for (const change of [
      { credit: "0" },
      { requested: "7300" },
      { credit: "" },
      { credit: "7250.01" },
      { bill: "" },
    ]) {
      assert.doesNotMatch(render(s.bill(dataFor({ ...figures, ...change }))), /confirm-trip/);
      assert.doesNotMatch(render(s.example(all)), /110%/);
    }
  }
});

test("a new office, changed total, expired check or unreviewed file invalidates a release comparison", () => {
  const b = trip();
  const s = J.sheet(b);
  const all = dataFor({ ...figures, ...approvals });
  s.bill(all);
  assert.match(render(s.example(all)), /110%/);
  const later = new Date(Date.now() + 31 * 86400000);
  assert.equal(J.obstacle(b, later), "company");
  assert.doesNotMatch(render(s.example(all, b, later)), /110%/);
  assert.equal(J.obstacle(reopen(b)), "company");
  const second = apply(
    b,
    "check",
    {
      result: "discrepancy",
      registeredName: "Fictional firm",
      registration: "HG12345",
      authority: "carrier_active",
      phoneOffered: "206-555-0152",
      phoneListed: "206-555-0180",
      callback: "denied",
    },
    b.selected,
    "company",
  );
  assert.equal(J.obstacle(second), "company");
  assert.doesNotMatch(render(s.example(all, second)), /110%/);
  const revised = E.update(b, (n) => {
    n.offers.push(
      E.make({
        kind: "proposed",
        baselineId: n.selected,
        terms: { ...E.chosen(n).terms, total: E.amount(500000) },
      }),
    );
  });
  assert.equal(J.obstacle(revised), "revision");
  E.chosen(b).terms.total = E.amount(499000);
  assert.equal(J.obstacle(b), "revision");
  assert.doesNotMatch(render(s.example(all)), /110%/);
});

test("no price rule for other trips, missing goods, changed volume, broker or uncertain paperwork", () => {
  for (const [terms, key] of [
    [{ quoteType: "binding" }, "pricing"],
    [{ quoteType: "unknown" }, "pricing"],
    [{ quoteType: "binding_not_to_exceed" }, "pricing"],
    [{ quoteType: "hourly" }, "pricing"],
    [{ cashOnly: true }, "paper"],
    [{ blankFields: true }, "paper"],
    [{ written: false }, "agreement"],
    [{ total: null }, "agreement"],
    [{ total: E.amount(0) }, "agreement"],
    [{ carrier: "Someone else" }, "company"],
  ])
    assert.equal(J.obstacle(trip("WA", "agreed", terms)), key);
  assert.equal(J.obstacle(trip("WA", "estimate")), "agreement");
  const b = trip();
  const updated = (fn) => {
    const copy = structuredClone(b);
    fn(copy);
    return J.obstacle(copy);
  };
  assert.equal(
    updated((n) => {
      n.profile.method = "rental";
    }),
    "service",
  );
  assert.equal(
    updated((n) => {
      n.profile.fromState = "";
    }),
    "route",
  );
  assert.equal(
    updated((n) => {
      n.profile.fromState = "CA";
      n.profile.toState = "CA";
    }),
    "route",
  );
  assert.equal(
    updated((n) => {
      E.chosen(n).terms.role = "broker";
    }),
    "company",
  );
  for (const stage of ["pickup", "transit", "planning", "closed"])
    assert.equal(
      updated((n) => {
        n.stage = stage;
      }),
      "stage",
    );
  const next = apply(
    b,
    "entry",
    { time, offerId: b.selected, kind: "extra_requested", amount: "2400", volumeCuFt: "1700" },
    "extra_requested",
  );
  assert.equal(J.obstacle(next), "scope");
  const item = E.make({ label: "Bag", room: "Bedroom", box: null, disposition: "move" });
  for (const status of ["missing", "damaged", "withheld", "received"])
    assert.equal(
      updated((n) => {
        n.items.push(
          item,
          E.make({ label: "Books", room: "Bedroom", box: null, disposition: "move" }),
        );
        n.conditions.push(
          E.make({ status, subjectId: item.id, offerId: b.selected, detail: null }),
        );
      }),
      "cargo",
    );
});

test("public help compares a bill with no saved agreement and never substitutes a blank", () => {
  const b = E.blank();
  const before = E.serialize(b);
  const s = J.sheet(b);
  assert.ok(render(F.sheet(F.contacts(b))).includes('data-act="bill"'));
  assert.throws(() => s.bill(dataFor({})), /one figure/);
  const partial = render(s.bill(dataFor({ bill: "700", requested: "2400" })));
  assert.match(partial, /Unknown amounts/);
  assert.doesNotMatch(partial, /Full bill less|110%|\$0\.00/);
  const complete = render(s.bill(dataFor({ bill: "700", credit: "0", requested: "720" })));
  assert.match(complete, /\$20\.00 more/);
  assert.doesNotMatch(complete, /110%/);
  assert.equal(E.serialize(b), before);
});

test("a rehearsal file starts unverified and supports a separate fictional callback", () => {
  const b = E.parseBook(readFileSync(new URL("../samples/delivery.json", import.meta.url), "utf8"));
  assert.ok(b.demo);
  assert.equal(J.obstacle(b), "company");
  assert.deepEqual(E.balance(b), {
    reference: 485000,
    paid: 20000,
    linked: 20000,
    extras: 240000,
    expenses: 3450,
    otherCount: 0,
    difference: 465000,
  });
  const verified = apply(
    b,
    "check",
    {
      result: "matched",
      registeredName: "Fictional Ferry",
      registration: "HG00026",
      authority: "carrier_active",
      phoneOffered: "206-555-0152",
      phoneListed: "1 206 555 0152",
      callback: "confirmed",
    },
    b.selected,
    "company",
  );
  const v = J.sheet(verified);
  const fd = dataFor({ ...figures, ...approvals });
  v.bill(fd);
  assert.match(render(v.example(fd)), /1,915\.00 above/);
  assert.equal(J.obstacle(reopen(verified)), "company");
});

test("partial group pickup or arrival keeps the whole-shipment example closed", () => {
  let b = apply(trip(), "item", {
    type: "item",
    number: 1,
    quantity: 6,
    disposition: "move",
    room: "Dining",
    label: "Chairs",
  });
  const id = b.items[0].id;
  b = apply(b, "observe", { time, present: 5 }, id, "pickup");
  assert.equal(J.obstacle(b), "cargo");
  b = apply(b, "observe", { time, present: 6 }, id, "pickup");
  assert.equal(J.obstacle(b), null);
  b = apply(b, "observe", { time, present: 4, damaged: 0, missing: 0 }, id, "delivery");
  assert.equal(J.obstacle(b), "cargo");
  b = apply(b, "observe", { time, present: 6, damaged: 0, missing: 0 }, id, "delivery");
  assert.equal(J.obstacle(b), null);
});
