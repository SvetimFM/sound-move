import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import { limit, position, Tally, validateRoom } from "../src/phototally.mjs";
import * as Picks from "../src/pickroom.mjs";
import * as Words from "../src/pickwords.mjs";
import * as Roster from "../src/roster.mjs";
import { dataFor, reopen } from "./helpers.mjs";

const point = (x, y, width = 500, height = 320) => ({ x, y, width, height });
const stale = { code: "stale" };

test("practice is a separate, uncommittable exercise in either language", () => {
  for (const lang of ["en", "es"]) {
    const b = E.blank(),
      d = Picks.start(b);
    Picks.suggestions(d, "living", lang);
    Picks.count(d, "chair", "42");
    d.boxNote = "family note";
    const before = JSON.stringify(d);
    const t = new Tally(d, true);
    for (const id of ["sofa", "other", "__proto__", null]) assert.throws(() => t.add(id), stale);
    assert.throws(() => t.review(b, d), { code: "empty" });
    for (const id of ["chair", "chair", "table", "carton"]) t.add(id);
    const receipt = t.review(b, d);
    assert.deepEqual(
      receipt.map((r) => [r.label, r.note, r.before, r.plus, r.after]),
      ["chair", "table", "carton"].map((id) => [
        Words.name(id, lang),
        "",
        0,
        id === "chair" ? 2 : 1,
        id === "chair" ? 2 : 1,
      ]),
    );
    assert.throws(() => {
      t.practice = false;
    });
    assert.throws(() => t.confirm(b, d, receipt), stale);
    assert.equal(JSON.stringify(d), before);
    t.end();
    assert.deepEqual(t.marks, []);
  }
});

test("pointer positions follow the displayed rectangle and neighboring objects can still be added", () => {
  const t = new Tally(Picks.start(E.blank()), false);
  const rect = { left: 30.75, top: 140.25, width: 300, height: 400 };
  const location = (x, y) => position({ clientX: x + rect.left, clientY: y + rect.top }, rect);
  assert.deepEqual(location(150, 100), point(0.5, 0.25, 300, 400));
  const first = t.add("sofa", location(150, 100));
  assert.deepEqual(first.point, { x: 0.5, y: 0.25 });
  assert.throws(() => {
    first.point.x = 0.2;
  });
  assert.throws(() => t.add("lamp", location(160, 110)), { code: "near" });
  assert.throws(() => t.add("lamp", point(0.55, 0.25, 240, 320)), { code: "near" });
  t.add("lamp");
  t.add("lamp", location(180, 100));
  for (const coords of [
    [-1, 200],
    [301, 200],
    [0, -1],
    [100, 401],
    [NaN, 24],
    [4, Infinity],
  ])
    assert.throws(() => location(...coords), { code: "outside" });
  for (const p of [point(-1, 0), point(0, 1.2), point(0, 0, 0), point(0, 0, 10, NaN), {}])
    assert.throws(() => t.add("lamp", p), { code: "outside" });
  assert.equal(t.marks.length, 3);
  t.marks.splice(0, 1);
  assert.equal(t.remove(2).point, null);
  assert.throws(() => t.remove(2), stale);
  assert.deepEqual(
    t.marks.map((m) => m.number),
    [1, 3],
  );
  assert.equal(t.undo().number, 3);
  assert.equal(t.add("chair").number, 4);
});
test("only the reviewed increments reach a draft, and only final list review can change a household", () => {
  const b = E.blank();
  const first = Picks.start(b);
  Picks.count(first, "lamp", "1");
  const earlier = Picks.submit(b, first);
  const d = Picks.start(b, earlier, "Dining room");
  Picks.count(d, "chair", "2");
  Picks.count(d, "carton", "1");
  d.boxNote = "Serving dishes";
  Picks.custom(d);
  d.custom[0].label = "Tea tray";
  Picks.suggestions(d, "kitchen", "es");
  validateRoom(d);
  const before = JSON.stringify(d);
  const t = new Tally(d, false);
  t.add("chair", point(0.362517, 0.733122));
  t.add("chair");
  t.add("glass");
  t.add("carton");
  t.add("carton");
  assert.throws(() => t.confirm(b, d, null), stale);
  const firstReview = t.review(b, d);
  assert.throws(() => t.add("glass"), stale);
  assert.throws(() => t.undo(), stale);
  assert.throws(() => t.review(b, d), stale);
  assert.throws(() => {
    firstReview[1].plus = 5;
  });
  t.back();
  assert.throws(() => t.confirm(b, d, firstReview), stale);
  const checked = t.review(b, d);
  assert.deepEqual(checked, firstReview);
  assert.throws(() => t.confirm(b, d, firstReview), stale);
  assert.equal(JSON.stringify(d), before);
  assert.deepEqual(
    checked.map((r) => [r.label, r.note, r.before, r.plus, r.after]),
    [
      ["Chair", "", 2, 2, 4],
      ["Vaso de vidrio", "", 0, 1, 1],
      ["Moving box", "Serving dishes", 1, 2, 3],
    ],
  );
  assert.equal(t.confirm(b, d, checked), 5);
  assert.throws(() => t.confirm(b, d, checked), stale);
  assert.throws(() => t.add("chair"), stale);
  assert.equal(t.marks.length, 0);
  assert.equal(t.checked, null);
  assert.equal(d.previous, earlier);
  assert.equal(d.room, "Dining room");
  assert.equal(d.custom[0].label, "Tea tray");
  assert.deepEqual(Picks.totals(d), { loose: 6, boxes: 3, groups: 3, lines: 6 });
  assert.equal(b.items.length, 0);
  const list = Picks.submit(b, d);
  assert.equal(list.rows.length, 7);
  assert.equal(list.rows.filter((r) => r.type === "box" && r.label === "Serving dishes").length, 3);
  assert.equal(list.rows.find((r) => r.label === "Vaso de vidrio").fragile, true);
  const review = Roster.page(b, list);
  assert.ok(!Roster.approval(review, dataFor({})));
  const consent = dataFor({ checkedList: true, keepDuplicates: true });
  assert.ok(Roster.approval(review, consent));
  const saved = E.update(b, (next) => review.apply(next, consent));
  const opened = reopen(saved);
  assert.equal(E.cargo(opened).total, 10);
  assert.ok(opened.items.every((i) => !i.packed));
  assert.doesNotMatch(
    E.serialize(opened),
    /362517|733122|phototally|image\/(png|jpeg)|locationX|locationY/,
  );
});
test("a stale or hidden tally, changed household and changed fields have no write path", () => {
  for (const change of [
    (d) => {
      d.room = "Bathroom";
    },
    (d) => {
      d.kind = "office";
    },
    (d) => {
      d.lang = "es";
    },
    (d) => {
      Picks.custom(d);
    },
    (d) => {
      d.boxNote = "plates";
    },
    (d) => {
      Picks.count(d, "chair", "3");
    },
    (d) => {
      d.previous.rows[0].label = "Changed";
    },
    (_, b) => {
      b.stage = "closed";
    },
    (_, b) => {
      b.profile.toCity = "Spokane";
    },
  ]) {
    const b = E.blank(),
      start = Picks.start(b);
    Picks.count(start, "book", "2");
    const d = Picks.start(b, Picks.submit(b, start));
    const t = new Tally(d, false);
    t.add("chair");
    const checked = t.review(b, d);
    assert.throws(() => t.confirm(b, structuredClone(d), checked), stale);
    change(d, b);
    const before = JSON.stringify([d, b]);
    assert.throws(() => t.confirm(b, d, checked), stale);
    t.end();
    assert.throws(() => t.confirm(b, d, checked), stale);
    assert.equal(JSON.stringify([d, b]), before);
  }
});
test("all 50 labels work as additions even outside the room's original suggestions", () => {
  for (const lang of ["en", "es"]) {
    const b = E.blank(),
      d = Picks.start(b);
    Picks.suggestions(d, "dining", lang);
    const t = new Tally(d, false);
    for (const id of Object.keys(Words.names)) t.add(id);
    const receipt = t.review(b, d);
    assert.equal(receipt.length, 50);
    assert.equal(t.confirm(b, d, receipt), 50);
    assert.equal(Picks.submit(b, d).rows.length, 50);
  }
});
test("over-limit, bad earlier counts and blank rooms cannot create partial updates", () => {
  const b = E.blank();
  const blank = Picks.start(b);
  blank.room = "  ";
  assert.throws(() => validateRoom(blank), { code: "room" });
  for (const [id, value, code] of [
    ["chair", "500", "quantity"],
    ["sofa", "no", "quantity"],
    ["carton", "299", "rows"],
  ]) {
    const d = Picks.start(b);
    Picks.count(d, id, value);
    const before = JSON.stringify(d);
    const t = new Tally(d, false);
    t.add("table");
    t.add("chair");
    t.add("carton");
    assert.throws(() => t.review(b, d), { code });
    assert.equal(JSON.stringify(d), before);
    assert.equal(t.checked, null);
    t.undo();
    t.end();
  }
  const t = new Tally(Picks.start(b), false);
  for (let i = 0; i < limit; i++) t.add("chair");
  assert.throws(() => t.add("chair"), { code: "limit" });
  t.undo();
  t.add("chair");
  assert.equal(t.marks.length, limit);
});
