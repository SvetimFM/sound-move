import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as K from "../src/equipment.mjs";
import * as P from "../src/pages.mjs";
import * as X from "../src/planning.mjs";
import * as S from "../src/scope.mjs";
import * as U from "../src/ui.mjs";
import { apply, reopen, sheet, show } from "./helpers.mjs";

const chairs = {
  number: "5",
  label: "Dining chairs",
  type: "item",
  quantity: "6",
  room: "Dining room",
  disposition: "move",
  packed: true,
};
const group = (b = E.blank()) => apply(b, "item", chairs);
const size = {
  lowCuFt: "5.29",
  highCuFt: "7.17",
  lowLb: "14.29",
  highLb: "16.55",
  longestIn: "42",
  sizeBasis: "each",
};
test("loose pieces share a count. Boxes and pasted lines remain independent", () => {
  let b = group();
  const id = b.items[0].id;
  assert.equal(X.amount(b, id), 6);
  assert.match(sheet("item", b, id), /name="quantity"[^>]+value="6"/);
  assert.match(show(b, "items"), /6 of 6 packed/);
  for (const change of [
    { quantity: "0" },
    { quantity: "501" },
    { quantity: "3.75" },
    { type: "box" },
  ])
    assert.throws(() => apply(b, "item", { ...chairs, ...change }, id));
  assert.throws(() => apply(b, "item", { ...chairs, quantity: "3" }), /unique tag/);
  b = apply(b, "list", { type: "box", room: "Hall", lines: "Plates\nPlates" });
  b = apply(b, "item", { ...chairs, number: 7, quantity: 2, packed: false });
  assert.match(show(b, "items"), /6 of 10 packed/);
  assert.equal(S.boxes(b), 2);
  assert.equal(E.suggestCounts(b, "2 boxes\n6 × Dining chairs").candidates.length, 1);
  const paper = U.content(P.paper(b, "labels"));
  assert.match(paper, /Item 05 × 6/);
  assert.doesNotMatch(paper, /Dining chairs|Plates/);
  const band = K.inventory(reopen(b));
  assert.deepEqual(
    [band.total, band.cartons, band.estimated, band.unknownDimensions],
    [10, 2, 10, 10],
  );
  assert.deepEqual([band.lowCuFt, band.highCuFt, band.lowLb, band.highLb], [44, 154, 74, 570]);
  b = apply(b, "item", { ...chairs, packed: false, disposition: "donate" }, id);
  assert.match(show(b, "items"), /0 of 4 packed · 6 staying/);
  assert.equal(K.inventory(b).total, 4);
});

test("per-piece values scale exactly once. Length is always for a single piece", () => {
  let b = group();
  const id = b.items[0].id;
  const band = (b) => {
    const v = K.inventory(b);
    return [v.lowCuFt, v.highCuFt, v.lowLb, v.highLb, v.pieces[0].longestIn];
  };
  assert.throws(() => apply(b, "size", { ...size, sizeBasis: "" }, id), /describe/);
  assert.throws(() => apply(b, "size", { ...size, highCuFt: 400 }, id), /smaller lines/);
  b = reopen(apply(b, "size", size, id));
  assert.deepEqual(band(b), [31.74, 43.02, 85.74, 99.3, 42]);
  assert.match(sheet("size", b, id), /value="total" selected/);
  assert.match(sheet("size", b, id), /value="31.74"/);
  assert.match(show(b, "transport"), /heaviest piece/);
  const band1 = K.inventory(b);
  for (const [payload, length, heavy, long] of [
    [60, 42, 0, 0],
    [16.55, 42, 0, 0],
    [16.54, 41, 1, 1],
  ]) {
    const result = K.compare(band1, { payload, capacity: 100, length });
    assert.deepEqual([result.heavy.length, result.long.length], [heavy, long]);
  }
  b = reopen(
    apply(b, "size", { sizeBasis: "total", lowLb: "79.95", highLb: "85.91", longestIn: 45 }, id),
  );
  assert.deepEqual(band(b), [30, 108, 79.95, 85.91, 45]);
  b = apply(b, "item", { ...chairs, quantity: 8 }, id);
  assert.deepEqual(band(b), [40, 144, 64, 480, null]);
  assert.equal(b.worksheets.sizes.length, 0);
  b = apply(b, "item", { ...chairs, type: "box", quantity: 1 }, id);
  assert.deepEqual(band(b), [2, 5, 5, 45, null]);
  assert.equal(b.planning.groups.length, 0);
});

test("a revised quantity keeps written bid counts, opens a discrepancy, and reopens the option", () => {
  let b = group(E.example("2026-12-26"));
  const id = b.items.at(-1).id,
    offer = b.offers[2].id;
  assert.match(sheet("scope", b, offer), /expecting 6/);
  b = apply(b, "scope", { boxBasis: "numbered", quotedBoxes: 2, [`count-${id}`]: 6 }, offer);
  b = apply(b, "costOption", { title: "With packing", method: "professional", offerId: offer });
  const review = () => S.review(b, E.byId(b.offers, offer));
  assert.equal(review().matched, 1);
  assert.equal(review().differences.length, 0);
  b = apply(b, "item", { ...chairs, quantity: 8 }, id);
  assert.deepEqual(
    review().differences.map((d) => [d.count, d.expected]),
    [[6, 8]],
  );
  assert.match(show(b, "movers"), /6 on bid, 8 expected/);
  assert.doesNotMatch(sheet("correction", b, offer), /Dining chairs/);
  assert.match(sheet("namedCorrection", b, offer), /Dining chairs · 6 on your list, 8 expected/);
  assert.deepEqual(b.planning.costs[0].changed, ["load"]);
  b = apply(b, "item", { ...chairs, quantity: 1, type: "box" }, id);
  assert.equal(review().planned, 3);
  assert.equal(review().saved.counts.length, 0);
  assert.equal(review().quoted, 2);
});

const pick = (b, present = 5, detail = "Initial load") =>
  apply(b, "observe", { present, detail, time: "2027-01-05T09:15" }, b.items[0].id, "pickup");
const deliver = (
  b,
  present = 3,
  damaged = 1,
  missing = 2,
  reviewedLoss = false,
  detail = "Leg snapped",
) =>
  apply(
    b,
    "observe",
    { present, damaged, missing, reviewedLoss, detail, time: "2027-01-07T12:30" },
    b.items[0].id,
    "delivery",
  );
const numbers = (b) => {
  const r = E.cargo(b);
  return [r.total, r.loaded, r.received, r.damaged, r.missing, r.unchecked, r.held];
};
test("pickup, partial delivery and three overlapping kinds of evidence stay independent across a save", () => {
  let b = group();
  const id = b.items[0].id;
  assert.doesNotMatch(show(b, "truck"), /data-act="mark"/);
  assert.doesNotMatch(sheet("observe", b, id, "pickup"), /name="missing"/);
  assert.match(sheet("observe", b, id, "delivery"), /Damaged among/);
  b = pick(b);
  assert.deepEqual(numbers(b), [6, 5, 0, 0, 0, 6, 0]);
  assert.equal(E.cargo(b).lines[0].delivery, null);
  assert.throws(() => sheet("item", b, id), /records/);
  assert.match(show(b, "truck"), /5 of 6 loaded · 1 unchecked/);
  b = reopen(deliver(b));
  assert.deepEqual(numbers(b), [6, 5, 3, 1, 2, 1, 0]);
  const d = /3 of 6 received · 1 damaged · 2 missing · 1 unchecked/;
  assert.match(show(b, "issues"), d);
  assert.match(U.content(P.view(b, "truck", "delivery", true)), d);
  const paper = U.content(P.paper(b, "truck"));
  assert.match(paper, /5 of 6 loaded/);
  assert.match(paper, d);
  assert.doesNotMatch(paper, /Dining chairs|Leg snapped|Initial load/);
  const detailed = U.content(P.paper(b, "truck", { names: true, notes: true }));
  assert.match(detailed, /Dining chairs/);
  assert.match(detailed, /Initial load · Leg snapped/);
  assert.match(show(b, "items"), /3 received in incomplete groups/);
  assert.equal(E.home(b).found, 0);
  assert.throws(() => sheet("placement", b, id), /received/);
  const issue = E.issues(b)[0];
  const draft = E.draft(b, issue);
  assert.match(draft.text, d);
  assert.match(draft.text, /5 of 6 loaded/);
  assert.match(draft.text, /trace the 2 missing pieces/);
  assert.match(draft.text, /damage to 1 received piece/);
  assert.doesNotMatch(draft.text, /Leg snapped|Initial load/);
  assert.match(draft.gaps.join(" "), /partial pickup.+Unchecked/);
  b = pick(b, 4, "Checked pickup again");
  assert.deepEqual(numbers(b), [6, 4, 3, 1, 2, 1, 0]);
  assert.equal(E.issues(b)[0].id, issue.id);
  const firstPick = b.conditions[0];
  b = apply(b, "remove", {}, b.conditions.at(-1).id, "conditions");
  assert.equal(E.cargo(b).lines[0].pickup.id, firstPick.id);
  assert.deepEqual(numbers(b), [6, 5, 3, 1, 2, 1, 0]);
  assert.deepEqual(numbers(apply(b, "remove", {}, issue.id, "conditions")), [6, 5, 0, 0, 0, 6, 0]);
});
test("same loss keeps the original report, changing it needs a separate confirmation and a new outcome", () => {
  let b = deliver(pick(group()));
  const id = b.items[0].id;
  const issue = E.issues(b)[0];
  b = apply(b, "loss", { repairEstimate: "54.26", replacementCost: "215.88" }, issue.id);
  b = apply(
    b,
    "issue",
    { state: "submitted", amount: "123.67", remedy: "Replace missing pieces" },
    issue.id,
  );
  assert.match(sheet("loss", b, issue.id), /combined/);
  b = deliver(b, 4, 1, 2, false, "Added note");
  assert.equal(E.issues(b)[0].id, issue.id);
  assert.match(E.draft(b, issue).text, /\$123.67/);
  assert.doesNotMatch(E.draft(b, issue).text, /\$54.26|Added note/);
  const text = E.draft(b, issue, { includeLoss: true, includeNotes: true }).text;
  for (const entry of ["Leg snapped", "Added note", "$54.26", "$215.88", "4 of 6 received"])
    assert.ok(text.includes(entry), entry);
  assert.throws(() => deliver(b, 4, 2, 2), /Confirm/);
  assert.throws(() => deliver(b, 4, 1, 1), /Confirm/);
  b = reopen(deliver(b, 4, 2, 2, true));
  const different = E.issues(b)[0];
  assert.notEqual(different.id, issue.id);
  assert.equal(different.state, "open");
  assert.throws(() => E.draft(b, issue), /superseded/);
  assert.doesNotMatch(
    E.draft(b, different, { includeLoss: true }).text,
    /\$123.67|\$54.26|Replace missing pieces/,
  );
  assert.match(show(b, "issues"), /Earlier loss values/);
  b = deliver(b, 6, 2, 0, true, "Replacement located");
  assert.equal(E.issues(b)[0].kind, "damaged");
  assert.deepEqual(numbers(b), [6, 5, 6, 2, 0, 0, 0]);
  b = apply(b, "placement", { room: "Breakfast corner", careOn: "2028-07-10" }, id);
  assert.equal(E.home(b, "corner").found, 6);
  assert.match(E.calendar(b), /Home care reminder/);
  const receipt = b.conditions.at(-1).id;
  b = deliver(b, 5, 0, 0, true);
  assert.equal(E.issues(b).length, 0);
  assert.equal(E.home(b).hidden.length, 1);
  assert.equal(E.home(b).found, 0);
  assert.equal(E.calendarRows(b).length, 0);
  assert.throws(() => E.calendar(b), /dated reminder/);
  const noReceipt = reopen(apply(b, "remove", {}, receipt, "conditions"));
  assert.equal(noReceipt.worksheets.placements.length, 0);
  b = reopen(deliver(b, 6, 0, 0));
  assert.equal(E.issues(b).length, 0);
  assert.deepEqual(numbers(b), [6, 5, 6, 0, 0, 0, 0]);
  assert.equal(E.home(b, "corner").found, 6);
  assert.equal(b.conditions.length, 7);
  assert.match(show(b, "truck"), /Leg snapped/);
  b = reopen(apply(b, "remove", {}, id, "items"));
  assert.deepEqual(
    [
      b.planning.counts.length,
      b.planning.groups.length,
      b.worksheets.losses.length,
      b.worksheets.placements.length,
      b.conditions.length,
      b.updates.length,
    ],
    [0, 0, 0, 0, 0, 0],
  );
  assert.doesNotMatch(
    E.serialize(b),
    /Leg snapped|Dining chairs|Breakfast corner|Replace missing pieces/,
  );
});
test("unknown counts never become loaded, received or missing. Held pieces are outside the expected load", () => {
  const b = group();
  for (const bad of [-1, "2.5", "", 7, "1e0"]) assert.throws(() => pick(b, bad));
  for (const v of [
    [5, 1, 2],
    [3, 4, 1],
    [1, -1, 2],
    [1, 0, ""],
    ["NaN", 0, 0],
  ])
    assert.throws(() => deliver(b, ...v));
  assert.deepEqual(numbers(deliver(b, 0, 0, 0)), [6, 0, 0, 0, 0, 6, 0]);
  const kept = reopen(
    apply(
      b,
      "observe",
      { kept: true, present: 0, time: "2027-01-05T08:15" },
      b.items[0].id,
      "pickup",
    ),
  );
  assert.deepEqual(numbers(kept), [0, 0, 0, 0, 0, 0, 6]);
  assert.equal(kept.planning.counts.length, 0);
  assert.throws(() => deliver(kept, 6, 0, 0), /separate/);
  const restored = reopen(
    apply(kept, "separate", { choice: "shipment", confirmed: true }, b.items[0].id, "truck"),
  );
  assert.deepEqual(numbers(restored), [6, 0, 0, 0, 0, 6, 0]);
  assert.deepEqual(numbers(deliver(restored, 6, 0, 0)), [6, 0, 6, 0, 0, 0, 0]);
});
