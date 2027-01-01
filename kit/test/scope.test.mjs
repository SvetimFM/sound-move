import assert from "node:assert/strict";
import test from "node:test";
import * as Q from "../src/compare.mjs";
import * as E from "../src/engine.mjs";
import * as S from "../src/scope.mjs";
import { apply, guide, reopen, sheet, show } from "./helpers.mjs";

const setup = () => {
  const b = E.blank();
  b.profile.toState = "WA";
  b.profile.toCity = "Tacoma";
  const terms = {
    ...E.terms("Example company"),
    role: "carrier",
    total: E.amount(170015),
    deposit: E.amount(20000),
  };
  b.offers.push(E.make({ kind: "estimate", terms, baselineId: null }));
  b.offers.push(E.make({ kind: "agreed", terms: { ...terms }, baselineId: b.offers[0].id }));
  b.selected = b.offers[1].id;
  const withList = apply(b, "list", {
    room: "Office",
    type: "item",
    lines: "Original painting\nDesk\nLamp\nLamp",
  });
  const boxed = apply(withList, "list", { room: "Library", type: "box", lines: "Books\nSupplies" });
  return apply(boxed, "access", {
    originStairs: "2",
    originCarry: "55",
    originElevator: "no",
    originTruck: "suitable",
    destinationElevator: "yes",
    destinationTruck: "limited",
    "need-stairs": true,
    "need-assembly": true,
    "need-packing": true,
  });
};
const entered = (b) => ({
  boxBasis: "manual",
  plannedBoxes: "34",
  quotedBoxes: "18",
  [`count-${b.items[0].id}`]: "0",
  [`count-${b.items[1].id}`]: "1",
  "answer-stairs": "extra",
  "low-stairs": "80",
  "high-stairs": "150",
  "answer-packing": "excluded",
  "answer-shuttle": "extra",
  "answer-assembly": "included",
});

test("same quote, different inventory and access charges appear in the written comparison", () => {
  let b = setup();
  assert.deepEqual(S.topics(S.needs(b)), [
    "stairs",
    "elevator",
    "long_carry",
    "shuttle",
    "assembly",
    "packing",
  ]);
  b = apply(
    b,
    "scope",
    {
      boxBasis: "manual",
      plannedBoxes: "34",
      quotedBoxes: "34",
      "answer-stairs": "included",
      [`count-${b.items[0].id}`]: "1",
    },
    b.offers[0].id,
  );
  b = reopen(apply(b, "scope", entered(b), b.selected));
  const r = E.offerReview(b, E.chosen(b));
  assert.equal(r.scope.low, 178015);
  assert.equal(r.scope.high, 185015);
  assert.equal(r.scope.subtotal, "$1,780.15–$1,850.15");
  assert.equal(r.scope.additions, "$80.00–$150.00");
  assert.equal(r.scope.differences.length, 1);
  assert.equal(r.scope.unchecked.length, 2);
  assert.equal(r.scope.services.filter((t) => t.open).length, 4);
  assert.ok(r.changes.some((c) => c.name === "Boxes quoted" && c.from === "34" && c.to === "18"));
  assert.ok(r.changes.some((c) => c.name === "Flights of stairs" && c.to.includes("150.00")));
  assert.ok(r.changes.some((c) => c.name.startsWith("Counts")));
  assert.ok(!r.changes.some((c) => c.name === "Total"));
  assert.match(r.questions, /18 boxes.+34/);
  assert.match(r.questions, /smaller truck or shuttle/);
  assert.doesNotMatch(r.questions, /Original painting|Library|Lamp|Office/);
  assert.match(r.questions, /1 omission/);
  const page = show(b, "movers");
  assert.match(page, /18\/34 boxes quoted/);
  assert.match(page, /Original painting · omitted/);
  assert.ok(page.includes(r.scope.subtotal));
  assert.ok(!page.includes("planned carton counts differ"));
  const privateVersion = sheet("correction", b, b.selected);
  assert.ok(privateVersion.includes("includeNames"));
  assert.doesNotMatch(privateVersion, /Original painting|Desk|private notes/);
  const optedIn = sheet("namedCorrection", b, b.selected);
  assert.match(optedIn, /Original painting/);
  assert.doesNotMatch(optedIn, /Library|Desk|Lamp|Office/);
  assert.match(sheet("estimateRequest", b), /2 flights of stairs/);
  assert.doesNotMatch(sheet("estimateRequest", b), /Original painting|Office|Example company|Desk/);
  b = apply(b, "eraseScope", {}, b.selected);
  assert.equal(S.scope(b, b.selected), null);
  assert.ok(S.scope(b, b.offers[0].id));
  assert.equal(b.items.length, 6);
});

test("manual and numbered counts cannot stack, and an absent price never becomes a priced zero", () => {
  let b = setup();
  const offer = E.chosen(b);
  b = apply(
    b,
    "scope",
    {
      boxBasis: "numbered",
      plannedBoxes: "84",
      quotedBoxes: "0",
      "answer-elevator": "extra",
      "low-elevator": "0",
      "high-elevator": "0",
    },
    offer.id,
  );
  let r = S.review(b, offer);
  assert.equal(r.planned, 2);
  assert.equal(r.quoted, 0);
  assert.equal(r.priced.length, 1);
  assert.equal(r.additions, "$0.00");
  assert.equal(r.low, 170015);
  assert.ok(r.findings.some((f) => f.includes("0 on the offer, 2 planned")));
  b = apply(b, "scope", entered(b), b.offers[0].id);
  assert.match(show(b, "movers"), /planned carton counts differ/);
  for (const bad of [
    { boxBasis: "manual" },
    { quotedBoxes: "1.5" },
    { quotedBoxes: "-1" },
    { quotedBoxes: "1e3" },
    { "answer-elevator": "included", "low-elevator": "10" },
    { "answer-elevator": "extra", "low-elevator": "150", "high-elevator": "80" },
    { "answer-elevator": "extra", "low-elevator": "80" },
  ])
    assert.throws(() => apply(b, "scope", bad, b.selected));
  b.offers[0].terms.total = null;
  r = S.review(b, b.offers[0]);
  assert.equal(r.subtotal, "Base price missing");
  assert.equal(r.low, null);
  assert.equal(r.additions, "$80.00–$150.00");
});

test("donations, new pieces, endpoint changes and erased entries replan only the affected counts", () => {
  let b = setup();
  b = apply(b, "scope", entered(b), b.selected);
  const line = b.items[0];
  b = apply(
    b,
    "item",
    { ...line, disposition: "donate", id: undefined, occurredAt: undefined },
    line.id,
  );
  const review = () => S.review(b, E.chosen(b));
  assert.equal(review().differences.length, 0);
  assert.equal(review().excluded, 1);
  b = apply(b, "list", { room: "Entry", type: "item", lines: "Mirror" });
  assert.equal(review().unchecked.length, 3);
  assert.equal(review().planned, 34);
  b = apply(b, "profile", {
    fromCity: "Everett",
    fromState: "WA",
    toCity: "Tacoma",
    toState: "WA",
    method: "professional",
  });
  assert.deepEqual(S.needs(b).origin, S.emptyAccess());
  assert.equal(S.needs(b).destination.elevator, true);
  assert.equal(review().low, 178015, "explicitly requested stairs retained");
  b = apply(b, "access", { destinationElevator: "yes" });
  assert.equal(review().oldTerms.length, 4);
  assert.equal(review().low, 170015);
  assert.ok(review().findings.some((f) => f.includes("Outside your current needs")));
  const removed = E.update(b, (n) => E.forget(n, "items", line.id));
  assert.ok(!E.serialize(removed).includes(line.id));
  assert.equal(S.review(removed, E.chosen(removed)).excluded, 0);
});

test("paste suggests only unique, explicit whole lines and fills only blank counts", () => {
  const b = setup();
  const raw = "18 boxes\n0 × Original  painting\n1x Lamp\nDesk\n3 x desk \n0 × bEsT Lamp\ninvalid";
  const result = E.suggestCounts(b, raw);
  assert.equal(result.total, 7);
  assert.deepEqual(
    result.candidates.map((c) => c.quantity),
    [18, 0, 3],
  );
  assert.equal(E.suggestCounts(b, "18 boxes\n18 cartons\n1 × Desk\n2 X DESK").candidates.length, 0);
  assert.equal(
    E.suggestCounts(b, "1 × Table\nDesk\n2x small desk\n4.5x Desk").candidates.length,
    0,
  );
  assert.throws(() => E.suggestCounts(b, "1 × Desk\nLockbox 0426"), /access/);
  const fake = {
    elements: {
      pasted: { value: raw },
      namedItem: (field) => ({ value: field === "quotedBoxes" ? "0" : "" }),
    },
  };
  assert.deepEqual(
    Q.previewCounts(b, fake).fields.map((c) => c.quantity),
    [0, 3],
  );
  const saved = apply(b, "scope", { pasted: raw, boxBasis: "numbered" }, b.selected);
  assert.equal(S.scope(saved, b.selected).counts.length, 0);
  assert.ok(!E.serialize(saved).includes("bEsT Lamp"));
});

test("shared example shows specific open questions and excludes the donated stool", () => {
  const b = guide(),
    r = S.review(b, E.chosen(b));
  assert.equal(r.subtotal, "$1,780.15–$1,850.15");
  assert.equal(r.services.length, 5);
  assert.match(r.summary, /3 of 5 services/);
  const page = show(b, "movers");
  assert.match(page, /18\/34 boxes quoted/);
  assert.doesNotMatch(page, /Stool|undefined/);
});
