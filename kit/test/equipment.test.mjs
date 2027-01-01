import assert from "node:assert/strict";
import test from "node:test";
import * as C from "../src/capacity.mjs";
import * as E from "../src/engine.mjs";
import * as K from "../src/equipment.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, guide, reopen, sheet, show } from "./helpers.mjs";

const totals = (lo, hi, weightLo, weightHi) => ({
  pieces: [],
  lowCuFt: lo,
  highCuFt: hi,
  lowLb: weightLo,
  highLb: weightHi,
});
const example = K.models[0];

test("volume and payload round independently without rounding earlier capacity displays", () => {
  const books = totals(220, 275, 4200, 6200);
  const ten = K.compare(books, example);
  assert.deepEqual(ten.bySpace, [1, 1]);
  assert.deepEqual(ten.byWeight, [2, 3]);
  assert.equal(ten.summary, "2–3 loads");
  assert.deepEqual(K.compare(books, K.models[1]).units, [1, 1]);
  assert.deepEqual(K.compare(books, K.models[2]).units, [1, 2]);
  const edge = totals(301.5, 301.5, 2850, 2850);
  assert.deepEqual(K.compare(edge, example).units, [1, 1]);
  assert.deepEqual(K.compare({ ...edge, highCuFt: 301.51 }, example).units, [1, 2]);
  assert.deepEqual(K.compare({ ...edge, highLb: 2850.01 }, example).units, [1, 2]);
  assert.deepEqual(K.compare(totals(341.71, 342, 10, 100), example).units, [2, 2]);
  const partial = K.compare(books, { ...example, payload: null });
  assert.equal(partial.units, null);
  assert.equal(partial.byWeight, null);
  assert.ok(partial.bySpace);
  assert.equal(K.compare(K.inventory(E.blank()), example).units, null);
});

test("known oversize and heavy items prevent a misleading combined result", () => {
  let b = guide();
  const id = b.items[1].id;
  b = apply(
    b,
    "size",
    { lowCuFt: "25", highCuFt: "30.5", lowLb: "1200", highLb: "3000", longestIn: "120" },
    id,
  );
  const band = K.inventory(reopen(b));
  assert.deepEqual([band.lowCuFt, band.highCuFt, band.lowLb, band.highLb], [27, 35.5, 1205, 3045]);
  assert.equal(band.estimated, 1);
  assert.equal(band.unknownDimensions, 1);
  assert.equal(band.unlisted, 33);
  const row = K.compare(band, example);
  assert.equal(row.units, null);
  assert.equal(row.long[0].id, id);
  assert.equal(row.heavy[0].id, id);
  assert.deepEqual(row.byWeight, [1, 2]);
  const page = show(b, "transport");
  assert.ok(
    page.includes("33 more boxes") &&
      page.includes("One piece could exceed") &&
      page.includes("Longer than"),
  );
  assert.ok(!page.includes("undefined"));
  const tryIt = C.loadCheck(b);
  const output = U.content(tryIt.calculate(dataFor({ equipment: example.key, load: "inventory" })));
  const [visible, details] = output.split('<details class="model">');
  assert.match(visible, /One piece could exceed/);
  assert.match(visible, /Longer than/);
  assert.ok(visible.includes(`${E.tag(b.items[1])} · ${b.items[1].label}`));
  assert.doesNotMatch(details, /One piece could exceed|Longer than/);
  assert.match(U.content(tryIt.body), /id="list-load".*27–35.5/);
  assert.equal(K.compare(band, K.models[1]).units[1], 1);
  assert.throws(() => sheet("size", b, b.items[0].id), /loose/);
  assert.throws(() => apply(b, "size", { lowCuFt: "35", highCuFt: "20" }, id));
  assert.throws(() => apply(b, "size", { lowLb: "55" }, id));
  assert.throws(() => apply(b, "size", { longestIn: "0" }, id));
  b = apply(b, "size", {}, id);
  assert.equal(b.worksheets.sizes.length, 0);
  assert.equal(K.inventory(b).estimated, 2);
});

test("a named box contributes once and a set-aside item never consumes space", () => {
  const b = guide();
  b.items[0].label = "Sofa, bed, wardrobe, heavy books";
  const band = K.inventory(b);
  assert.deepEqual([band.lowCuFt, band.highCuFt, band.lowLb, band.highLb], [14, 23, 95, 170]);
  assert.equal(band.pieces.length, 2);
  assert.equal(band.cartons, 1);
  assert.equal(band.pieces[0].label, "Packed box");
  assert.ok(!band.pieces.some((p) => p.item.label === "Stool"));
  const edited = apply(b, "size", { lowLb: "78.2", highLb: "92.2" }, b.items[1].id);
  assert.equal(K.inventory(edited).highLb, 137.2);
  assert.equal(K.inventory(edited).highCuFt, 50, "blank volume keeps rough table range");
});

test("all ten dated examples expose an original source and a separate custom calculator does not mutate the book", () => {
  const b = guide(),
    file = E.serialize(b);
  assert.equal(K.models.length, 10);
  assert.equal(K.models.filter((m) => m.family === "container").length, 4);
  const view = show(b, "transport");
  for (const m of K.models) {
    assert.ok(view.includes(m.name));
    assert.ok(
      m.urls.every((url) => /^https:\/\/www\.(uhaul|pods)\.com\//.test(url) && view.includes(url)),
    );
    assert.ok(m.payload > 0 && m.capacity > 0 && m.length > 0);
  }
  const input = {
    equipment: "custom",
    load: "manual",
    capacity: "1,016",
    payload: "5,700",
    lowCuFt: "900",
    highCuFt: "1100",
    lowLb: "5800",
    highLb: "6500",
  };
  const calc = (data) => U.content(C.loadCheck(b).calculate(dataFor(data)));
  const result = calc(input);
  assert.match(result, /2 loads/);
  assert.match(result, /By weight · 2/);
  assert.match(calc({ ...input, payload: "" }), /Need both ratings/);
  assert.match(calc({ ...input, highLb: "6", lowLb: "4" }), /smaller than a piece/);
  assert.match(calc({ equipment: "truck-15", load: "inventory" }), /unlisted boxes/);
  assert.throws(() => calc({ ...input, payload: "0" }));
  assert.throws(() => calc({ ...input, capacity: "125kg" }));
  assert.equal(file, E.serialize(b));
});
