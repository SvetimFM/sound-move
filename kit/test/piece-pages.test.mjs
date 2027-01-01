import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as K from "../src/equipment.mjs";
import * as Finder from "../src/finder.mjs";
import * as L from "../src/labels.mjs";
import * as P from "../src/pages.mjs";
import * as Pages from "../src/piecepages.mjs";
import * as X from "../src/planning.mjs";
import * as Space from "../src/space.mjs";
import * as U from "../src/ui.mjs";
import { apply, show } from "./helpers.mjs";
import { ids, inventory, mixed, stats, traverse } from "./piece-lists.mjs";

const expected = (b, page) =>
  page === "truck"
    ? b.items.filter((i) => i.disposition === "move")
    : [...new Set(b.items.map((i) => i.room))].flatMap((room) =>
        b.items.filter((item) => item.room === room),
      );
const form = (book, page, mode = "pickup") => U.content(P.view(book, page, mode, true));
test("B2153–56, B2192–94 • full traversal in both directions with bounded initial markup", () => {
  assert.equal(Pages.limit, 16);
  for (const length of [0, 1, 15, 16, 17, 31, 32, 33, 247, 1000]) {
    const b = inventory(length);
    for (const page of ["items", "truck"]) {
      const first = form(b, page),
        metrics = stats(first),
        wanted = expected(b, page).map((r) => r.id);
      assert.equal(metrics.lines, Math.min(length, 16));
      assert.equal(first.includes("data-piece-page"), length > 16);
      assert.equal(first.includes("pieceTurn"), length > 16);
      assert.deepEqual(ids(first), wanted.slice(0, 16));
      assert.ok(metrics.bytes < 100000, JSON.stringify(metrics));
      assert.ok(metrics.elements < 155, JSON.stringify(metrics));
      const forward = traverse(b, page);
      const back = traverse(b, page, "pickup", true);
      assert.deepEqual(forward.flatMap(ids), wanted);
      assert.deepEqual(
        back.flatMap((p) => ids(p).reverse()),
        [...wanted].reverse(),
      );
      assert.ok(forward.every((h) => ids(h).length <= 16 && stats(h).elements < 155));
      assert.equal(forward.length, Math.ceil(length / 16));
      if (length > 16) {
        assert.doesNotMatch(forward[0], /data-act="pieceTurn" data-id="-1"/);
        assert.doesNotMatch(forward.at(-1), /data-act="pieceTurn" data-id="1"/);
        assert.match(forward.at(-1), /data-act="pieceTurn" data-id="-1"/);
      }
    }
  }
});
test("B2156, B2175, B2182 • room name on each page, names escaped, controls identify the tag", () => {
  const b = inventory(47, 1);
  const name = 'Ben & Co <i> "Room" é';
  for (const item of b.items) item.room = name;
  b.items[24].label = "<button data-act='mark'>Tea</button>";
  X.use(b).groups.push({ itemId: b.items[24].id, quantity: 25 });
  E.validate(b);
  for (const h of traverse(b, "items")) {
    assert.match(h, /Ben &amp; Co &lt;i&gt; &quot;Room&quot; é/);
    assert.ok(h.includes("Add to Ben &amp;"));
    assert.ok(h.includes("Count items in Ben &amp;"));
    assert.doesNotMatch(h, /<i>|<button data-act='mark'/);
  }
  const page = traverse(b, "items")[1];
  assert.match(page, /&lt;button data-act=&#39;mark&#39;/);
  assert.match(page, /Item 25 · [^<]*all 25 pieces/);
  assert.match(page, /Size<span class="sr"> · Item 25/);
  const truck = traverse(b, "truck")[1];
  assert.ok(truck.includes('Count loaded<span class="sr"> · Item 25 · 25 pieces'));
  assert.ok(!truck.includes(`data-act="mark" data-id="${b.items[24].id}"`));
  const distinct = inventory(1000, 1000);
  const visible = traverse(distinct, "items");
  assert.deepEqual(
    visible.flatMap(ids),
    distinct.items.map((i) => i.id),
  );
  assert.equal(
    visible.reduce((n, s) => n + s.match(/class="room"/g).length, 0),
    1000,
  );
});
test("B2157–60, B2169, B2173–74, B2189 • compare mixed results with a second enumeration", () => {
  for (const length of [16, 17, 65, 247, 1000]) {
    const b = inventory(length, 13);
    for (const item of b.items) {
      const n = item.number;
      item.label = n % 3 ? "Böoks" : "Green plate";
      item.disposition = n % 7 ? "move" : "donate";
      item.packed = item.disposition === "move" && n % 5 === 0;
      if (n % 6 === 0) X.use(b).groups.push({ itemId: item.id, quantity: 5 });
      if (item.disposition === "move" && n % 11 === 0) {
        const row = E.make({ subjectId: item.id, status: "loaded", detail: null, offerId: null });
        b.conditions.push(row);
        if (n % 6 === 0)
          X.use(b).counts.push({
            conditionId: row.id,
            point: "pickup",
            tally: { expected: 5, present: 5, missing: 0, damaged: 0 },
          });
      }
    }
    E.validate(b);
    for (const page of ["items", "truck"]) {
      const ordered = expected(b, page);
      const source = P.pieceList(b, page, "pickup");
      for (const pending of [false, true]) {
        for (const [query, match] of [
          ["", () => true],
          ["green", (i) => i.number % 3 === 0],
          ["bOoks", (i) => i.number % 3 !== 0],
          ["room 10", (i) => i.room === "Room 10"],
          ["item #0017", (i) => i.number === 17],
          ["#0", () => false],
          ["<img>", () => false],
          ["a".repeat(121), () => false],
        ]) {
          const result = Finder.select(source.rows, query, pending);
          const open = (i) =>
            page === "items" ? i.disposition === "move" && !i.packed : i.number % 11 !== 0;
          const want = ordered.filter((i) => match(i) && (!pending || open(i)));
          const rows = source.rows.filter((r) => result.ids.has(r.id));
          const initial = Pages.locate(rows);
          assert.deepEqual(
            [...result.ids],
            want.map((i) => i.id),
            `${page} ${length} ${query} ${pending}`,
          );
          assert.equal(
            initial.count,
            want.reduce((n, i) => n + (i.number % 6 === 0 ? 5 : 1), 0),
          );
          const found = [];
          for (let offset = 0; offset < want.length; offset += 16) {
            const chunk = Pages.locate(rows, offset);
            assert.equal(chunk.number, offset / 16 + 1);
            assert.equal(
              chunk.units,
              want.slice(offset, offset + 16).reduce((n, i) => n + (i.number % 6 === 0 ? 5 : 1), 0),
            );
            found.push(...chunk.page.map((r) => r.id));
          }
          assert.deepEqual(
            found,
            want.map((i) => i.id),
          );
        }
      }
    }
  }
});
test("B2158, B2160, B2165–66, B2181–84 • late warnings, size and prints still see the whole inventory", () => {
  let b = mixed();
  const last = b.items.at(-1);
  b = apply(
    b,
    "size",
    { lowCuFt: "350", highCuFt: "400", lowLb: "3500", highLb: "4400", longestIn: "350" },
    last.id,
  );
  const before = E.serialize(b);
  const pick = P.pieceList(b, "truck", "pickup");
  const tags = Finder.select(pick.rows, "007", false);
  assert.deepEqual([...tags.ids], [b.items[6].id]);
  assert.equal(L.find(b, "007"), b.items[172].id);
  assert.equal(Pages.locate(pick.rows, 0, b.items[172].id).number, 11);
  const first = show(b, "items");
  assert.match(first, /Before you pack/);
  assert.ok(first.includes("line needs review") || first.includes("Possible danger"));
  assert.doesNotMatch(first, /data-act="item" data-id="never"/);
  const items = traverse(b, "items").join("");
  assert.ok(items.includes(`data-extra="${last.id}"`));
  const firstTruck = form(b, "truck");
  assert.match(firstTruck, /0 of 252 loaded/);
  assert.ok(firstTruck.indexOf("Help at the truck") < firstTruck.indexOf('id="piece-pages"'));
  assert.ok(firstTruck.indexOf("Back to truck") < firstTruck.indexOf('id="matching-pieces"'));
  assert.equal(Pages.locate(pick.rows).count, 252);
  const band = K.inventory(b);
  const review = new Space.Trial(b);
  assert.equal(review.lines.find((r) => r.id === last.id).highCuFt, 400);
  assert.equal(review.summary.before.high, band.highCuFt);
  assert.ok(K.compare(band, K.models[0]).heavy.some((i) => i.id === last.id));
  const copy = U.content(P.paper(b, "truck", { names: true, stickers: true }));
  assert.match(copy, /Item 247/);
  assert.match(copy, /Leaking battery/);
  assert.match(copy, /Box 07/);
  assert.ok(copy.includes("007"));
  for (const paper of [copy, U.content(P.paper(b, "labels")), U.content(P.paper(b, "plan"))])
    assert.doesNotMatch(
      paper,
      /piece-pages|piece-range|pieceTurn|List page|data-find-id|data-piece-page/,
    );
  assert.equal(E.serialize(b), before);
});
test("B2172–73, B2186, B2191 • page and target values clamp or fail closed", () => {
  const rows = P.pieceList(inventory(33), "truck", "delivery").rows;
  const last = Pages.locate(rows, 8000);
  assert.deepEqual(
    [last.start, last.end, last.length, last.number, last.pages],
    [32, 33, 33, 3, 3],
  );
  const fewer = Pages.locate(rows.slice(0, 32), last.start);
  assert.deepEqual([fewer.start, fewer.end], [16, 32]);
  assert.equal(Pages.locate([], last.start).number, 0);
  assert.equal(Pages.locate(rows, last.start, rows[3].id).start, 0);
  assert.equal(Pages.at("2", last), 16);
  for (const raw of [
    "",
    0,
    2,
    null,
    " 3",
    "03",
    "3.0",
    "0",
    "-1",
    "4",
    "99",
    "2e0",
    "<i>",
    "1\n",
    Infinity,
  ])
    assert.equal(Pages.at(raw, last), null);
});
