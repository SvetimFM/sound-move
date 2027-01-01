import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readdirSync, readFileSync } from "node:fs";
import test from "node:test";
import { fileURLToPath } from "node:url";
import * as Copies from "../src/copies.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as Lists from "../src/lists.mjs";
import * as Locked from "../src/locked.mjs";
import * as Z from "../src/prices.mjs";
import * as Rates from "../src/rates.mjs";
import * as Roster from "../src/roster.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, reopen } from "./helpers.mjs";

const source = (file) => readFileSync(new URL(`../../schemas/${file}`, import.meta.url));
const locked = source("fixtures/SeattleProtectedList/known.json");
const practice = "Práctica · six chairs & café";
const bytes = source("vectors/phone-list.csv");
const table = Lists.phoneRows(bytes);
const show = (view) => U.content(F.sheet(view));
const checks = dataFor({ checkedList: true, keepDuplicates: true });
const start = (book, rows = table) => Roster.phone(book, { rows, ensureCurrent() {} });

test("B1829–31 · only the complete bounded table goes from a phone into review", async () => {
  const made = execFileSync(process.execPath, [
    fileURLToPath(new URL("../../scripts/protected-list-fixture.mjs", import.meta.url)),
  ]);
  assert.deepEqual(locked, made);
  const list = Locked.inspect(locked);
  assert.equal(list.phoneList, true);
  const opened = await Locked.unlockList(list, practice.normalize("NFD"));
  assert.deepEqual(opened, table);
  assert.deepEqual(
    opened.map((row) => row.quantity),
    [6, 1, 2, 1],
  );
  assert.equal(opened[1].label, 'Table, "Maple"');
  await assert.rejects(Locked.unlock(list, practice), /complete/);
  await assert.rejects(Locked.unlockList(list, `${practice} `), /Couldn’t unlock/);
  const full = Locked.inspect(source("fixtures/SeattleProtectedCopy/known.json"));
  await assert.rejects(Locked.unlockList(full, practice), /complete/);
  for (const bad of readdirSync(
    new URL("../../schemas/fixtures/SeattleProtectedList/invalid/", import.meta.url),
  )) {
    if (!bad.endsWith(".json")) continue;
    const input = source(`fixtures/SeattleProtectedList/invalid/${bad}`);
    if (bad === "move.json") {
      // An ordinary move label is invalid for a list, but it is a known
      // category in the shared picker. Only its move reader can proceed.
      const move = Locked.inspect(input);
      assert.ok(move.locked && !move.phoneList);
      await assert.rejects(Locked.unlockList(move, practice), /complete/);
    } else assert.throws(() => Locked.inspect(input));
  }
  const text = locked.toString();
  for (const bad of [
    text.replace("{", '{"s\\u0061lt":"x",'),
    text.replace("}", ',"company":"x"}'),
    text.replace("}", ",}"),
    text + " ".repeat(176 * 1024),
    JSON.stringify({
      ...JSON.parse(text),
      sealed: Buffer.alloc(Lists.limit + 17).toString("base64"),
    }),
  ])
    assert.throws(() => Locked.inspect(Buffer.from(bad)));
});

test("B1831 · no tolerant CSV fallback after opening a protected inventory", () => {
  const text = bytes.toString();
  for (const bad of [
    text.slice(0, -1),
    `${text}\n`,
    `\uFEFF${text}`,
    text.replaceAll("\n", "\r\n"),
    text.replace("Item", "Name"),
    text.replace('"Chair"', "Chair"),
    text.replace(",6,", ",,"),
    text.replace(",1,box", ",2,box"),
    text.replace("Comedor", "Gate code 4022"),
    text.replace("Café", "Cafe\u0301"),
    text.replace("Chair", "=Chair"),
    `${text}x\n`,
    text.repeat(1200),
    '{"format":"homer.seattle/1"}',
    text.replace("move,no", "move,"),
  ])
    assert.throws(() => Lists.phoneRows(Buffer.from(bad)));
  assert.throws(() => Lists.phoneRows(Uint8Array.of(255, 244)));
});

test("B1836–40 · language and receiving choices precede any readable names", () => {
  const input = Locked.inspect(locked);
  const b = E.blank();
  for (const lang of ["en", "es"]) {
    for (const moves of [
      { ...b, demo: true },
      { ...b, stage: "closed" },
      { ...b, items: Array(1000) },
    ]) {
      const blocked = show(Copies.unlock(input, true, lang, moves));
      assert.doesNotMatch(blocked, /copyPass|copyNext|Chair|Maple|Comedor/);
      assert.match(blocked, lang === "es" ? /ejemplo|cerrada|1,000/ : /example|closed|1,000/);
    }
    const step = show(Copies.unlock(input, true, lang, b));
    assert.match(step, lang === "es" ? /Lista de un teléfono/ : /List from a phone/);
    assert.match(step, /id="copyPass"/);
    assert.throws(() => Copies.unlock(input, false, lang, b), /Web Crypto/);
    const preview = show(Copies.inventory(table, true, () => {}, lang));
    assert.doesNotMatch(preview, /Chair|Maple|Comedor|copyPass|replace your move/i);
    assert.match(preview, lang === "es" ? /Piezas sueltas · 7/ : /Loose pieces · 7/);
    assert.match(preview, lang === "es" ? /Se quedan · 2/ : /Staying behind · 2/);
    assert.match(preview, lang === "es" ? /Cajas · 1/ : /Cartons · 1/);
  }
});

test("B1841–45 · existing quotes and amounts survive, prior comparison has to be checked again", () => {
  let b = E.parseBytes(source("vectors/seattle-bids.json"));
  const before = b;
  b = apply(b, "costOption", { title: "Household rate", method: "rental" });
  const id = Z.costs(b).at(-1).id;
  b = apply(
    b,
    "rate",
    { basis: "fixed", category: "transport", part: "whole_move", rateLow: "59.49" },
    id,
  );
  b = apply(
    b,
    "coverage",
    { ...Object.fromEntries(Object.keys(Rates.AREAS).map((k) => [k, true])), aligned: true },
    id,
  );
  assert.deepEqual(Z.review(b, Z.row(b, id)).comparable, [5949, 5949]);
  const view = start(b);
  assert.throws(() => E.update(b, (n) => view.apply(n, checks)));
  assert.equal(Roster.approval(view, checks), true);
  const next = E.update(b, (n) => view.apply(n, checks));
  const restored = reopen(next);
  assert.deepEqual(Z.row(restored, id).changed, ["load"]);
  assert.equal(Z.review(restored, Z.row(restored, id)).comparable, null);
  for (const k of ["offers", "bookings", "entries", "conditions", "profile", "checks", "journal"]) {
    assert.deepEqual(restored[k], before[k], k);
  }
  const newLines = restored.items.slice(before.items.length);
  assert.equal(newLines.length, 4);
  assert.equal(new Set(restored.items.map((i) => i.number)).size, restored.items.length);
  assert.ok(newLines.every((row) => !row.packed));
  assert.equal(newLines[2].disposition, "donate");
  assert.equal(newLines[3].type, "box");
  const repeated = start(restored);
  assert.equal(repeated.duplicates, 4);
  assert.equal(Roster.approval(repeated, dataFor({ checkedList: true })), false);
  assert.throws(() => E.update(restored, (n) => repeated.apply(n, checks)));
  assert.equal(Roster.approval(repeated, checks), true);
  const changed = Roster.toggle(repeated.draft, 3);
  const yes = Roster.page(restored, changed);
  assert.throws(() => E.update(restored, (n) => yes.apply(n, checks)));
  assert.doesNotMatch(
    E.serialize(restored),
    /six chairs|known[.]json|Room,Item,Quantity|phoneList|ensureCurrent/,
  );
});

test("B1840–41 · review big lists in pages, stop at the move limit and keep duplicate checks", () => {
  const b = E.blank();
  const rows = Array.from({ length: 300 }, (_, i) => ({
    ...table[0],
    line: i + 2,
    label: `Chair ${i + 1}`,
  }));
  const view = start(b, rows);
  assert.match(show(view), /Page 1 of 15/);
  assert.doesNotMatch(show(view), /Edit source/);
  assert.match(show(Roster.page(b, { ...view.draft, page: 14 })), /Chair 300/);
  assert.throws(() => start({ ...b, demo: true }));
  assert.throws(() => start({ ...b, stage: "closed" }));
  const items = Array.from({ length: 999 }, (_, id) =>
    E.make({
      number: id + 1,
      label: `Old ${id}`,
      room: "Outside",
      type: "item",
      fragile: false,
      disposition: "move",
      packed: false,
    }),
  );
  const full = start({ ...b, items });
  assert.equal(full.possible, false);
  assert.equal(Roster.approval(full, checks), false);
  assert.throws(() => start({ ...b, items: [...items, items[0]] }));
});

test("B1841 · old carton and guide tags count as possible matches but never merge", () => {
  const b = apply(E.blank(), "list", { lines: "Comedor:\nSilla\nCocina:\nCafé\n" });
  const rows = table.map((r, i) => (i === 0 ? { ...r, label: "Item 03 · Chair" } : r));
  const view = start(b, rows);
  assert.equal(view.duplicates, 2);
  assert.equal(Roster.approval(view, dataFor({ checkedList: true })), false);
  assert.equal(Roster.approval(view, checks), true);
  const copy = E.update(b, (n) => view.apply(n, checks));
  assert.equal(copy.items.length, 6);
  assert.equal(copy.items[2].label, "Item 03 · Chair");
  assert.equal(copy.items[5].label, "Phone carton 7 · Café");
  const mixed = start(b, [
    { ...table[3], line: 2, label: "Phone carton 3 · Matches" },
    { ...table[3], line: 3, label: "Phone carton 3" },
  ]);
  assert.equal(mixed.duplicates, 2);
});
