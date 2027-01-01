import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-picks.mjs";
import * as E from "../src/engine.mjs";
import * as Finder from "../src/finder.mjs";
import * as F from "../src/forms.mjs";
import * as P from "../src/pages.mjs";
import * as Picks from "../src/pickroom.mjs";
import * as Words from "../src/pickwords.mjs";
import * as X from "../src/planning.mjs";
import * as Roster from "../src/roster.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, guide, reopen, show } from "./helpers.mjs";

function set(b, kind, entries, previous, lang = "en") {
  const d = Picks.start(b, previous);
  Picks.suggestions(d, kind, lang);
  for (const [key, n] of Object.entries(entries)) Picks.count(d, key, String(n));
  return Picks.submit(b, d);
}
function save(b, d, dupes = false) {
  const next = Roster.page(b, d);
  const approval = dataFor({ checkedList: true, keepDuplicates: dupes });
  assert.ok(Roster.approval(next, approval));
  return E.update(b, (n) => next.apply(n, approval));
}
const html = (view) => U.content(F.sheet(view));
const form = (d, fields = {}) =>
  dataFor({
    pickKind: d.kind,
    pickLang: d.lang,
    pickRoom: d.room,
    ...Object.fromEntries(
      Words.options(d.kind).map((id) => [`qty-${id}`, d.counts[id]?.count ?? ""]),
    ),
    ...fields,
  });

test("ten suggestion sets and both vocabularies agree with the generated phone catalog", () => {
  assert.equal(readFileSync(destination, "utf8"), source());
  assert.equal(Object.keys(Words.rooms).length, 10);
  assert.equal(Object.keys(Words.names).length, 50);
  const b = E.blank();
  for (const kind of Object.keys(Words.rooms))
    for (const lang of ["en", "es"]) {
      const ids = Words.options(kind);
      assert.equal(ids.at(-1), "carton");
      const d = set(b, kind, Object.fromEntries(ids.map((id) => [id, 1])), undefined, lang);
      assert.equal(d.rows.length, ids.length);
      for (const [i, row] of d.rows.entries()) {
        assert.equal(row.label, Words.name(ids[i], lang));
        assert.equal(row.room, Words.room(kind, lang));
        assert.equal(Words.alias(row.label.toLowerCase()), ids[i]);
        assert.equal(row.fragile, !!Words.names[ids[i]][3]);
        assert.equal(row.type, ids[i] === "carton" ? "box" : "item");
      }
      const real = reopen(save(b, d));
      assert.equal(E.cargo(real).total, ids.length);
      assert.ok(real.items.every((i) => !i.packed));
    }
});

test("anyone can start with zero, count chairs repeatedly, correct, switch language or type 247", () => {
  const b = E.blank();
  assert.equal((U.content(P.welcome()).match(/data-act="quickPicks"/g) ?? []).length, 1);
  assert.match(show(b, "items"), /Count a room/);
  const page = Picks.page(b);
  assert.match(html(page), /Type a count/);
  assert.match(html(page), /aria-label="One more · Chair"/);
  assert.match(html(page), /inputmode="numeric"/);
  assert.match(html(page), /Another item/);
  assert.equal(page.apply, undefined);
  const d = page.picks;
  assert.throws(() => Picks.submit(b, d), { code: "empty" });
  for (let i = 0; i < 6; i++) assert.equal(Picks.adjust(d, "chair", 1), i + 1);
  Picks.suggestions(d, "bedroom", "es");
  assert.equal(d.room, "Living room");
  assert.equal(d.counts.chair.label, "Chair");
  assert.equal(Picks.adjust(d, "chair", -1), 5);
  Picks.count(d, "lamp", "2");
  assert.equal(d.counts.lamp.label, "Lámpara");
  Picks.count(d, "chair", "");
  Picks.count(d, "lamp", "0");
  assert.equal(Picks.totals(d).lines, 0);
  Picks.suggestions(d, "living", "es");
  const f = form(d, { "qty-book": "247", pickRoom: "Estudio" });
  Picks.read(d, f);
  const draft = Picks.submit(b, d);
  assert.equal(draft.rows.length, 1);
  assert.equal(draft.rows[0].quantity, 247);
  assert.equal(draft.rows[0].label, "Libro");
  assert.equal(draft.rows[0].room, "Estudio");
  assert.equal(b.items.length, 0);
  assert.equal(E.cargo(reopen(save(b, draft))).total, 247);
});

test("a carton count always expands into separate labels with no assumed packing or receipt", () => {
  const b = E.blank();
  const draft = set(b, "dining", { chair: 6, carton: 4 });
  const view = Roster.page(b, draft);
  assert.equal(view.duplicates, 4);
  const markup = html(view);
  assert.match(markup, /Count another room/);
  assert.doesNotMatch(markup, /Edit source/);
  assert.match(markup, /6 loose · 4 boxes/);
  assert.match(markup, /partial count/);
  assert.equal(Roster.approval(view, dataFor({ checkedList: true })), false);
  const after = reopen(save(b, draft, true));
  assert.equal(after.items.length, 5);
  assert.equal(X.amount(after, after.items[0].id), 6);
  assert.deepEqual(
    after.items.filter((x) => x.type === "box").map((x) => x.number),
    [2, 3, 4, 5],
  );
  assert.ok(after.items.every((x) => x.packed === false));
  assert.equal(after.conditions.length, 0);
  assert.equal(E.cargo(after).unchecked, 10);
  const labels = U.content(P.paper(after, "labels"));
  assert.doesNotMatch(labels, /Chair|Moving box/);
  assert.match(labels, /Box 05/);
});

test("returning to choose more never discards previously edited, skipped or set-aside lines", () => {
  const b = E.blank();
  let d = set(b, "living", { chair: 6, sofa: 1, book: 21 });
  const revise = (label, qty, disposition = "move", fragile = false) =>
    dataFor({ label, room: "Living room", qty, type: "item", disposition, fragile });
  d = Roster.revise(d, 1, revise("Blue chair", 2, "donate", true));
  d = Roster.toggle(d, 2);
  const previous = structuredClone(d);
  const room = Picks.start(b, d);
  const n = Picks.custom(room);
  const fd = form(room, { [`name-${n}`]: "Red chair", [`count-${n}`]: "3", "qty-chair": "1" });
  Picks.read(room, fd);
  const next = Picks.submit(b, room);
  assert.deepEqual(d, previous);
  assert.deepEqual(next.rows.slice(0, 3), previous.rows);
  assert.deepEqual(next.skipped, [2]);
  assert.equal(Roster.summarize(b, next).excluded, 2);
  assert.equal(Roster.summarize(b, next).pieces, 25);
  const saved = reopen(save(b, next));
  assert.deepEqual(
    saved.items.map((i) => i.label),
    ["Blue chair", "Book", "Chair", "Red chair"],
  );
  assert.equal(saved.items[0].disposition, "donate");
  assert.equal(saved.items[0].fragile, true);
  assert.equal(E.cargo(saved).total, 25);
  Picks.remove(room, n);
  assert.equal(Picks.submit(b, room).rows.length, 4);
  assert.throws(() => Picks.remove(room, n), { code: "stale" });
});

test("translated duplicate names are leads, never a merge instruction", () => {
  const before = apply(E.blank(), "list", { lines: "Reading room:\n2 x Chair" });
  const d = Picks.start(before, undefined, "Reading room");
  Picks.suggestions(d, "dining", "es");
  Picks.count(d, "chair", "4");
  const draft = Picks.submit(before, d);
  const s = Roster.summarize(before, draft);
  assert.ok(s.already.has(1) && s.dupes.has(1));
  const view = Roster.page(before, draft);
  const checked = dataFor({ checkedList: true, keepDuplicates: true });
  assert.ok(Roster.approval(view, checked));
  view.draft.rows[0].quantity = 5;
  assert.throws(() => E.update(before, (n) => view.apply(n, checked)), { code: "approval" });
  const after = reopen(save(before, draft, true));
  assert.equal(after.items.length, 2);
  assert.deepEqual(after.items[0], before.items[0]);
  assert.equal(after.items[1].label, "Silla");
  const other = set(before, "office", { chair: 1 }, undefined, "es");
  assert.equal(Roster.summarize(before, other).dupes.size, 0);
});

test("invalid counts, stale moves and private final entries never produce partial additions", () => {
  const b = guide();
  const before = E.serialize(b);
  const d = Picks.start(b);
  Picks.count(d, "sofa", "1");
  for (const raw of ["0.3", "-3", "12e1", "abc", "1234", "501", " 1 ", "５"]) {
    Picks.count(d, "chair", raw);
    assert.equal(Picks.totals(d), null);
    assert.throws(() => Picks.adjust(d, "chair", 1), { code: "quantity" });
    assert.equal(d.counts.chair.count, raw);
    assert.throws(() => Picks.submit(b, d), { code: "quantity" });
  }
  Picks.count(d, "chair", "500");
  assert.throws(() => Picks.adjust(d, "chair", 1), { code: "quantity" });
  Picks.count(d, "chair", "6");
  const id = Picks.custom(d);
  for (const [label, code] of [
    ["gate code: 1234", "privateText"],
    ["=A1", "privateText"],
    ["\u202eChair", "privateText"],
    ["1 x Lamp", "twoCounts"],
    ["", "label"],
    ["a".repeat(121), "label"],
  ]) {
    d.custom[0].label = label;
    assert.throws(() => Picks.submit(b, d), { code });
  }
  d.custom[0].label = "Hose";
  d.custom[0].count = "";
  assert.throws(() => Picks.submit(b, d), { code: "quantity" });
  Picks.remove(d, id);
  assert.throws(() => Picks.count(d, "__proto__", "3"), { code: "stale" });
  assert.throws(() => Picks.suggestions(d, "__proto__", "es"), { code: "stale" });
  assert.throws(() => Picks.read(d, dataFor({ pickRoom: "Kitchen" })), { code: "stale" });
  const changed = structuredClone(b);
  changed.items[0].label = "Updated elsewhere";
  assert.throws(() => Picks.submit(changed, d), { code: "stale" });
  assert.throws(() => Picks.page({ ...b, stage: "closed" }), { code: "stale" });
  assert.equal(E.serialize(b), before);
});

test("300 planned labels fit the room review and any overflow is explicit", () => {
  const b = E.blank(),
    d = Picks.start(b);
  Picks.count(d, "carton", "301");
  assert.throws(() => Picks.submit(b, d), { code: "rows" });
  Picks.count(d, "carton", "300");
  const draft = Picks.submit(b, d);
  const view = Roster.page(b, draft);
  assert.equal(view.duplicates, 300);
  assert.match(html(view), /Page 1 of 15/);
  assert.doesNotMatch(html(view), /Count another room/);
  assert.throws(() => Picks.start(b, draft), { code: "rows" });
  const after = reopen(save(b, draft, true));
  assert.equal(new Set(after.items.map((x) => x.number)).size, 300);
  assert.equal(after.items.at(-1).number, 300);
  assert.equal(
    after.items.every((x) => !x.packed),
    true,
  );
  assert.equal(E.cargo(after).unchecked, 300);
});

test("247 loose pieces counted by room plus four cartons keep exact partial observations", () => {
  let b = E.blank();
  let d = set(b, "living", { sofa: 1, chair: 2, book: 160 });
  d = set(b, "kitchen", { mug: 12, plate: 12, glass: 12 }, d, "es");
  d = set(b, "bedroom", { clothing: 48 }, d);
  d = set(b, "storage", { carton: 4 }, d);
  const check = Roster.summarize(b, d);
  assert.deepEqual(
    [check.pieces, check.boxes, check.roomCount, check.chosen.length],
    [247, 4, 4, 11],
  );
  b = reopen(save(b, d, true));
  assert.equal(E.cargo(b).unchecked, 251);
  const last = b.items.at(-1);
  const finder = Finder.index(b, "truck", "pickup");
  assert.deepEqual([...Finder.select(finder, "box 11", true).ids], [last.id]);
  const mugs = b.items.find((i) => i.label === "Taza");
  assert.equal(X.amount(b, mugs.id), 12);
  const snapshot = E.serialize(b);
  const invalid = Picks.start(b);
  Picks.count(invalid, "chair", "4010");
  assert.throws(() => Picks.submit(b, invalid), { code: "quantity" });
  assert.equal(E.serialize(b), snapshot);
  b = apply(b, "observe", { present: 12, time: "2028-02-26T13:00" }, mugs.id, "pickup");
  b = apply(
    b,
    "observe",
    { present: 4, damaged: 1, missing: 0, time: "2028-02-27T13:00" },
    mugs.id,
    "delivery",
  );
  const c = E.cargo(reopen(b));
  assert.deepEqual([c.total, c.loaded, c.received, c.damaged, c.unchecked], [251, 12, 4, 1, 247]);
  assert.equal(c.lines.find((l) => l.item.id === last.id).arrived, 0);
});

test("a bad new room leaves the original quote, costs, conditions and identities alone", () => {
  const b = guide();
  const snap = E.serialize(b);
  const d = set(b, "garage", { stroller: 1, bike: 2 });
  const lost = Picks.start(b, d);
  lost.room = "Gate code 8231";
  Picks.count(lost, "book", "6");
  assert.throws(() => Picks.submit(b, lost), { code: "privateText" });
  assert.equal(E.serialize(b), snap);
  const saved = reopen(save(b, d, true));
  for (const k of ["profile", "offers", "conditions", "charges", "bookings", "releases"])
    assert.deepEqual(saved[k], b[k], k);
  assert.deepEqual(saved.items.slice(0, b.items.length), b.items);
  assert.throws(() => Picks.start(saved, d), { code: "stale" });
});

test("give four cartons a description once, then edit only one in review", () => {
  const b = apply(E.blank(), "list", { lines: "Office:\nDesk" });
  const page = Picks.page(b, undefined, "Office");
  assert.match(html(page), /Description for these boxes/);
  assert.match(html(page), /list="pick-existing"/);
  assert.match(html(page), /value="Office"/);
  assert.match(show(b, "items"), /Count items in Office/);
  const d = page.picks;
  assert.equal(d.kind, "office");
  const fd = form(d, { "qty-carton": "4", cartonNote: "Lamp shades" });
  Picks.read(d, fd);
  Picks.suggestions(d, "living", "es");
  assert.equal(d.room, "Office");
  const start = Picks.submit(b, d);
  assert.deepEqual(
    start.rows.map((r) => r.label),
    Array(4).fill("Lamp shades"),
  );
  const changed = Roster.revise(
    start,
    2,
    dataFor({
      label: "Ceramic lamp",
      type: "box",
      qty: 1,
      room: "Office",
      disposition: "move",
      fragile: true,
    }),
  );
  const after = reopen(save(b, changed, true));
  assert.deepEqual(
    after.items.slice(1).map((i) => i.label),
    ["Lamp shades", "Ceramic lamp", "Lamp shades", "Lamp shades"],
  );
  assert.equal(after.items[2].fragile, true);
  assert.equal(after.items[3].fragile, false);
  assert.deepEqual(
    after.items.slice(1).map((i) => i.number),
    [2, 3, 4, 5],
  );
  Picks.count(d, "carton", "");
  Picks.count(d, "sofa", "1");
  d.boxNote = "side door code: 9381";
  const onlySofa = Picks.submit(b, d);
  assert.doesNotMatch(JSON.stringify(onlySofa), /9381|Lamp shades/);
  Picks.count(d, "carton", "2");
  assert.throws(() => Picks.submit(b, d), { code: "privateText" });
  assert.equal(b.items.length, 1);
});

test("a rejected count or private name points at the field even after earlier rooms and expanded boxes", () => {
  const b = E.blank();
  const first = set(b, "living", { chair: 3 });
  const d = Picks.start(b, first);
  const bad = (field) => {
    assert.throws(
      () => Picks.submit(b, d),
      (error) => {
        const p = Picks.issue(d, error);
        assert.equal(p?.field, field);
        assert.doesNotMatch(p.message, /1843|Pasted|For a note/);
        return true;
      },
    );
  };
  Picks.count(d, "carton", "4");
  Picks.count(d, "chair", "500");
  assert.throws(
    () => Picks.adjust(d, "chair", 1),
    (error) => Picks.issue(d, error)?.field === "qty-chair",
  );
  const one = Picks.custom(d);
  d.custom[0].count = "2.5";
  bad(`count-${one}`);
  d.custom[0].count = "2";
  bad(`name-${one}`);
  d.custom[0].label = "gate code: 1843";
  bad(`name-${one}`);
  d.boxNote = "entry code: 1843";
  bad("cartonNote");
  d.room = "gate code: 1843";
  bad("pickRoom");
  Picks.count(d, "carton", "300");
  bad("qty-carton");
  assert.equal(Picks.issue(d, new Error("unrelated")), null);
  assert.deepEqual(d.previous, first);
});
