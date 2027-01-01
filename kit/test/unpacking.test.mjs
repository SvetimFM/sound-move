import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as Finder from "../src/finder.mjs";
import * as F from "../src/forms.mjs";
import * as H from "../src/home.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, guide, reopen, sheet, show } from "./helpers.mjs";

const vectors = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/box-search.json", import.meta.url), "utf8"),
);
const time = "2027-01-17T19:01";

function receivedRows() {
  const b = E.blank();
  b.stage = "delivery";
  b.items = vectors.rows.map((row) => E.make({ ...row, packed: true, disposition: "move" }));
  b.conditions = b.items.map((item) =>
    E.make({ subjectId: item.id, status: "received", offerId: null, detail: null }),
  );
  return reopen(b);
}

function firstNight() {
  const b = apply(E.blank(), "list", {
    lines:
      "Room,Item,Quantity,Type,Plan\nKitchen,Kettle,1,Item,Move\nBedroom,Desk,1,Item,Move\nDining,Chairs,6,Item,Move\nHall,Coats,1,Box,Move\nOffice,Archive,1,Box,Move",
  });
  return apply(b, "stage", { stage: "delivery" });
}

test("use printed numbers and room words at home just as at the truck", () => {
  const b = receivedRows();
  const before = E.serialize(b);
  for (const { text, expected } of vectors.cases) {
    const view = E.home(b, text);
    const ids = new Set(view.groups.flatMap((g) => g.items).map((r) => r.item.id));
    assert.deepEqual(
      b.items.filter((item) => ids.has(item.id)).map((r) => r.number),
      expected,
      text,
    );
    assert.equal(view.found, expected.length, text);
  }
  assert.equal(E.serialize(b), before);
});

test("no accidental prefix hit in the room list", () => {
  const b = receivedRows();
  for (const [text, n] of [
    ["Box 7", 7],
    ["CAJA #007", 7],
    ["Box 0070", 70],
    ["Box 700", 700],
    ["item 77", 77],
  ]) {
    const matches = E.home(b, text).groups.flatMap((g) => g.items.map((r) => r.item.number));
    assert.deepEqual(matches, [n], text);
  }
});

test("count a first arrival at home even before there is a single confirmed item", () => {
  const b = firstNight();
  const screen = show(b, "items");
  assert.ok(screen.includes('id="home-search"'));
  assert.ok(screen.includes(`data-act="unpack" data-id="${b.items[0].id}"`));
  assert.equal(E.home(b).found, 0);
  const closed = reopen(apply(b, "stage", { stage: "closed" }));
  assert.ok(show(closed, "items").includes('id="home-search"'));
});

test("an unchecked correction already has a report and is ineligible for a quick receipt", () => {
  const b = firstNight();
  const noted = apply(
    b,
    "observe",
    { time, status: "unchecked", detail: "Open with care" },
    b.items[0].id,
    "delivery",
  );
  const line = E.cargo(noted).lines[0];
  assert.equal(line.status, "unchecked");
  assert.equal(Finder.quickStatus(line, "delivery"), null);
  assert.ok(
    !show(noted, "truck").includes(
      `data-act="mark" data-id="${line.item.id}" data-extra="received"`,
    ),
  );
});

test("single loss corrections require a deliberate review, including missing to damaged", () => {
  const b = guide();
  for (const row of E.cargo(b).lines) {
    const id = row.item.id;
    const before = E.serialize(b);
    const form = F.record("observe", b, id, "delivery");
    for (const status of ["unchecked", "received", "missing", "damaged"].filter(
      (x) => x !== row.status,
    )) {
      assert.throws(() => E.update(b, (n) => form.apply(n, dataFor({ status, time }))), /Confirm/);
      assert.equal(E.serialize(b), before);
      const next = apply(b, "observe", { status, time, reviewedLoss: true }, id, "delivery");
      assert.equal(E.cargo(next).lines.find((v) => v.item.id === id).status, status);
    }
  }
});

test("Home keeps an unfinished group out of rooms and its search opens only the chosen count", () => {
  let b = firstNight();
  const [kettle, desk, chairs, rack] = b.items;
  assert.ok(sheet("unpack", b, chairs.id).includes("Chairs × 6"));
  const start = b.conditions.length;
  b = reopen(
    apply(
      b,
      "unpack",
      { present: 4, damaged: 1, missing: 1, time, detail: "Bent frame" },
      chairs.id,
    ),
  );
  b = reopen(apply(b, "unpack", { status: "received", time }, rack.id));
  assert.equal(b.stage, "delivery");
  const all = E.home(b);
  assert.equal(all.boxes, 1);
  assert.equal(all.pieces, 0);
  assert.equal(all.partial, 4);
  assert.deepEqual(all.remaining, { box: 1, item: 3 });
  assert.deepEqual(all.absent, { box: 0, item: 1 });
  assert.equal(b.conditions.length, start + 2);
  const found = E.home(b, "chair dining");
  assert.equal(found.found, 0);
  assert.equal(found.pending.length, 1);
  assert.equal(found.pending[0].unchecked, 1);
  assert.equal(found.pending[0].line.damaged, 1);
  assert.equal(found.pending[0].line.item.id, chairs.id);
  const state = E.serialize(b);
  const confirm = { present: 6, damaged: 1, missing: 0, time };
  assert.throws(() => apply(b, "unpack", confirm, chairs.id), /Confirm/);
  assert.throws(() =>
    apply(b, "unpack", { ...confirm, present: 7, reviewedLoss: true }, chairs.id),
  );
  assert.equal(E.serialize(b), state);
  b = reopen(apply(b, "unpack", { ...confirm, reviewedLoss: true }, chairs.id));
  const after = E.home(b, "chair dining");
  assert.equal(after.pending.length, 0);
  assert.equal(after.found, 6);
  assert.equal(after.groups[0].items[0].line.damaged, 1);
  assert.equal(b.conditions[0].detail, "Bent frame");
  assert.deepEqual(
    E.cargo(b)
      .lines.filter((l) => !l.delivery)
      .map((l) => l.item.id),
    [kettle.id, desk.id, b.items[4].id],
  );
  assert.equal(E.home(b, "Box 4").boxes, 1);
  assert.equal(E.home(b, "Box 4").pieces, 0);
  assert.equal(E.home(b, "Item 4").found, 0);
  assert.equal(E.home(b, "Bent frame").found, 0);
});

test("a closed review retains original rooms and new rooms, never discarded rooms, calendar dates or previous notes", () => {
  let b = firstNight();
  const desk = b.items[1].id;
  b = apply(b, "unpack", { status: "received", time, detail: "Private margin" }, desk);
  b = apply(b, "placement", { room: "Earlier room", careOn: "2028-12-09" }, desk);
  b = reopen(apply(b, "stage", { stage: "closed" }));
  b = apply(b, "placement", { room: "Café corner", careOn: "2029-01-02" }, desk);
  const query = E.homeIndex(b);
  for (const q of ["bedroom desk", "DESK café", "corner", "ITEM 2", "Pieza 02", "#2"]) {
    assert.equal(query(q).found, 1, q);
  }
  for (const q of ["Private margin", "Earlier", "2028", "2029-01-02", "Gate 12", "Caja 02"]) {
    assert.equal(query(q).found, 0, q);
  }
  assert.equal(E.home(b).care.length, 1);
  const pending = reopen(
    apply(b, "unpack", { status: "unchecked", detail: "Check again", time }, desk),
  );
  assert.equal(E.home(pending, "desk").pending[0].item.id, desk);
  assert.equal(E.home(pending, "corner").pending.length, 0);
  assert.equal(E.home(pending, "desk").found, 0);
  assert.equal(E.home(pending).care.length, 0);
  assert.equal(E.home(pending).hidden.length, 1);
  assert.doesNotMatch(U.content(H.results(pending, "desk")), /corner|Earlier|Desk/);
  assert.throws(() => E.calendar(pending), /Choose a date/);
  assert.match(E.calendar(b), /Home care reminder/);
  assert.equal(pending.stage, "closed");
  const restored = reopen(apply(pending, "unpack", { status: "received", time }, desk));
  assert.equal(E.home(restored, "desk").groups[0].room, "Café corner");
  assert.equal(E.home(restored).care[0].latest.careOn, "2029-01-02");
  assert.match(E.calendar(restored), /Home care reminder/);
  assert.equal(E.home(restored, "Earlier").found, 0);
});

test("kept, absent and unchecked remain separate and a tag never crosses into sticker mode", () => {
  let b = firstNight();
  const [kettle, desk, chairs, box] = b.items;
  b = apply(b, "observe", { status: "withheld", time }, desk.id, "pickup");
  b = apply(b, "unpack", { status: "missing", time }, box.id);
  b = apply(b, "stickers", { codes: "B-003", confirmed: true }, kettle.id);
  b = apply(b, "stickers", { codes: "004", confirmed: true }, chairs.id);
  const q = E.homeIndex(reopen(b));
  assert.equal(q("b-003").pending.length, 0);
  assert.equal(q("b 003", true).pending[0].item.id, kettle.id);
  assert.equal(q("004", true).pending[0].item.id, chairs.id);
  assert.equal(q("004").pending[0].item.id, box.id);
  for (const tag of ["B03", "B3", "#004", "012", "Box 4", "", "4", "not a code"]) {
    const result = q(tag, true);
    assert.ok(result.message, tag);
    assert.equal(result.pending.length, 0, tag);
    assert.equal(result.found, 0, tag);
  }
  assert.deepEqual(q("").remaining, { box: 1, item: 7 });
  assert.deepEqual(q("").keptAside, { box: 0, item: 1 });
  assert.deepEqual(q("").absent, { box: 1, item: 0 });
  assert.ok(q("").pending.at(-1).line.withheld);
  assert.equal(q("Box #0").pending.length, 0);
  assert.match(q("Box #0").message, /tag/);
  assert.ok(q("Box 177").message === null);
  const bad = structuredClone(b);
  bad.planning.stickers[1].codes.push("B003");
  assert.ok(E.homeIndex(bad)("B-003", true).message.includes("Several"));
  assert.throws(() => E.validate(bad));
});

test("stale stage, plan, stickers, room, tally or remedy cannot be reused in a draft", () => {
  const b = firstNight();
  const id = b.items[0].id;
  const draft = F.record("unpack", b, id);
  const record = (book) =>
    E.update(book, (n) => draft.apply(n, dataFor({ status: "received", time })));
  for (const change of [
    (n) => (n.stage = "closed"),
    (n) => (n.stage = "pickup"),
    (n) => (n.profile.method = "self_move"),
    (n) => (n.selected = crypto.randomUUID()),
    (n) => (n.items[0].room = "Office"),
    (n) => (n.items[0].number = 93),
    (n) => (n.items = n.items.slice(1)),
  ]) {
    const copy = structuredClone(b);
    change(copy);
    assert.throws(() => record(copy), /changed/);
  }
  assert.throws(
    () => record(apply(b, "stickers", { codes: "A001", confirmed: true }, id)),
    /changed/,
  );
  assert.throws(() => record(apply(b, "unpack", { status: "missing", time }, id)), /changed/);
  const unrelated = apply(b, "unpack", { status: "received", time }, b.items[1].id);
  assert.equal(E.home(record(unrelated)).pieces, 2);
  const closed = reopen(apply(b, "stage", { stage: "pickup" }));
  assert.throws(() => F.record("unpack", closed, id), /delivery list/);
  const before = guide(),
    old = F.record("unpack", before, before.items[1].id);
  const changed = structuredClone(before);
  changed.updates.push(
    E.make({
      entryId: E.cargo(before).lines[1].issue.id,
      state: "open",
      remedy: "Fix it",
      amount: null,
    }),
  );
  assert.throws(() => old.apply(changed, dataFor({ status: "damaged", time })), /changed/);
});

test("the first screen bounds controls even for a full roster and renders pasted markup as text", () => {
  const b = E.blank();
  b.stage = "delivery";
  b.items = Array.from({ length: 300 }, (_, i) =>
    E.make({
      number: i + 1,
      room: "Study",
      label: i ? `Volume ${i + 1}` : '</li><img src=x onerror="run()">',
      type: "item",
      disposition: "move",
      fragile: i === 0,
      packed: true,
    }),
  );
  const valid = reopen(b);
  const original = E.serialize(valid);
  const page = U.content(H.panel(valid));
  assert.equal(page.match(/data-act="unpack"/g).length, 8);
  assert.match(page, /Next checks/);
  assert.doesNotMatch(page, /<img|Volume 300/);
  assert.match(page, /&lt;img/);
  const search = E.homeIndex(valid);
  assert.equal(search("Item 300").pending[0].item.label, "Volume 300");
  assert.ok(search("x".repeat(121)).message);
  assert.equal(search("No match").pending.length, 0);
  assert.equal(E.serialize(valid), original);
  for (const item of b.items)
    b.conditions.push(
      E.make({ subjectId: item.id, status: "received", detail: null, offerId: null }),
    );
  const finished = U.content(H.panel(reopen(b)));
  assert.doesNotMatch(finished, /Next checks|Still checking|Volume 300/);
  assert.match(finished, /Next arrivals/);
  assert.equal(finished.match(/data-act="unpack"/g).length, 18);
});
