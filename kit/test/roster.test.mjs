import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as Lists from "../src/lists.mjs";
import * as X from "../src/planning.mjs";
import * as Roster from "../src/roster.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, reopen, sheet, show } from "./helpers.mjs";
import { roomCopy } from "./room-copy.mjs";

function blank() {
  const b = E.blank();
  b.profile.toCity = "Tacoma";
  b.profile.toState = "WA";
  return b;
}
const instructions = (b, lines = Roster.sample) => Roster.start(b, dataFor({ lines }));
const content = (view) => U.content(F.sheet(view));
const checks = dataFor({ checkedList: true, keepDuplicates: true });
const single = dataFor({ checkedList: true });
const save = (b, view, fd = checks) => E.update(b, (n) => view.apply(n, fd));

test("an inventory starts as a review with no one-step save, including the example", () => {
  const b = blank();
  assert.match(show(b, "items"), /Bring in a list/);
  const html = sheet("list", b);
  for (const text of [
    'type="file"',
    "Try sample rows",
    'lang="es"',
    "Review list",
    'spellcheck="false"',
    "CSV",
  ])
    assert.ok(html.includes(text), text);
  assert.equal(F.record("list", b).apply, undefined);
  const d = instructions(b);
  const view = Roster.page(b, d);
  const markup = content(view);
  assert.match(markup, /type="submit" disabled/);
  assert.match(markup, /6 loose pieces and 1 box going. 1 staying behind/);
  assert.match(markup, /Box 3 · Plates/);
  assert.doesNotMatch(markup, /name="keepDuplicates"/);
  assert.throws(() => save(b, view), { code: "approval" });
  assert.equal(Roster.approval(view, single), true);
  assert.equal(Roster.approval(view, dataFor({})), false);
  assert.throws(() => save(b, view), { code: "approval" });
  assert.ok(Roster.approval(view, single));
  const saved = save(b, view, single);
  assert.equal(b.items.length, 0);
  assert.throws(() => save(b, view), { code: "approval" });
  const copy = reopen(saved);
  assert.deepEqual(
    copy.items.map((i) => [i.number, i.label, i.type, i.disposition, i.fragile, i.packed]),
    [
      [1, "Chair", "item", "move", false, false],
      [2, "Bed", "item", "donate", false, false],
      [3, "Plates", "box", "move", true, false],
    ],
  );
  assert.equal(X.amount(copy, copy.items[0].id), 6);
  assert.equal(E.cargo(copy).total, 7);
  assert.equal(E.cargo(copy).loaded, 0);
  assert.deepEqual(copy.entries, []);
  assert.deepEqual(copy.conditions, []);
  assert.equal(saved.demo, false);
});

test("the current counts, separate names and corrections must be approved together", () => {
  const b = apply(blank(), "list", { room: "Salón", lines: "Lámpara" });
  let d = instructions(b, "SALÓN:\nLámpara\nMesa\nMESA\nSilla");
  const result = Roster.summarize(b, d);
  assert.deepEqual(result.already, new Set([2]));
  assert.deepEqual(result.dupes, new Set([2, 3, 4]));
  assert.equal(result.newRooms, 0);
  assert.deepEqual(
    result.chosen.map((i) => i.room),
    Array(4).fill("Salón"),
  );
  const initial = Roster.page(b, { ...d, only: true });
  assert.doesNotMatch(content(initial), /Silla/);
  assert.match(content(initial), /Already on your list/);
  assert.equal(Roster.approval(initial, single), false);
  assert.ok(Roster.approval(initial, checks));
  assert.throws(() => save(b, initial, single), { code: "duplicate" });
  const skipped = Roster.toggle(d, 4);
  assert.ok(content(Roster.page(b, skipped)).includes("Restore"));
  assert.deepEqual(Roster.toggle(skipped, 4).skipped, []);
  const editor = content(Roster.editor(d, 3));
  for (const field of ["room", "label", "type", "disposition", "qty", "fragile"])
    assert.ok(editor.includes(`name="${field}"`));
  const fix = {
    room: "Cocina",
    label: "Banco",
    type: "item",
    disposition: "move",
    qty: 6,
    fragile: true,
  };
  for (const [edit, code] of [
    [{ qty: "-2" }, "quantity"],
    [{ qty: 501 }, "quantity"],
    [{ label: "2 x desk" }, "twoCounts"],
    [{ type: "box" }, "box"],
    [{ room: "Gate code" }, "privateText"],
  ])
    assert.throws(() => Roster.revise(d, 3, dataFor({ ...fix, ...edit })), { code, line: 3 });
  assert.equal(d.rows[1].label, "Mesa");
  d = Roster.revise(d, 3, dataFor(fix));
  d = Roster.toggle(d, 2);
  const view = Roster.page(b, { ...d, only: true });
  assert.equal(view.draft.only, false);
  assert.throws(() => save(b, view), { code: "approval" });
  assert.ok(Roster.approval(view, single));
  const copy = save(b, view, single);
  assert.deepEqual(
    copy.items.map((i) => i.label),
    ["Lámpara", "Banco", "MESA", "Silla"],
  );
  assert.equal(copy.items[1].room, "Cocina");
  assert.equal(copy.items[1].fragile, true);
  assert.equal(E.cargo(copy).total, 9);
  const again = Roster.page(b, d);
  assert.ok(Roster.approval(again, single));
  again.draft.rows[1].quantity = 99;
  assert.throws(() => save(b, again), { code: "approval" });
  assert.equal(Roster.approval(again, single), false);
  assert.equal(b.items.length, 1);
});

test("renamed or full inventory, changed stage, and ambiguous rooms cannot take an old review", () => {
  const b = apply(blank(), "list", { room: "Study", lines: "Desk\nLamp" });
  const d = instructions(b);
  const view = Roster.page(b, d);
  assert.ok(Roster.approval(view, single));
  const moved = E.update(b, (n) => {
    n.items[0].room = "Room two";
  });
  assert.throws(() => save(moved, view), { code: "stale" });
  assert.throws(() => save({ ...b, stage: "delivery" }, view), { code: "stale" });
  assert.throws(() => Roster.entry({ ...b, stage: "closed" }), /Reopen/);
  const ambiguous = E.update(b, (n) => {
    n.items[0].room = "STUDY";
  });
  assert.throws(() => Roster.page(ambiguous, instructions(ambiguous, "study:\nPaper")), {
    code: "ambiguous",
    line: 2,
  });
  const none = Roster.page(b, [2, 3, 4].reduce(Roster.toggle, d));
  assert.equal(none.possible, false);
  assert.equal(Roster.approval(none, checks), false);
  assert.throws(() => Roster.toggle(d, 5), { code: "stale" });
  const almost = blank();
  for (let i = 1; i <= 999; i++)
    almost.items.push(E.make({ ...b.items[0], number: i, id: crypto.randomUUID() }));
  const full = Roster.page(almost, instructions(almost));
  assert.equal(full.possible, false);
  assert.match(content(full), /shorter list/);
  const one = Roster.page(almost, Roster.toggle(Roster.toggle(full.draft, 2), 3));
  assert.ok(Roster.approval(one, single));
  const final = save(almost, one);
  assert.equal(final.items.length, 1000);
  assert.equal(final.items.at(-1).number, 1000);
});

test("a 247-piece, 21-carton move can be checked a page at a time and counted again at delivery", () => {
  let b = blank();
  const rows = ["Room,Item,Quantity,Type,Plan"];
  for (let i = 1; i <= 201; i++) rows.push(`Room ${i % 8},Book ${i},1,Item,Move`);
  rows.push(
    "Dining,Chairs,6,Item,Move",
    "Hall,Lamps,12,Item,Move",
    "Study,Prints,24,Item,Move",
    "Den,Stools,4,Item,Move",
  );
  for (let i = 1; i <= 21; i++) rows.push(`Room ${i % 8},Unpacked supplies ${i},1,Box,Move`);
  rows.push("Kitchen,Table,1,Item,Donate");
  assert.throws(() => instructions(b, [...rows, "Kitchen,Stools,0,Item,Move"].join("\n")), {
    code: "quantity",
    line: 229,
  });
  assert.equal(b.items.length, 0);
  const d = instructions(b, rows.join("\n"));
  const s = Roster.summarize(b, d);
  assert.deepEqual([s.pieces, s.boxes, s.excluded, s.newRooms, s.roomCount], [247, 21, 1, 13, 13]);
  const rendered = [];
  let last;
  for (let i = 0; i < 12; i++) {
    last = Roster.page(b, { ...d, page: i });
    const html = content(last);
    assert.ok(html.includes(`Page ${i + 1} of 12`));
    for (const match of html.matchAll(/id="review-line-(\d+)"/g)) rendered.push(Number(match[1]));
  }
  assert.deepEqual(
    rendered,
    Array.from({ length: 227 }, (_, i) => i + 2),
  );
  assert.ok(Roster.approval(last, single));
  b = reopen(save(b, last));
  const truck = E.cargo(b);
  assert.equal(truck.lines.length, 226);
  assert.equal(truck.total, 268);
  assert.equal(truck.unchecked, 268);
  assert.equal(b.items.filter((i) => i.type === "box").length, 21);
  assert.equal(
    b.items.every((i) => !i.packed),
    true,
  );
  const chairs = b.items[201].id;
  b = apply(b, "observe", { present: 6, time: "2028-02-26T13:00" }, chairs, "pickup");
  b = apply(
    b,
    "observe",
    { present: 4, damaged: 1, missing: 1, time: "2028-02-27T13:00" },
    chairs,
    "delivery",
  );
  const after = reopen(b);
  const c = E.cargo(after);
  assert.deepEqual(
    [c.total, c.loaded, c.received, c.damaged, c.missing, c.unchecked],
    [268, 6, 4, 1, 1, 263],
  );
  const extra = apply(after, "list", { lines: "Study:\nBook case" });
  assert.deepEqual(extra.conditions, after.conditions);
  assert.equal(E.cargo(extra).total, 269);
  assert.deepEqual(extra.planning.counts, after.planning.counts);
});

test("the actual Spanish table reviewed on the web opens through Swift's Seattle importer", () => {
  const raw = readFileSync(
    new URL("../../schemas/vectors/seattle-rooms.json", import.meta.url),
    "utf8",
  ).trim();
  assert.equal(roomCopy(), raw);
  assert.doesNotMatch(raw, /Excluir esto|Habitación|Artículo|\.csv|source|checkedList/);
  const b = E.parseBook(raw);
  assert.equal(E.cargo(b).total, 9);
  assert.equal(E.cargo(b).loaded, 0);
  assert.deepEqual(
    b.items.map((i) => [i.label, i.room, X.amount(b, i.id), i.disposition, i.type]),
    [
      ["Silla", "Comedor", 6, "move", "item"],
      ["Lámpara", "Salón", 1, "move", "item"],
      ["Lámpara", "Salón", 1, "move", "item"],
      ["Cama", "Dormitorio", 1, "donate", "item"],
      ["Platos, tazas", "Cocina", 1, "move", "box"],
      ["Casa de muñecas", "Estudio", 3, "storage", "item"],
    ],
  );
});

test("source file reads have no lasting name, accept bounded UTF-8, replace safely and cancel even on error", async () => {
  const selection = new Roster.FileSelection();
  const file = new File([Roster.sample], "Private name.CsV");
  assert.deepEqual(await selection.read(file), { format: "csv", lines: Roster.sample });
  assert.equal(selection.busy, false);
  for (const [bytes, name, code] of [
    [new Uint8Array(Lists.limit + 1), "n.txt", "size"],
    ["", "n.txt", "empty"],
    ["error", "n.xlsx", "encoding"],
    [Uint8Array.of(255), "n.tsv", "encoding"],
    ["Sofa\u0000", "n.csv", "encoding"],
  ]) {
    await assert.rejects(selection.read(new File([bytes], name)), { code });
    assert.equal(selection.busy, false);
  }
  const boundary = `Sofá\n${"\n".repeat(Lists.limit - 6)}`;
  assert.deepEqual(await selection.read(new File([boundary], "n.txt")), {
    lines: boundary,
    format: "auto",
  });
  function pending() {
    const { resolve, reject, promise } = Promise.withResolvers();
    const request = selection.read({
      size: 1,
      name: "test.txt",
      slice(from, to) {
        assert.equal(from, 0);
        assert.equal(to, Lists.limit + 1);
        return { arrayBuffer: () => promise };
      },
    });
    return { resolve, reject, request };
  }
  const old = pending();
  assert.equal(selection.busy, true);
  const current = pending();
  old.reject(new Error("Don't show this"));
  assert.equal(await old.request, null);
  assert.equal(selection.busy, true);
  current.resolve(Uint8Array.of(65).buffer);
  assert.deepEqual(await current.request, { format: "auto", lines: "A" });
  const late = pending();
  selection.cancel();
  late.resolve(Uint8Array.of(65).buffer);
  assert.equal(await late.request, null);
  const next = pending();
  next.resolve(Uint8Array.of(65, 66).buffer);
  await assert.rejects(next.request, { code: "encoding" });
  assert.equal(selection.busy, false);
});

test("pasted text is rendered as text even when returning to edit a rejected source", () => {
  const b = blank();
  const lines = "Studio:\n</textarea><script>alert(1)</script>";
  const markup = content(Roster.entry(b, { lines }));
  assert.ok(markup.includes("&lt;/textarea&gt;"));
  assert.doesNotMatch(markup, /<script>/);
  assert.throws(() => instructions(b, lines), { code: "privateText", line: 2 });
});

test("review, fix and reopen an X name without changing a second item's size", () => {
  const b = blank();
  let d = instructions(b, "Entry:\n2 Xbox controllers\n8 × 10 rug\n3x Lamps");
  const first = Roster.page(b, d);
  assert.equal(Roster.summarize(b, d).pieces, 5);
  const markup = content(first);
  assert.equal(markup.split(Lists.numberHint).length - 1, 2);
  assert.match(markup, /1 × 2 Xbox controllers/);
  const skipped = Roster.toggle(d, 2);
  const reduced = content(Roster.page(b, skipped));
  assert.ok(!reduced.includes('Edit<span class="sr"> line 2'));
  assert.equal(reduced.split(Lists.numberHint).length - 1, 1);
  assert.equal(content(Roster.page(b, Roster.toggle(skipped, 2))), markup);
  d = Roster.revise(
    d,
    2,
    dataFor({
      label: "Xbox controllers",
      qty: "2",
      room: "Entry",
      type: "item",
      disposition: "move",
    }),
  );
  const revised = Roster.page(b, d);
  assert.equal(content(revised).split(Lists.numberHint).length - 1, 1);
  assert.equal(Roster.summarize(b, d).pieces, 6);
  assert.throws(() => save(b, revised, dataFor({})), { code: "approval" });
  assert.equal(b.items.length, 0);
  assert.equal(Roster.approval(revised, single), true);
  const n = reopen(save(b, revised, single));
  assert.deepEqual(
    n.items.map((i) => [i.label, X.amount(n, i.id)]),
    [
      ["Xbox controllers", 2],
      ["8 × 10 rug", 1],
      ["Lamps", 3],
    ],
  );
  assert.equal(E.cargo(n).total, 6);
});
