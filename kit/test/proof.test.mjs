import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";

import * as M from "../src/measure.mjs";
import * as P from "../src/pages.mjs";
import * as V from "../src/proof.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, guide, reopen, sheet, show } from "./helpers.mjs";

const request = (b) => E.issues(b).find((i) => i.kind === "extra");
const damage = (b) => E.issues(b).find((i) => i.kind === "damaged");
const opts = (b, kind, fields) => V.rebuild(b, kind(b).id, dataFor(fields));

test("figures, values and receipts are linked to the exact version, then reviewed separately", () => {
  const b = guide();
  const form = sheet("draft", b, request(b).id);
  const text = E.draft(b, request(b)).text;
  for (const fragment of ["1,240 ft³", "1,700 ft³", "+460 ft³", "$2,400.00", "$1,700.15"])
    assert.ok(text.includes(fragment) && form.includes(fragment));
  for (const fragment of ["$300.00", "Extra service", "Deposit", "Oak table", "$321.00"])
    assert.ok(!text.includes(fragment));
  const withPayment = opts(b, request, { includeNotes: true, includePayments: true });
  assert.ok(withPayment.includes("$300.00") && withPayment.includes("Extra service"));
  assert.doesNotMatch(withPayment, /Deposit|Example truck|Oak table|\$610/);
  const money = show(b, "money");
  assert.match(money, /\+460 ft³/);
  assert.ok(money.includes("$1,400.15"));
  const values = E.draft(b, damage(b)).text;
  assert.match(values, /Oak table/);
  assert.match(values, /\$321.00/);
  assert.doesNotMatch(values, /Chip|Absent|Mugs|Extra service|\$610|\$385|\$822/);
  const full = opts(b, damage, { includeLoss: true, includeNotes: true, includePayments: true });
  assert.ok(
    full.includes("Chip") &&
      full.includes("$610.00") &&
      full.includes("$385.00") &&
      full.includes("$822.00"),
  );
  assert.match(full, /Amount I’m requesting — \$321.00/);
  assert.doesNotMatch(full, /Absent|Mugs|Extra service|Example truck/);
  const other = E.update(b, (n) => {
    n.offers[0].terms.carrier = "Different company";
    n.selected = n.offers[0].id;
  });
  const different = opts(other, request, { includePayments: true });
  assert.ok(
    !different.includes("Different company") &&
      !different.includes("$300.00") &&
      different.includes("+460 ft³"),
  );
});

test("a standalone request can acquire an explicit reference later without silently using a selected vendor", () => {
  let b = apply(
    E.blank(),
    "entry",
    { kind: "extra_requested", time: "2025-01-01T09:15", amount: "2,400", weightLb: "7,945.82" },
    "extra_requested",
  );
  assert.equal(E.balance(b).paid, 0);
  b = apply(b, "offer", {
    vendor: "Example Movers",
    kind: "estimate",
    role: "carrier",
    quoteType: "unknown",
    valuation: "unknown",
    total: "4850",
    volumeCuFt: "1,240",
  });
  const offer = b.offers[0];
  b = apply(b, "choose", {}, offer.id);
  const before = E.draft(b, request(b));
  assert.doesNotMatch(before.text, /1,240|4,850|Example Movers/);
  assert.match(before.text, /7,945.82 lb/);
  const id = request(b).id;
  b = apply(b, "measurement", { offerId: offer.id, weightLb: "7945.82" }, id);
  const comparison = () => M.comparison(b, request(b).source);
  assert.equal(comparison().change, null);
  assert.match(comparison().gap, /units differ/);
  assert.match(comparison().note, /after the time/);
  b = reopen(apply(b, "measurement", { volumeCuFt: "1700", weightLb: "7945.82" }, id));
  assert.equal(comparison().change, "+460 ft³");
  b = apply(b, "measurement", { volumeCuFt: "1,240", weightLb: "7945.83" }, offer.id);
  assert.equal(comparison().change, "+460 ft³ · -0.01 lb");
  assert.equal(E.balance(b).extras, 240000);
  assert.equal(E.balance(b).difference, 485000);
  assert.throws(() => apply(b, "measurement", {}, offer.id), /confirm/i);
  assert.equal(comparison().change, "+460 ft³ · -0.01 lb");
  b = apply(b, "measurement", { clearFigures: true }, offer.id);
  assert.equal(comparison().original, null);
  assert.equal(comparison().change, null);
  assert.ok(!E.draft(b, request(b)).text.includes("1,240"));
});

test("a report with changed units is visible even if the price stays the same", () => {
  const b = guide();
  const changed = apply(
    b,
    "measurement",
    { volumeCuFt: "1150", weightLb: "6,500.57" },
    b.offers[0].id,
  );
  const diff = E.offerReview(changed, E.chosen(changed)).changes;
  assert.ok(diff.some((d) => d.name === "Volume on offer" && d.to === "1,240 ft³"));
  assert.ok(
    diff.some(
      (d) => d.name === "Weight on offer" && d.from === "6,500.57 lb" && d.to === "Not recorded",
    ),
  );
  for (const n of ["1,24", "1 220", "-3", "1.239", "1e3", "2000001", "0", "55kg", "Infinity"]) {
    assert.throws(() => apply(b, "measurement", { weightLb: n }, b.selected), n);
  }
  assert.throws(() =>
    apply(
      b,
      "entry",
      { kind: "payment", amount: 100, time: "2027-01-09T15:00", volumeCuFt: "1000" },
      "extra_requested",
    ),
  );
});

test("correcting a report retains the remedy, ending it invalidates an earlier draft and keeps private historical values erasable", () => {
  let b = guide();
  const id = damage(b).id;
  b = apply(
    b,
    "loss",
    { declaredValue: "0", replacementCost: "950.55", repairEstimate: "213" },
    id,
  );
  assert.equal(damage(b).update.amount.amountCents, 32100);
  b = apply(
    b,
    "observe",
    { status: "damaged", detail: "Check second leg", time: "2027-01-08T12:15" },
    b.items[1].id,
    "delivery",
  );
  const after = damage(b);
  assert.equal(after.id, id);
  assert.ok(!E.draft(b, after).text.includes("Check second leg"));
  assert.ok(opts(b, damage, { includeNotes: true }).includes("Check second leg"));
  assert.ok(opts(b, damage, { includeLoss: true }).includes("$950.55"));
  assert.equal(M.loss(b, id).declaredValue.amountCents, 0);
  const resolved = apply(b, "issue", { state: "resolved" }, id);
  assert.throws(() => E.draft(resolved, after), /resolved/);
  assert.ok(!show(resolved, "issues").includes(`data-act="draft" data-id="${id}"`));
  b = reopen(
    apply(
      b,
      "observe",
      { status: "received", time: "2027-01-08T12:30", reviewedLoss: true },
      b.items[1].id,
      "delivery",
    ),
  );
  assert.throws(() => E.draft(b, after), /resolved/);
  assert.match(show(b, "issues"), /Earlier loss values/);
  b = reopen(apply(b, "eraseValues", {}, id));
  assert.equal(M.loss(b, id), null);
  assert.doesNotMatch(E.serialize(b), /:95055[,}]|"95055"/);
  assert.equal(b.conditions.length, 5);
});

test("generic printouts do not include personal notes, even through reminders and date conflicts", () => {
  const b = guide(),
    paper = (key, data) => U.content(P.paper(b, key, data));
  b.bookings[1].label = "Personal appointment";
  for (const key of ["truck", "money", "plan", "movers"]) {
    assert.doesNotMatch(
      paper(key),
      /Example truck|Absent|Chip|Extra service|No packing|Oak table|Personal appointment|Dining nook/,
    );
  }
  assert.match(paper("plan", { notes: true }), /Personal appointment/);
  assert.match(paper("movers", { notes: true }), /No packing/);
  assert.match(paper("money", { notes: true }), /Extra service/);
  assert.match(paper("truck", { names: true }), /Oak table/);
  assert.doesNotMatch(paper("truck", { names: true }), /Example truck|Chip/);
  assert.match(paper("truck", { notes: true }), /Example truck/);
  assert.doesNotMatch(paper("truck", { notes: true }), /Oak table/);
});
