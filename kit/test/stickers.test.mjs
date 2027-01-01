import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as L from "../src/labels.mjs";
import * as P from "../src/pages.mjs";
import * as X from "../src/planning.mjs";
import * as U from "../src/ui.mjs";
import { apply, reopen, sheet, show } from "./helpers.mjs";

const pack = {
  type: "item",
  label: "Desk chairs",
  quantity: 3,
  number: "5",
  room: "Studio",
  disposition: "move",
};
const trip = () => apply(E.example("2026-12-26"), "item", pack);
const assign = (b, i, codes, confirmed = true) =>
  apply(b, "stickers", { codes, confirmed }, b.items.at(i).id);
test("a printed number locates one group or carton. Prefixes and leading zeros matter", () => {
  let b = trip();
  const id = b.items.at(-1).id;
  b = assign(b, 0, "B-3");
  b = assign(b, 1, "003");
  b = assign(b, -1, "B-003, b 004\r\nRED 003");
  const original = E.serialize(b);
  b = reopen(b);
  assert.deepEqual(X.stickers(b, id), ["B003", "B004", "RED003"]);
  for (const raw of ["B003", " b-003 ", "b 004", "RED003"]) assert.equal(L.find(b, raw), id);
  assert.equal(L.find(b, "B-3"), b.items[0].id);
  assert.equal(L.find(b, "003"), b.items[1].id);
  for (const raw of ["03", "3", "B-03", "R-003", "RED-03", "C-003", "030", "BB003"])
    assert.throws(() => L.find(b, raw), /exact/);
  assert.equal(E.serialize(b), original);
  assert.equal(b.conditions.length, 0);
  assert.match(show(b, "truck"), /Find a mover sticker/);
  assert.match(show(b, "truck"), /Stickers · B003, B004, RED003/);
  assert.match(sheet("stickers", b, id), /Remove all stickers/);
  for (const scope of ["labels", "truck", "plan", "movers", "money"])
    assert.doesNotMatch(U.content(P.paper(b, scope)), /RED003|B004/);
  assert.match(U.content(P.paper(b, "truck", { stickers: true })), /B003, B004, RED003/);
  assert.doesNotMatch(E.calendar(b), /B003|RED003/);
});

test("reject collisions, overflowing assignments, unsafe text and unconfirmed changes", () => {
  const b = assign(trip(), 0, "B-003");
  for (const raw of ["A01,A02", "1\n2", "B-003", "B003", "B 003"])
    assert.throws(() => assign(b, 1, raw), /per piece|Box 01/);
  for (const raw of [
    "A-2,A2",
    "1,2,3,4",
    "",
    "\n",
    "QR: B003",
    "PIN 1234",
    "gate 3210",
    "https://example.test/B003",
    "tel:5551234",
    "1234567",
    "A--123",
    "A#12",
    "B ００２",
    "B\u200b003",
    "123.4",
    "A\t003",
    "Act 003",
    "B003\rC003",
    "🛻",
    " ".repeat(12501),
  ])
    assert.throws(() => assign(b, -1, raw), raw.slice(0, 40));
  assert.throws(() => assign(b, 1, "A-24", false), /printed/);
  assert.throws(() => assign(b, 0, "B 003"), /already/);
  assert.throws(
    () =>
      apply(
        b,
        "item",
        { number: 1, label: "Box", room: "Hall", type: "box", disposition: "donate" },
        b.items[0].id,
      ),
    /Confirm removal/,
  );
  assert.equal(E.cargo(b).received, 0);
});

test("corrections and erasure never create or alter a receipt. Quantity changes require an explicit release", () => {
  let b = assign(trip(), -1, "B003,B004,B005");
  const id = b.items.at(-1).id;
  assert.throws(() => apply(b, "item", { ...pack, quantity: 4 }, id), /Confirm removal/);
  const released = apply(b, "item", { ...pack, quantity: 4, clearStickers: true }, id);
  assert.equal(released.planning.stickers.length, 0);
  b = apply(
    b,
    "observe",
    { present: 2, damaged: 1, missing: 1, time: "2027-01-07T11:45" },
    id,
    "delivery",
  );
  const before = E.cargo(b);
  const after = assign(b, -1, "A003, A004");
  assert.deepEqual(E.cargo(after), before);
  assert.throws(() => L.find(after, "B-003"));
  assert.equal(L.find(after, "A003"), id);
  const cleared = reopen(apply(after, "eraseStickers", {}, id));
  assert.deepEqual(E.cargo(cleared), before);
  assert.doesNotMatch(E.serialize(cleared), /A004|A003|B004/);
  assert.equal(E.issues(cleared).length, 1);
  const removed = reopen(apply(after, "remove", {}, id, "items"));
  assert.throws(() => L.find(removed, "A003"));
  assert.equal(removed.planning.stickers.length, 0);
  assert.equal(removed.conditions.length, 0);
  assert.equal(removed.planning.counts.length, 0);
});
