import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as K from "../src/equipment.mjs";
import * as X from "../src/planning.mjs";
import * as S from "../src/space.mjs";
import { guide, reopen } from "./helpers.mjs";
import { addLine, studio } from "./space-example.mjs";

const v = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/space-at-home.json", import.meta.url)),
);
const line = (t, n) => t.lines.find((r) => r.number === n);
const span = (s) => [s.low, s.high];

test("B2082–88, B2123 • same six capacity ranges and 26 limits as the phone", () => {
  assert.equal(S.homes.length, 5);
  assert.deepEqual(
    v.capacities.map((_, i) => S.capacity(i)),
    v.capacities,
  );
  assert.deepEqual(S.capacity(20), v.capacities.at(-1));
  assert.equal(v.boundaries.length, 26);
  for (const r of v.boundaries) {
    const fit = S.assess(r.bedrooms, r.low, r.high);
    assert.equal(fit.category, r.category, JSON.stringify(r));
    assert.equal(fit.percent, r.percent, JSON.stringify(r));
  }
  assert.deepEqual(S.assess(0, 250, 250.01).over, [0, 100.01]);
  assert.deepEqual(S.assess(0, 250.01, 250.09).over, [0.01, 100.09]);
  for (const rooms of [-1, 0.5, Number.NaN, Infinity, "", null, undefined])
    assert.equal(S.assess(rooms, 100, 200), null);
  for (const [low, high] of [
    [0, 0],
    [0, 0.001],
    [-1, 200],
    [150, 100],
    [null, 200],
    [1, Number.NaN],
    [0.1, Infinity],
  ]) {
    assert.equal(S.assess(0, low, high), null);
    const sum = S.total([
      { lowCuFt: low, highCuFt: high, quantity: 1 },
      { lowCuFt: 7, highCuFt: 10, quantity: 8 },
    ]);
    assert.equal(sum.gaps, 1);
    assert.deepEqual(span(sum), [null, null]);
  }
});
test("B2089–92, B2096, B2123–24 • 208 independent subset sums using whole lines", () => {
  let checks = 0;
  for (const { bands, counts, group } of v.lists) {
    for (let bits = 0; bits < 2 ** bands.length; bits++) {
      const subset = bands.flatMap(([low, high], i) =>
        bits & (1 << i) ? [{ lowCuFt: low, highCuFt: high, quantity: counts[i], room: group }] : [],
      );
      const sum = S.total(subset);
      for (let endpoint = 0; endpoint < 2; endpoint++) {
        let exact = 0;
        for (let i = 0; i < bands.length; i++) if (bits & (1 << i)) exact += bands[i][endpoint];
        assert.equal(span(sum)[endpoint], bits === 0 ? null : Number(exact.toFixed(2)));
      }
      assert.equal(
        sum.count,
        counts.reduce((n, c, i) => n + (bits & (1 << i) ? c : 0), 0),
      );
      assert.equal(sum.rooms, bits ? 1 : 0);
      checks++;
    }
  }
  assert.equal(checks, 208);
});
test("B2081–2104 • try three, edit, start again, answer each, reread and restore", () => {
  const book = studio(),
    original = E.serialize(book);
  const t = new S.Trial(book);
  assert.equal(t.rooms, null);
  assert.equal(t.summary.fit, null);
  assert.deepEqual(t.proposal, []);
  assert.equal(t.size(5), false);
  assert.ok(t.size(2));
  assert.ok(!t.proposal.length);
  assert.ok(t.size(0));
  assert.equal(t.summary.before.rooms, 3);
  assert.equal(t.summary.before.count, 15);
  assert.deepEqual(span(t.summary.before), [291, 365]);
  assert.deepEqual(
    t.proposal.map((r) => r.number),
    [1, 3, 2],
  );
  assert.equal(t.count, 0);
  assert.ok(t.tryProposal());
  assert.ok(!t.tryProposal());
  assert.deepEqual(span(t.summary.out), [181, 235]);
  assert.deepEqual(span(t.summary.after), [110, 130]);
  assert.equal(t.summary.after.count, 12);
  assert.equal(t.summary.fit.percent, 60);
  t.toggle(line(t, 2));
  assert.deepEqual(span(t.summary.after), [148, 180]);
  t.clear();
  assert.deepEqual(t.summary.after, t.summary.before);
  assert.ok(t.tryProposal());
  assert.throws(() => t.save(book), /choose/);
  assert.ok(t.review(true));
  assert.equal(t.unanswered, 3);
  assert.ok(!t.toggle(line(t, 4)));
  assert.ok(!t.size(2));
  assert.ok(!t.choose({ ...line(t, 1) }, "sell"));
  for (const option of ["not a choice", "move", "__proto__", false])
    assert.ok(!t.choose(line(t, 1), option));
  for (const [n, plan] of [
    [1, "donate"],
    [2, "storage"],
    [3, "sell"],
  ])
    assert.ok(t.choose(line(t, n), plan));
  assert.ok(t.ready);
  t.choose(line(t, 1), "");
  assert.throws(() => t.save(book), /choose/);
  t.choose(line(t, 1), "donate");
  const result = t.save(book);
  assert.throws(() => t.save(book), /changed/);
  assert.equal(E.serialize(book), original);
  const after = reopen(result);
  assert.deepEqual(
    after.items.map((i) => i.disposition),
    ["donate", "storage", "sell", "move"],
  );
  const copy = structuredClone(book);
  for (const [i, r] of after.items.entries()) copy.items[i].disposition = r.disposition;
  assert.deepEqual(result, copy);
  const back = new S.Trial(after);
  assert.deepEqual(span(back.summary.aside), [181, 235]);
  for (let i = 1; i <= 3; i++) assert.ok(back.toggle(line(back, i)));
  assert.equal(back.summary.after.count, 15);
  assert.deepEqual(span(back.summary.back), [181, 235]);
  back.review(true);
  assert.ok(!back.choose(line(back, 2), "sell"));
  assert.ok(back.ready);
  assert.deepEqual(reopen(back.save(after)), reopen(book));
});
test("B2092, B2103, B2114 • leave none or take back the very last group", () => {
  const b = E.blank();
  addLine(b, 1, "Sofa", "Den", [310, 400], 7);
  const t = new S.Trial(b);
  t.size(0);
  assert.ok(!t.proposal.length);
  assert.ok(t.toggle(line(t, 1)));
  assert.deepEqual(span(t.summary.after), [null, null]);
  assert.equal(t.summary.fit, null);
  t.review(true);
  t.choose(line(t, 1), "discard");
  const empty = reopen(t.save(b));
  assert.equal(K.inventory(empty).total, 0);
  const u = new S.Trial(empty);
  assert.equal(u.summary.aside.count, 7);
  u.toggle(line(u, 1));
  u.review(true);
  assert.equal(u.answer(line(u, 1)), "move");
  assert.equal(K.inventory(u.save(empty)).total, 7);
});
test("B2093–99, B2105–06, B2119 • physical records survive, rough counts have a basis and no proposal", () => {
  const b = studio();
  const marked = addLine(b, 5, "Shelf", "Bedroom", [110, 160]);
  X.use(b).stickers.push(E.make({ subjectId: marked.id, codes: ["A5"] }));
  addLine(b, 6, "Desk", "Den", [200, 250], 1, { packed: true });
  addLine(b, 7, "Hutch", "Den", [250, 300]);
  b.worksheets.sizes.at(-1).lowLb = null;
  b.worksheets.sizes.at(-1).highLb = null;
  addLine(b, 8, "Book", "Den", null, 500);
  addLine(b, 9, "Tools", "Garage", null, 1, { type: "box" });
  addLine(b, 10, "Propane cylinder", "Garage", [120, 150]);
  const t = new S.Trial(b);
  t.size(0);
  for (const id of [5, 6, 9]) {
    assert.ok(line(t, id).blocked);
    assert.ok(!t.toggle(line(t, id)));
  }
  for (const id of [4, 5, 6, 7, 8, 9, 10]) assert.equal(line(t, id).suggest, false, `tag ${id}`);
  assert.equal(t.summary.before.rough, 501);
  assert.deepEqual(span(t.summary.before), [K.inventory(b).lowCuFt, K.inventory(b).highCuFt]);
  assert.equal(line(t, 8).lowCuFt, 15);
  assert.equal(line(t, 7).entered, true);
  assert.equal(line(t, 7).highCuFt, 300);
  assert.match(line(t, 8).basis, /book/);
  assert.ok(t.tryProposal());
  // The tagged shelf may be the first or second by ID. Either can supply the name clue.
  const picks = t.chosen.map((r) => r.number);
  const again = new S.Trial(reopen(b));
  again.size(0);
  assert.deepEqual(
    again.proposal.map((r) => r.number),
    picks,
  );
  assert.deepEqual([...picks].sort(), [1, 2, 3]);
  t.review(true);
  for (const r of t.chosen) t.choose(r, "sell");
  const next = t.save(b);
  assert.deepEqual(next.planning, b.planning);
  assert.deepEqual(next.worksheets, b.worksheets);
  assert.deepEqual(next.items.slice(3), b.items.slice(3));
});
test("B2095, B2097, B2100 • whole words, duplicate names, stable tag and room", () => {
  const b = E.blank();
  for (const [n, label, room] of [
    [1, "Transparent table", "Den"],
    [2, "Desk", "Study"],
    [3, "Table", "Den"],
    [4, "Table", "Attic"],
    [5, "Spare desk", "Garage"],
  ])
    addLine(b, n, label, room, [1, 1.29], n);
  const t = new S.Trial(b);
  assert.ok(!line(t, 1).hints.some((x) => x.includes("spare")));
  assert.equal(t.lines.filter((r) => r.hints.some((h) => h.startsWith("Similar"))).length, 3);
  assert.equal(t.lines[0].number, 5);
  t.toggle(line(t, 3));
  assert.deepEqual(
    t.chosen.map((r) => r.number),
    [3],
  );
  assert.deepEqual(span(t.summary.out), [1, 1.29]);
  assert.equal(t.summary.out.count, 3);
  b.items.reverse();
  assert.ok(!t.current(b));
  assert.deepEqual(t.lines, new S.Trial(b).lines);
});
test("B2107–13 • a new copy and a same-name replacement get no approvals", () => {
  for (const mutate of [
    (b) => (b.stage = "delivery"),
    (b) => (b.items[0].room = "Loft"),
    (b) => (b.items[0].label = "Couch"),
    (b) => (b.worksheets.sizes[0].lowCuFt = 94),
    (b) => (b.planning.groups[0].quantity = 11),
    (b) => (b.items[0].packed = true),
    (b) => (b.items[0].disposition = "donate"),
    (b) => (b.items[0].id = crypto.randomUUID()),
    (b) => b.items.pop(),
    (b) => b.items.push(b.items[0]),
  ]) {
    const b = studio(),
      t = new S.Trial(b);
    t.toggle(line(t, 1));
    t.review(true);
    t.choose(line(t, 1), "sell");
    assert.throws(() => t.save(structuredClone(b)), /changed/);
    mutate(b);
    const changed = structuredClone(b);
    assert.throws(() => t.save(b), /changed/);
    assert.deepEqual(b, changed);
  }
  assert.throws(() => new S.Trial(guide()), /changed/);
  assert.throws(() => new S.Trial(E.blank()), /changed/);
});
test("B2099, B2105, B2111–17 • keep earlier counts, prices, stops and condition records on a return to planning", () => {
  const b = guide();
  b.stage = "planning";
  addLine(b, 900, "Chair", "Den", [20, 30]);
  const original = structuredClone(b);
  const t = new S.Trial(b);
  assert.equal(t.summary.planned, 34);
  assert.equal(t.summary.boxes, 1);
  for (const row of b.conditions) assert.ok(!t.toggle(t.lines.find((r) => r.id === row.subjectId)));
  t.toggle(line(t, 900));
  t.review(true);
  t.choose(line(t, 900), "sell");
  original.items.at(-1).disposition = "sell";
  assert.deepEqual(t.save(b), original);
});
