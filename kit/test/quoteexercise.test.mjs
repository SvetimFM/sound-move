import assert from "node:assert/strict";
import test from "node:test";
import * as Q from "../src/compare.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as X from "../src/planning.mjs";
import * as S from "../src/scope.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, reopen, sheet, show } from "./helpers.mjs";

const right = { tryChairs: "4", tryBoxes: "18", tryLamp: "ask" };
function finish(caseData, fields = right, start = caseData.book) {
  return E.update(start, (b) => caseData.sheet.apply(b, dataFor(fields)));
}
function compare(b, chairs, boxes, planned = "34") {
  return apply(
    b,
    "scope",
    {
      [`count-${b.items[0].id}`]: chairs,
      quotedBoxes: boxes,
      plannedBoxes: planned,
      boxBasis: planned == null ? "numbered" : "manual",
    },
    b.offers[0].id,
  );
}
function render(b) {
  return U.content(Q.scopeCard(b, b.offers[0]));
}

test("B3085 • start from a separate home, with the paper quantities in the correct column", () => {
  const a = Q.quoteExercise(),
    b = Q.quoteExercise();
  assert.notEqual(a.book.offers[0].id, b.book.offers[0].id);
  assert.equal(a.book.demo, true);
  assert.equal(a.book.selected, null);
  assert.equal(a.book.offers[0].terms.total.amountCents, 85000);
  assert.deepEqual(
    a.book.items.map((i) => [i.label, X.amount(a.book, i.id)]),
    [
      ["Dining chairs", 6],
      ["Lamp", 1],
    ],
  );
  assert.equal(S.boxes(a.book), 0);
  assert.equal(S.scope(a.book, a.book.offers[0].id), null);
  const content = U.content(F.sheet(a.sheet));
  const rows = [
    ...content.matchAll(
      /<tr><td>([0-9]+)<\/td><th scope="row">([^<]+)<\/th><td>([^<]+)<\/td><\/tr>/g,
    ),
  ].map((m) => m.slice(1));
  assert.deepEqual(rows, [
    ["77", "Dining chairs", "4"],
    ["78", "Boxes", "18"],
    ["79", "Lamp", "Unclear"],
    ["80", "Rug · optional, priced separately", "1"],
  ]);
  assert.ok(content.includes("34 boxes"));
  for (const id of Object.keys(right)) assert.ok(content.includes(`name="${id}"`));
  assert.doesNotMatch(
    content,
    /type="file"|href=|name="pasted"|name="tryRug"|onerror=|onload=|mailto:/,
  );
});

test("B3086 • row numbers, a guess, zero or a missing answer cannot fill the fictional comparison", () => {
  const a = Q.quoteExercise(),
    saved = structuredClone(a.book);
  for (const fields of [
    { tryChairs: 77 },
    { tryBoxes: 78 },
    { tryBoxes: 0 },
    { tryLamp: "none" },
    { tryLamp: "one" },
    { tryLamp: "" },
    { tryLamp: undefined },
    { tryBoxes: "" },
    { tryChairs: "6" },
    { tryBoxes: "34" },
    { tryChairs: "4.5" },
    { tryChairs: "=4" },
    { tryBoxes: "$18" },
    { tryLamp: "0" },
  ]) {
    assert.throws(() => a.sheet.apply(a.book, dataFor({ ...right, ...fields })));
    assert.deepEqual(a.book, saved);
  }
  const second = Q.quoteExercise();
  assert.throws(() => finish(a, right, second.book), /Restart/);
  assert.throws(() => finish(a, right, { ...a.book, demo: false }), /Restart/);
  const changed = structuredClone(a.book);
  changed.planning.groups[0].quantity = 4;
  assert.throws(() => finish(a, right, changed), /Restart/);
});

test("B3087 • use the real comparison once and keep inventory and price intact through reopening", () => {
  const a = Q.quoteExercise();
  const done = finish(a, {
    ...right,
    plannedBoxes: "18",
    quotedBoxes: "34",
    [`count-${a.book.items[1].id}`]: "0",
  });
  assert.throws(() => finish(a, right, done), /Restart/);
  for (const b of [done, reopen(done)]) {
    const offer = b.offers[0],
      r = S.review(b, offer);
    assert.equal(b.demo, true);
    for (const name of ["items", "offers", "entries", "planning", "checks", "selected", "journal"])
      assert.deepEqual(b[name], a.book[name]);
    assert.deepEqual([r.quoted, r.planned], [18, 34]);
    assert.deepEqual(
      r.differences.map((d) => [d.piece.label, d.count, d.expected]),
      [["Dining chairs", 4, 6]],
    );
    assert.deepEqual(
      r.unchecked.map((i) => i.label),
      ["Lamp"],
    );
    const card = render(b);
    assert.match(card, /2 fewer on bid/);
    assert.match(card, /16 fewer on bid/);
    assert.match(card, /Still unchecked · 1 loose line/);
    assert.doesNotMatch(card, /Rug|omitted|NaN|Infinity/);
    assert.doesNotMatch(E.serialize(b), /tryChairs|tryLamp|tryBoxes|Unclear|Rug/);
    assert.match(show(b, "movers"), /\$850[.]00/);
  }
});

test("B3088 • the preview discloses individual item names only on request", () => {
  const b = finish(Q.quoteExercise());
  const id = b.offers[0].id;
  const plain = sheet("correction", b, id);
  assert.match(plain, /Your list shows 18 boxes[.] I expect 34/);
  assert.match(plain, /full price in writing/);
  assert.doesNotMatch(plain, /Dining chairs|Lamp|Rug|Dining room|Den|mailto:|tel:/);
  const named = sheet("namedCorrection", b, id);
  assert.match(named, /Dining chairs · 4 on your list, 6 expected/);
  assert.doesNotMatch(named, /Lamp|Rug|Dining room|Den|mailto:|tel:/);
});

test("B3089 • real comparisons distinguish both directions, blanks and an explicit zero", () => {
  const b = Q.quoteExercise().book;
  b.demo = false;
  const up = compare(b, 8, 43);
  assert.match(render(up), /2 more on bid/);
  assert.match(render(up), /9 more on bid/);
  const none = compare(up, 0, 0);
  assert.match(render(none), /Dining chairs · omitted, 6 expected/);
  assert.match(render(none), /6 fewer on bid/);
  assert.match(render(none), /34 fewer on bid/);
  assert.match(render(none), /Still unchecked · 1 loose line/);
  const unclear = compare(none, "", "");
  assert.doesNotMatch(render(unclear), /fewer on bid|more on bid|omitted/);
  assert.match(render(unclear), /Still unchecked · 2 loose lines/);
  assert.doesNotMatch(render(compare(unclear, 6, 34)), /fewer on bid|more on bid/);
  assert.doesNotMatch(render(compare(unclear, 6, 18, null)), /fewer on bid|more on bid/);
  assert.match(render(compare(unclear, 6, 18, 0)), /18 more on bid/);
  assert.match(render(compare(unclear, 77, 78)), /71 more on bid/);
  assert.equal(unclear.demo, false);
});
