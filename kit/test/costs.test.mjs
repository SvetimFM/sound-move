import assert from "node:assert/strict";
import test from "node:test";
import * as Y from "../src/costs.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as P from "../src/pages.mjs";
import * as Z from "../src/prices.mjs";
import * as W from "../src/rates.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, reopen, sheet, show } from "./helpers.mjs";

const start = () =>
  E.update(E.example("2026-12-26"), (n) => E.forget(n, "bookings", n.bookings[0].id));
const van = { title: "Rental van", method: "rental" };
const time = {
  basis: "crew_time",
  recording: "up",
  rateLow: "120",
  low: "61",
  travelLow: "10",
  minimum: "60",
  increment: "15",
};
const fixed = (value, high) => ({
  basis: "fixed",
  category: "transport",
  part: "whole_move",
  rateLow: value,
  rateHigh: high,
});
const checked = {
  ...Object.fromEntries(Object.keys(W.AREAS).map((k) => [k, true])),
  aligned: true,
};
const review = (b, id) => Z.review(b, Z.row(b, id));
const rental = {
  kind: "truck",
  vendor: "Example rental",
  startFirst: "2027-01-07",
  endFirst: "2027-01-08",
  total: "170.01",
};
function dynamicRate(b, id, data) {
  const form = F.record("rate", b, id, "");
  const fields =
    U.content(form.body) +
    U.content(Y.rateFields(data.basis)) +
    (data.recording ? U.content(Y.timeRule(data.recording)) : "");
  for (const key of Object.keys(data)) assert.ok(fields.includes(`name="${key}"`), key);
  return E.update(b, (n) => form.apply(n, dataFor(data)));
}

test("a quick rate works before a move, changes units and never saves an option", () => {
  const r = F.record("rate", null, "", "");
  assert.ok(r.temporary && r.rate);
  assert.match(U.content(r.body), /Closing clears/);
  const check = (input) => U.content(Y.priceResult(dataFor(input)));
  assert.match(check(time), /\$150\.00/);
  assert.match(check({ ...time, basis: "worker_time", count: "3" }), /\$450\.00/);
  assert.match(
    check({ basis: "fuel", rateLow: "4", low: "120", mpgLow: "10", mpgHigh: "12" }),
    /\$40\.00–\$48\.00/,
  );
  assert.match(check({ basis: "mile", rateLow: "0.7", low: "120", allowance: "80" }), /\$28\.00/);
  assert.match(check({ basis: "day", rateLow: "18.50", count: "2", low: "3" }), /\$111\.00/);
  for (const k of Object.keys(W.UNITS)) {
    const body = U.content(Y.rateFields(k)) + (W.hourly(k) ? U.content(Y.timeRule("up")) : "");
    for (const field of Object.keys(W.fields))
      assert.equal(body.includes(`name="${field}"`), W.required[k].includes(field), field);
  }
  assert.match(U.content(Y.guidance("washington", "55")), /crew size/);
  assert.match(U.content(Y.guidance("washington", "56")), /shipment weight/);
  assert.doesNotMatch(U.content(Y.guidance("interstate", "12")), /55 miles/);
  for (const bad of [
    { ...time, count: "1" },
    { ...time, travelLow: "" },
    { ...time, low: "01.5" },
    { ...time, high: "59" },
    fixed(""),
    fixed("1", "0"),
  ])
    assert.throws(() => check(bad));
  assert.throws(() => r.apply(start(), dataFor(time)));
});

test("saved worksheets require coverage, keep copies independent and do not hide uncertainty", () => {
  let b = apply(start(), "costOption", van);
  const left = Z.costs(b)[0].id;
  assert.equal(review(b, left).cents, null);
  assert.match(sheet("coverage", b, left), /Leave unknown costs open/);
  assert.throws(() => apply(b, "coverage", { aligned: true }, left), /every cost/);
  b = dynamicRate(b, left, { ...time, high: "100", category: "labor", part: "pickup" });
  assert.deepEqual(review(b, left).cents, [15000, 24000]);
  b = apply(b, "rate", fixed("50"), left);
  b = apply(b, "coverage", checked, left);
  assert.deepEqual(review(b, left).comparable, [20000, 29000]);
  b = apply(b, "costOption", { title: "Own car", method: "self_move" }, left, "copy");
  const right = Z.costs(b)[1].id;
  assert.deepEqual(review(b, right).s.checked, []);
  assert.equal(Z.compare(b, left, right).difference, null);
  assert.throws(() => Z.compare(b, left, left));
  b = apply(b, "coverage", checked, right);
  assert.match(Z.compare(b, left, right).message, /match/);
  b = apply(b, "rate", fixed("60"), right, "1");
  assert.equal(review(b, right).s.checked.length, 7);
  assert.equal(review(b, right).s.aligned, false);
  b = apply(b, "coverage", checked, right);
  assert.match(Z.compare(b, left, right).message, /overlap/);
  b = apply(b, "erasePrice", {}, right, "0");
  b = apply(b, "coverage", checked, right);
  const pair = Z.compare(b, left, right);
  assert.deepEqual(pair.difference, [14000, 23000]);
  assert.equal(pair.lower, right);
  assert.match(
    U.content(Y.comparison(b, dataFor({ left, right }))),
    /Own car is lower by \$140.00–\$230.00/,
  );
  assert.match(show(b, "costs"), /Check coverage · 8\/8/);
  assert.deepEqual(review(b, left).cents, [20000, 29000]);
  b = apply(b, "erasePrice", {}, left);
  assert.equal(Z.costs(b).length, 1);
  assert.throws(() => review(b, left));
  b = apply(b, "erasePrice", {}, right, "0");
  assert.equal(review(b, right).cents, null);
  b = apply(b, "rate", fixed("0"), right);
  assert.deepEqual(review(b, right).cents, [0, 0]);
});

test("a booking revision affects only its own option. It must be chosen again after revision or reload", () => {
  let b = apply(start(), "rental", rental);
  const booking = b.worksheets.reservations[0].id;
  b = apply(b, "costOption", { ...van, [`booking-${booking}`]: true });
  b = apply(b, "costOption", { title: "Box", method: "container" });
  const [left, right] = Z.costs(b).map((o) => o.id);
  b = apply(b, "rate", fixed("300"), right);
  for (const id of [left, right]) b = apply(b, "coverage", checked, id);
  assert.deepEqual(Z.compare(b, left, right).difference, [12999, 12999]);
  b = apply(b, "rental", { ...rental, total: "212.14" }, booking);
  const next = b.worksheets.reservations.at(-1).id;
  assert.deepEqual(Z.row(b, left).changed, ["sources"]);
  assert.equal(review(b, left).cents, null);
  assert.deepEqual(review(b, right).comparable, [30000, 30000]);
  assert.doesNotMatch(sheet("costOption", b, left), new RegExp(`booking-${booking}`));
  assert.throws(() => apply(b, "costOption", van, left), /Review/);
  assert.throws(() => sheet("coverage", b, left));
  const use = { ...van, [`booking-${next}`]: true, again: true };
  b = apply(b, "costOption", use, left);
  const fresh = Z.costs(b)[0].id;
  assert.deepEqual(review(b, fresh).cents, [21214, 21214]);
  b = apply(b, "coverage", checked, fresh);
  const restored = reopen(b);
  assert.equal(Z.compare(restored, fresh, right).difference, null);
  assert.equal(review(restored, right).cents, null);
  assert.throws(() => apply(restored, "costOption", van, right));
  b = apply(restored, "costOption", use, fresh);
  const latest = Z.costs(b)[0].id;
  assert.deepEqual(review(b, latest).s.checked, []);
  assert.deepEqual(review(b, latest).cents, [21214, 21214]);
  b = apply(b, "eraseRental", {}, next, "all");
  assert.deepEqual(Z.row(b, latest).sheet.reservationIds, []);
  assert.equal(review(b, latest).cents, null);
  assert.doesNotMatch(E.serialize(b), /Example rental|:21214[,}]|"21214"/);
});

test("offer charges are counted once and payments stay separate. Private notes stay out of the costs printout", () => {
  let b = apply(E.example("2026-12-26"), "access", { originStairs: "2", "need-stairs": true });
  const offerId = b.offers[2].id;
  const scope = {
    boxBasis: "numbered",
    quotedBoxes: "2",
    "answer-stairs": "extra",
    "low-stairs": "80",
    "high-stairs": "120",
  };
  b = apply(b, "scope", scope, offerId);
  b = apply(b, "costOption", { title: "Full service", method: "professional", offerId });
  const id = Z.costs(b)[0].id;
  b = apply(b, "coverage", checked, id);
  assert.deepEqual(review(b, id).cents, [200000, 204000]);
  assert.equal(review(b, id).comparable, null);
  assert.ok(review(b, id).gaps.some((v) => /registration|phone|listing/.test(v)));
  for (const [kind, amount] of [
    ["payment", "280"],
    ["refund", "25"],
    ["extra_requested", "2400"],
  ])
    b = apply(
      b,
      "entry",
      {
        kind,
        amount,
        offerId: b.selected,
        reason: "Check my secret notes",
        time: "2027-01-07T10:45",
      },
      kind,
    );
  assert.deepEqual(review(b, id).cents, [200000, 204000]);
  assert.equal(review(b, id).paid, 25500);
  assert.ok(review(b, id).gaps.some((v) => /extra request/.test(v)));
  const paper = U.content(P.paper(b, "costs"));
  assert.match(paper, /\$2,000\.00–\$2,040\.00/);
  assert.match(paper, /linked offer · \$255.00/);
  assert.doesNotMatch(
    paper,
    /Reserve the freight elevator|Oak table|Blue dishes|secret notes|Long carry billed|Tape and packing|\$2,400/,
  );
  b = apply(b, "scope", { ...scope, "high-stairs": "250" }, offerId);
  assert.equal(review(b, id).cents, null);
  assert.deepEqual(Z.row(b, id).changed, ["sources"]);
  b = apply(b, "remove", {}, offerId, "offers");
  assert.equal(Z.row(b, id).sheet.offerId, null);
  assert.equal(review(b, id).paid, null);
  assert.doesNotMatch(E.serialize(b), /:192000[,}]|"192000"|Long carry billed/);
});

test("the plan, elevator access, inventory, and measured load invalidate coverage without dropping rates", () => {
  let b = apply(start(), "costOption", van);
  const id = Z.costs(b)[0].id;
  b = apply(b, "rate", fixed("10"), id);
  b = apply(b, "coverage", checked, id);
  for (const [action, data, subject, reason] of [
    ["list", { lines: "Small bench", room: "Hall", type: "item" }, "", "load"],
    ["size", { lowLb: "40", highLb: "55" }, b.items[2].id, "load"],
    ["access", { destinationElevator: "yes" }, "", "trip"],
    [
      "profile",
      {
        fromCity: "Seattle",
        fromState: "WA",
        toCity: "Tacoma",
        toState: "WA",
        method: "rental",
        release: true,
        pickup: "2027-01-09",
        delivery: "2027-01-09",
      },
      "",
      "trip",
    ],
  ]) {
    const changed = apply(b, action, data, subject);
    assert.deepEqual(Z.row(changed, id).changed, [reason]);
    assert.equal(review(changed, id).cents, null);
    assert.equal(review(changed, id).s.lines.length, 1);
    assert.deepEqual(Z.row(reopen(changed), id).changed, [reason]);
  }
});
