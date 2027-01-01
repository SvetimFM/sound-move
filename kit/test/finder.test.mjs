import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as Finder from "../src/finder.mjs";
import * as L from "../src/labels.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { apply, reopen, show } from "./helpers.mjs";

const vectors = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/box-search.json", import.meta.url), "utf8"),
);
function sample() {
  const b = E.blank();
  b.profile.pickupOn = "2028-02-26";
  b.items = vectors.rows.map((r) => E.make({ ...r, packed: false, disposition: "move" }));
  return reopen(b);
}
test("household tags are exact while words search the room and label together", () => {
  const b = sample();
  const original = E.serialize(b);
  for (const [tab, mode] of [
    ["truck", "pickup"],
    ["truck", "delivery"],
    ["items", "delivery"],
  ]) {
    const rows = Finder.index(b, tab, mode);
    for (const { text, expected } of vectors.cases) {
      const result = Finder.select(rows, text, false);
      assert.deepEqual(
        b.items.filter((r) => result.ids.has(r.id)).map((r) => r.number),
        expected,
        text,
      );
      assert.equal(result.pieces, expected.length);
    }
  }
  assert.equal(E.serialize(b), original);
});

test("pending delivery counts whole lines. Missing and damaged stay visible as issues", () => {
  const lines = ["Room,Item,Quantity,Type,Plan"];
  for (let i = 1; i <= 201; i++) lines.push(`Room ${i % 8},Book ${i},1,Item,Move`);
  lines.push(
    "Dining,Chairs,6,Item,Move",
    "Hall,Lamps,12,Item,Move",
    "Study,Prints,24,Item,Move",
    "Den,Stools,4,Item,Move",
  );
  for (let i = 1; i <= 21; i++) lines.push(`Room ${i % 8},Blue dishes ${i},1,Box,Move`);
  lines.push("Kitchen,Table,1,Item,Donate");
  let b = apply(E.blank(), "list", { lines: lines.join("\n") });
  const id = b.items[201].id;
  const find = (q, stage = "delivery", pending = true, tab = "truck") =>
    Finder.select(Finder.index(b, tab, stage), q, pending);
  assert.equal(find("").count, 226);
  assert.equal(find("").pieces, 268);
  assert.equal(find("dishes").pieces, 21);
  assert.equal(find("table").count, 0);
  assert.equal(find("table", "pickup", false, "items").count, 1);
  assert.equal(find("table", "pickup", true, "items").count, 0);
  assert.equal(find("item 202").pieces, 6);
  assert.equal(find("box 202").pieces, 0);
  b = apply(b, "observe", { present: 6, time: "2028-02-26T10:00" }, id, "pickup");
  assert.equal(find("chairs", "pickup").count, 0);
  assert.equal(find("chairs").count, 1);
  b = apply(
    b,
    "observe",
    { present: 4, damaged: 1, missing: 1, time: "2028-02-27T13:00" },
    id,
    "delivery",
  );
  assert.equal(find("chairs").count, 1);
  assert.equal(find("chairs").pieces, 6);
  assert.equal(E.cargo(b).unchecked, 263);
  b = reopen(
    apply(
      b,
      "observe",
      { present: 4, damaged: 1, missing: 2, reviewedLoss: true, time: "2028-02-27T14:00" },
      id,
      "delivery",
    ),
  );
  const c = E.cargo(b);
  const before = E.serialize(b);
  assert.equal(find("chairs").count, 0);
  assert.equal(find("chairs", "delivery", false).count, 1);
  assert.equal(find("").pieces, 262);
  assert.deepEqual([c.total, c.received, c.damaged, c.missing, c.unchecked], [268, 4, 1, 2, 262]);
  assert.match(show(b, "issues"), /Chairs/);
  assert.equal(E.serialize(b), before);
});

test("carrier stickers, note text and statuses never become tag or name matches", () => {
  let b = sample();
  const id = b.items[1].id;
  b = apply(b, "stickers", { codes: "007", confirmed: true }, id);
  b = apply(
    b,
    "observe",
    { status: "withheld", detail: "Green baggage", time: "2028-02-26T13:00" },
    id,
    "pickup",
  );
  const rows = Finder.index(b, "truck", "pickup");
  assert.deepEqual([...Finder.select(rows, "007", false).ids], [b.items[0].id]);
  assert.equal(L.find(b, "007"), id);
  assert.equal(Finder.select(rows, "green baggage", false).count, 0);
  assert.equal(Finder.select(rows, "17", false).count, 1);
  assert.equal(Finder.select(rows, "17", true).count, 0);
  assert.equal(Finder.select(Finder.index(b, "truck", "delivery"), "17", true).count, 0);
  const html = show(b, "truck");
  assert.match(html, /Find a mover sticker/);
  assert.match(html, /For the mover’s number/);
});

test("a local query never enters a copy, calendar or printout", () => {
  const b = sample(),
    raw = E.serialize(b);
  const before = ["labels", "truck", "plan"].map((key) => U.content(P.paper(b, key)));
  for (const page of ["truck", "items"]) {
    const h = show(b, page);
    assert.equal((h.match(/id="piece-search"/g) ?? []).length, 1);
    assert.equal((h.match(/data-find-id="/g) ?? []).length, b.items.length);
    assert.match(h, /aria-controls="matching-pieces"/);
    const rows = Finder.index(b, page, "delivery");
    for (const q of ["<svg onload=bad()>", "*?", "[", "a".repeat(9000)]) {
      const r = Finder.select(rows, q, false);
      assert.equal(r.count, 0);
      assert.ok(!r.summary.includes(q));
    }
  }
  assert.equal(E.serialize(b), raw);
  assert.ok(!E.calendar(b).includes("piece-search"));
  assert.deepEqual(
    ["labels", "truck", "plan"].map((key) => U.content(P.paper(b, key))),
    before,
  );
  for (const page of before)
    assert.doesNotMatch(
      page,
      /piece-search|data-find-id|pending-pieces|id="piece-results"|Café cups/,
    );
});

// Minimal surface used by the controller. Real browser checks cover layout.
function screen(book) {
  const focus = [];
  const input = {
    value: "",
    focus() {
      focus.push("search");
    },
  };
  const checkbox = { checked: false };
  const status = {
    textContent: "",
    focus() {
      focus.push("status");
    },
    scrollIntoView() {},
  };
  const rows = book.items.map((item) => ({
    dataset: { findId: item.id },
    hidden: false,
    focus() {
      focus.push(item.number);
    },
    scrollIntoView() {},
  }));
  const room = {
    hidden: false,
    querySelector() {
      return rows.find((r) => !r.hidden);
    },
  };
  const list = {
    querySelectorAll(sel) {
      return sel === ".room" ? [room] : rows;
    },
    querySelector() {
      return room.querySelector();
    },
  };
  const controls = {
    "#piece-search": input,
    "#pending-pieces": checkbox,
    "#piece-results": status,
    "#matching-pieces": list,
  };
  return {
    input,
    checkbox,
    status,
    rows,
    focus,
    room,
    querySelector(sel) {
      return controls[sel];
    },
  };
}
test("an active filter survives a mark and leaves focus in view. New moves and screens start clean", () => {
  const b = sample(),
    s = new Finder.Session();
  const first = screen(b);
  s.mount(first, b, "truck", "pickup");
  first.input.value = "box 7";
  first.checkbox.checked = true;
  s.filter();
  assert.deepEqual(
    first.rows.filter((r) => !r.hidden),
    [first.rows[0]],
  );
  const c = apply(
    b,
    "observe",
    { status: "loaded", time: "2028-02-26T13:00" },
    b.items[0].id,
    "pickup",
  );
  const next = screen(c);
  s.mount(next, c, "truck", "pickup");
  assert.equal(next.input.value, "box 7");
  assert.ok(next.room.hidden && next.checkbox.checked);
  assert.match(next.status.textContent, /No matching/);
  assert.equal(s.afterMark(next.rows[0]), true);
  assert.deepEqual(next.focus, ["status"]);
  const delivery = screen(c);
  s.mount(delivery, c, "truck", "delivery");
  assert.ok(!delivery.room.hidden && !delivery.rows[0].hidden);
  assert.equal(s.afterMark(delivery.rows[0]), false);
  s.jump();
  assert.deepEqual(delivery.focus, [7]);
  s.reveal(delivery.rows[1]);
  assert.equal(delivery.input.value, "");
  assert.ok(!delivery.checkbox.checked && delivery.rows.every((r) => !r.hidden));
  delivery.input.value = "Private search";
  s.filter();
  const other = screen(c);
  s.mount(other, c, "items", "delivery");
  assert.equal(other.input.value, "");
  other.input.value = "keep out";
  s.filter();
  s.clear(true);
  assert.deepEqual(other.focus, ["search"]);
  other.input.value = "keep out again";
  s.forget();
  const secondBook = screen(b);
  s.mount(secondBook, b, "items", "delivery");
  assert.equal(secondBook.input.value, "");
  assert.equal(secondBook.rows.filter((r) => !r.hidden).length, b.items.length);
});
