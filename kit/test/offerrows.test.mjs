import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Q from "../src/compare.mjs";
import * as Match from "../src/countreview.mjs";
import * as E from "../src/engine.mjs";
import * as Row from "../src/offerrows.mjs";
import * as X from "../src/planning.mjs";
import * as S from "../src/scope.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, reopen, sheet } from "./helpers.mjs";

const { home, tests } = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/offer-rows.json", import.meta.url), "utf8"),
);
const code = (c) => (e) => e.code === c;
const fields = (updates) => Object.fromEntries(updates.map((x) => [x.field, x.quantity]));
test("every source line has one outcome in the bilingual spreadsheet and text examples", () => {
  assert.ok(tests.length >= 88);
  for (const t of tests) {
    if (t.error) {
      assert.throws(() => Row.begin(t.text, home), code(t.error));
      continue;
    }
    let d = Row.begin(t.text, home);
    assert.deepEqual(Object.fromEntries(d.links), t.links);
    assert.deepEqual(Object.fromEntries(d.why), t.unused);
    assert.equal(d.rows.length, d.links.size + d.why.size);
    for (const a of t.actions) {
      d.approved = true;
      d.combined = true;
      d = a.omit ? Row.omit(d, a.omit) : Row.connect(d, a.line, a.to);
      assert.equal(d.approved || d.combined, false);
    }
    if (Object.keys(t.final).length > 0) {
      if (Row.review(d).cartons > 1) {
        assert.throws(() => Row.apply(d, t.text, home), code("combined"));
        d.combined = true;
      }
      assert.throws(() => Row.apply(d, t.text, home), code("consent"));
      d.approved = true;
      assert.deepEqual(fields(Row.apply(d, t.text, home)), t.final);
    }
  }
});
test("never double-use a mover row, fill an occupied answer or inherit a review after an edit", () => {
  const text = "1 × Desk\n3 × Lamp\n18 boxes\n1 × Loveseat\n1 × Sofa";
  let d = Row.begin(text, home);
  for (const id of ["I", "E", Row.BOXES, "elsewhere"])
    assert.throws(() => Row.connect(d, 2, id), code("occupied"));
  for (const id of ["E", Row.BOXES]) assert.throws(() => Row.omit(d, id), code("occupied"));
  assert.throws(() => Row.connect(d, 7, "A"), code("stale"));
  d = Row.connect(Row.connect(d, 2, "C"), 2, "D");
  assert.ok(Row.review(d).open.some((t) => t.id === "C"));
  d = Row.omit(d, "B");
  assert.throws(() => Row.connect(d, 4, "B"), code("occupied"));
  d = Row.connect(Row.omit(d, "B"), 5, "B");
  d.approved = true;
  assert.deepEqual(fields(Row.apply(d, text, home)), { B: 1, D: 3, E: 1, quotedBoxes: 18 });
  assert.throws(() => Row.apply(d, `${text} `, home), code("stale"));
  for (const attr of [
    { label: "Table" },
    { filled: "0" },
    { expected: 222 },
    { id: "F" },
    { room: "Secret" },
  ]) {
    const changed = home.map((t) => (t.id === "E" ? { ...t, ...attr } : t));
    assert.throws(() => Row.apply(d, text, changed), code("stale"));
  }
  const fabricated = { ...d, rows: d.rows.map((r) => ({ ...r, count: 50 })) };
  assert.equal(fields(Row.apply(fabricated, text, home)).D, 3);
  fabricated.links = new Map(d.links).set(4, "E");
  assert.throws(() => Row.apply(fabricated, text, home), code("occupied"));
});
test("carton totals, components, loose Box and Box spring need separate treatment", () => {
  const more = [...home, { id: "Q", label: "box", room: "Work", expected: 2, filled: "" }];
  const d = Row.begin("8 boxes\n1 × Box spring", more);
  assert.deepEqual(Object.fromEntries(d.links), { 2: "J" });
  assert.equal(Row.review(d).unused[0].why, "repeated");
  assert.throws(() => Row.connect(d, 2, Row.BOXES), code("occupied"));
  const text = "90000 boxes\n20000 cartons";
  const tooMany = Row.connect(Row.connect(Row.begin(text, home), 1, Row.BOXES), 2, Row.BOXES);
  assert.throws(
    () => Row.apply({ ...tooMany, combined: true, approved: true }, text, home),
    code("range"),
  );
});
test("247 objects, 205 lines in reverse order, one visible page and one reviewed application", () => {
  const targets = Array.from({ length: 205 }, (_, k) => ({
    id: `p${k + 1}`,
    label: "Desk",
    room: `Room ${k + 1}`,
    expected: k < 42 ? 2 : 1,
    filled: "",
  }));
  const text = [
    "Room,Item,Quantity",
    ...targets.map((t) => `${t.room},Desk,${t.expected}`).reverse(),
  ].join("\n");
  const d = Row.begin(text, targets);
  const r = Row.review(d);
  assert.equal(r.same.length, 205);
  assert.equal(r.open.length + r.unused.length, 0);
  d.approved = true;
  const updates = Row.apply(d, text, targets);
  assert.equal(
    updates.reduce((n, x) => n + x.quantity, 0),
    247,
  );
  assert.equal(r.same[0].lines[0].line, 206);
  const page = U.content(Match.panel({ d }));
  assert.match(page, /1–12 of 205/);
  assert.equal((page.match(/<li>/g) ?? []).length, 12);
  assert.match(U.content(Match.panel({ d, start: 204 })), /205–205 of 205/);
  const full = "1 x Desk\n".repeat(500);
  assert.equal(Row.parse(full).length, 500);
  assert.throws(
    () => Row.parse(`${full}2 × Table`),
    (e) => e.code === "rows" && e.line === 501,
  );
  assert.throws(() => Row.parse("é".repeat(50001)), code("size"));
});
const setup = () => {
  const b = E.blank();
  const o = E.make({
    kind: "estimate",
    terms: { ...E.terms("Practice"), total: E.amount(485000), deposit: E.amount(10000) },
    baselineId: null,
  });
  b.offers.push(o);
  b.selected = o.id;
  const list = apply(b, "list", {
    room: "Private room",
    type: "item",
    lines: "6 × Dining chair\nSectional\nLamp\nLamp\nDesk",
  });
  return apply(list, "access", { "need-stairs": true });
};
test("apply and save are separate, preserve entered charges and offer revisions and disclose names only by choice", () => {
  const book = setup(),
    id = book.selected;
  const before = E.serialize(book);
  const raw = "4 × Dining chairs\n18 boxes\n1 x Loveseat";
  const entered = {
    boxBasis: "manual",
    plannedBoxes: "34",
    "answer-stairs": "extra",
    "low-stairs": "15.25",
    "high-stairs": "50.50",
  };
  const targets = S.listTargets(book, (k) => entered[k] ?? "");
  let d = Row.begin(raw, targets);
  const absent = targets.find((t) => t.label === "Sectional").id;
  d = Row.omit(d, absent);
  assert.equal(Row.review(d).gaps.length, 3);
  assert.equal(Row.review(d).unused[0].row.label, "Loveseat");
  d.approved = true;
  const edits = fields(Row.apply(d, raw, targets));
  assert.equal(E.serialize(book), before);
  const sheetHTML = sheet("scope", book, id);
  assert.match(sheetHTML, /Review lines/);
  assert.match(sheetHTML, /Different counts/);
  const v = Q.scope(book, id);
  const saved = reopen(apply(book, "scope", { ...entered, ...edits }, id));
  const result = S.review(saved, saved.offers[0]);
  assert.equal(result.differences.length, 2);
  assert.equal(result.quoted, 18);
  assert.equal(result.planned, 34);
  assert.deepEqual([result.low, result.high], [486525, 490050]);
  assert.equal(X.amount(saved, saved.items[0].id), 6);
  const request = S.discrepancyRequest(saved, saved.offers[0]);
  assert.match(request, /18 boxes/);
  assert.match(request, /34/);
  assert.doesNotMatch(request, /Dining chair|Sectional|Private room|Loveseat/);
  const labeled = S.discrepancyRequest(saved, saved.offers[0], true);
  assert.match(labeled, /Dining chair/);
  assert.match(labeled, /Sectional/);
  assert.doesNotMatch(labeled, /Private room|Loveseat/);
  assert.doesNotMatch(E.serialize(saved), /Loveseat|Dining chairs/);
  const current = Q.scope(saved, id);
  assert.throws(() => v.apply(saved, dataFor(entered)), /changed/);
  const revised = E.make({
    kind: "agreed",
    terms: { ...saved.offers[0].terms, total: E.amount(520000) },
    baselineId: id,
  });
  const updated = reopen({ ...saved, offers: [...saved.offers, revised] });
  assert.throws(() => current.apply(updated, dataFor(entered)), /changed/);
  assert.equal(S.scope(updated, revised.id), null);
  const checked = apply(
    updated,
    "scope",
    { boxBasis: "manual", plannedBoxes: 34, quotedBoxes: 34, [absent]: 1 },
    revised.id,
  );
  const now = S.review(checked, revised);
  assert.ok(now.changes.some((c) => c.name === "Boxes quoted" && c.from === "18" && c.to === "34"));
  assert.equal(S.scope(checked, id).quotedBoxes, 18);
});
test("untrusted lines stay inert in every review group and picker", () => {
  const d = Row.begin(
    "1 × Desk\n1 × Lamp\nSectional & stereo",
    home.map((t) => (t.id === "E" ? { ...t, room: '<a href="x">do not click</a>' } : t)),
  );
  for (const state of [
    { d },
    { d, bucket: "unused" },
    { d, bucket: "same" },
    { d, row: d.rows[0] },
  ]) {
    const html = U.content(Match.panel(state));
    assert.doesNotMatch(html, /<a href="x">/);
  }
  assert.match(U.content(Match.panel({ d, bucket: "same" })), /&lt;a href=/);
  assert.throws(() => Row.parse("1 × Chair\n<img src=x onerror=alert(5)>"), code("privacy"));
});

test("screen reader controls name the precise target and correction details are reversible", () => {
  const b = setup();
  const d = Row.begin("4 x Dining chairs\n1 x Lamp\n1 × Loveseat", S.listTargets(b));
  const item = d.targets.find((t) => t.label === "Sectional");
  const pending = U.content(Match.panel({ d, bucket: "open" }));
  assert.match(pending, /record 0<span class="sr"> · Sectional · #2 · Private room/);
  const unused = U.content(Match.panel({ d, bucket: "unused" }));
  assert.match(unused, /Choose a match<span class="sr"> · line 2 · Lamp/);
  assert.match(unused, /Choose a match<span class="sr"> · line 3 · Loveseat/);
  const saved = apply(
    b,
    "scope",
    { [item.id]: "0", quotedBoxes: "18", boxBasis: "manual", plannedBoxes: "34" },
    b.selected,
  );
  const anonymous = sheet("correction", saved, b.selected);
  assert.doesNotMatch(anonymous, /Sectional|Private room/);
  assert.equal(anonymous.split("price").length - 1, 1);
  const named = sheet("namedCorrection", saved, b.selected);
  assert.match(named, /Sectional · 0 on your list/);
  assert.match(named, /data-act="excludeNames"/);
  assert.doesNotMatch(named, /Private room/);
});
test("typing an answer preserves focus in the unchecked group", () => {
  const input = { value: "" },
    row = { dataset: { expected: "3" }, textContent: "Lamp", querySelector: () => input };
  const group = { value: "open" },
    text = { value: "" },
    status = {};
  const form = {
    elements: { namedItem: (k) => (k === "pieceGroup" ? group : text) },
    ownerDocument: { activeElement: input },
    querySelectorAll: () => [row],
    querySelector: (k) => (k.startsWith("#") ? status : null),
  };
  for (const entry of ["", "1", "18"]) {
    input.value = entry;
    Match.filter(form);
    assert.equal(row.hidden, false);
  }
  form.ownerDocument.activeElement = text;
  Match.filter(form);
  assert.equal(row.hidden, true);
  group.value = "gaps";
  Match.filter(form);
  assert.equal(row.hidden, false);
});

test("the 247-piece file on iPhone comes from the same reviewed, reversed Spanish spreadsheet", () => {
  const b = E.parseBytes(
    readFileSync(new URL("../../schemas/vectors/seattle-counts.json", import.meta.url)),
  );
  const text = readFileSync(new URL("../samples/offer-counts.tsv", import.meta.url), "utf8");
  const before = S.review(b, b.offers[0]);
  assert.equal(before.matched, 204);
  assert.equal(before.differences.length, 1);
  assert.equal(before.differences[0].piece.label, "Gold Desk");
  const book = apply(b, "eraseScope", {}, b.selected);
  const targets = S.listTargets(book);
  assert.equal(
    targets.reduce((n, t) => n + t.expected, 0),
    247,
  );
  const review = Row.begin(text, targets);
  assert.equal(Row.review(review).gaps[0].lines[0].line, 203);
  assert.equal(review.links.size, 205);
  review.approved = true;
  const values = fields(Row.apply(review, text, targets));
  const saved = reopen(apply(book, "scope", { boxBasis: "numbered", ...values }, b.selected));
  assert.deepEqual(S.scope(saved, b.selected).counts, S.scope(b, b.selected).counts);
  assert.equal(S.review(saved, saved.offers[0]).planned, null);
  assert.equal(S.review(saved, saved.offers[0]).quoted, null);
});
