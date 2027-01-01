import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as X from "../src/planning.mjs";
import { largeGuide } from "./piece-adapter.mjs";
import { inventory, mixed, stats } from "./piece-lists.mjs";

const time = "2026-09-15T14:00";
const idOf = (b, n) => b.items[n - 1].id;
const piece = (id) => `piece-${id}`;
const last = (a) => a.focus.at(-1);
const clear = (a) => a.hit(a.field("resetFind"));
const submitSearch = (a) => a.document.send("submit", a.field("find-piece"));
const fields = (row, values = {}) => ({
  number: String(row.number),
  room: row.room,
  type: row.type,
  label: row.label,
  disposition: row.disposition,
  quantity: "1",
  ...values,
});

test("B2155–56, B2172, B2175, B2188, B2192 • follow all lines both ways in the actual bundle", async () => {
  const b = inventory(1000, 1);
  const order = b.items.map((i) => i.id);
  const a = await largeGuide(b);
  for (const screen of ["items", "truck"]) {
    if (screen === "truck") await a.click("nav", screen);
    const forward = [];
    const back = [];
    for (let page = 1; page <= 63; page++) {
      if (page > 1) await a.tap("pieceTurn", "1");
      assert.equal(a.pick().value, String(page));
      assert.equal(a.pick().options.length, 63);
      assert.ok(a.rows().length <= 16);
      assert.ok(stats(a.markup()).elements < 114);
      if (page > 1) assert.equal(last(a), "piece-range");
      forward.push(...a.rows());
    }
    assert.deepEqual(forward, order);
    assert.throws(() => a.button("pieceTurn", "1"));
    assert.match(a.markup(), /Lines 993–1000 of 1000/);
    await a.tap("pieceStart");
    assert.equal(last(a), "piece-search");
    for (let page = 63; page > 0; page--) {
      if (page < 63) await a.tap("pieceTurn", "-1");
      assert.equal(a.pick().value, String(page));
      back.unshift(...a.rows());
    }
    assert.deepEqual(back, order);
    assert.throws(() => a.button("pieceTurn", "-1"));
    await a.turn(63);
    await a.search("Item #0002");
    assert.deepEqual(a.rows(), [idOf(b, 2)]);
    assert.ok(!a.pick());
    await submitSearch(a);
    assert.equal(last(a), piece(idOf(b, 2)));
    await clear(a);
    assert.equal(last(a), "piece-search");
    assert.equal(a.pick().value, "1");
  }
  assert.equal(await a.window.send("beforeunload"), false);
});

test("B2157–60, B2165, B2173, B2175, B2181, B2185 • a sticker and a box number can look the same", async () => {
  const b = mixed(),
    box = idOf(b, 7),
    lamp = idOf(b, 173),
    lastItem = idOf(b, 247);
  const a = await largeGuide(b, "truck");
  assert.match(a.status(), /247 lines · 252 pieces\. Page 1 of 16/);
  await a.turn(16);
  await a.search("cafe mugs");
  assert.deepEqual(a.rows(), [box]);
  await a.search("007");
  assert.deepEqual(a.rows(), [box]);
  await submitSearch(a);
  assert.equal(last(a), piece(box));
  await a.check("pending-pieces", true);
  const error = await a.sticker("7");
  assert.equal(error.hidden, false);
  assert.deepEqual(a.rows(), [box]);
  assert.equal(await a.window.send("beforeunload"), false);
  await a.sticker("007");
  assert.equal(a.field("piece-search").value, "");
  assert.equal(a.field("pending-pieces").checked, false);
  assert.equal(a.pick().value, "11");
  assert.equal(last(a), piece(lamp));
  assert.ok(a.rows().includes(lamp));
  await a.tap("stickers", lamp);
  assert.ok(a.dialog.open);
  assert.match(a.dialog.innerHTML, /Lamp|Item 173/);
  await a.save({ codes: "007", confirmed: "on" });
  assert.equal(a.dialog.open, true);
  assert.match(a.error.textContent, /already on this line/);
  await a.save({ codes: "B-007", confirmed: "on" });
  assert.equal(a.dialog.open, false, a.error.textContent);
  assert.equal(last(a), piece(lamp));
  assert.equal(a.pick().value, "11");
  for (const value of ["leaking battery", "Item 247", "battery Room 8"]) {
    await a.search(value);
    assert.deepEqual(a.rows(), [lastItem]);
  }
  for (const value of [
    "Írreplaceable private words",
    "x".repeat(121),
    "#0",
    '<input data-pack="attempt">',
  ]) {
    await a.search(value);
    await submitSearch(a);
    assert.equal(last(a), "piece-results");
    assert.equal(a.rows().length, 0);
    assert.equal(a.pick(), undefined);
    assert.doesNotMatch(a.status(), /[<>]|private words/);
    assert.ok(!a.markup().includes(value));
  }
  const copy = await a.copy();
  assert.deepEqual(copy.items, b.items);
  assert.deepEqual(X.stickers(copy, lamp), ["B007"]);
  assert.ok(!E.serialize(copy).includes("attempt"));
});

test("B2162–63, B2173, B2175, B2186, B2188 • packing follows a match through the last page and the last result", async () => {
  const b = inventory(33, 1);
  const a = await largeGuide(b);
  await a.search("Archive");
  await a.check("pending-pieces", true);
  await a.turn(3);
  assert.deepEqual(a.rows(), [idOf(b, 33)]);
  for (const [n, next] of [
    [33, 32],
    [24, 25],
    [17, 18],
    [32, 31],
  ]) {
    await a.pack(idOf(b, n), true);
    assert.equal(last(a), piece(idOf(b, next)), String(n));
    assert.equal(a.pick().value, "2");
    assert.equal(a.field("pending-pieces").checked, true);
    assert.equal(a.field("piece-search").value, "Archive");
    assert.ok(!a.rows().includes(idOf(b, n)));
  }
  const left = b.items.filter((i) => ![33, 24, 17, 32].includes(i.number));
  while (left.length) {
    const row = left.pop();
    assert.ok(a.rows().includes(row.id));
    await a.pack(row.id, true);
    assert.equal(last(a), left.length ? piece(left.at(-1).id) : "piece-results");
    assert.equal(!!a.pick(), left.length > 16);
  }
  assert.match(a.status(), /No matching lines left to check/);
  assert.deepEqual(a.rows(), []);
  await clear(a);
  await a.turn(3);
  await a.pack(idOf(b, 33), false);
  assert.equal(last(a), `pack-${idOf(b, 33)}`);
  assert.equal(a.pick().value, "3");
  const file = await a.copy();
  assert.deepEqual(
    file.items,
    b.items.map((i) => ({ ...i, packed: i.number !== 33 })),
  );
  await a.load(file);
  await a.check("pending-pieces", true);
  assert.deepEqual(a.rows(), [idOf(b, 33)]);
});

test("B2156, B2164, B2175, B2182, B2185–86 • editing, adding and deleting across page and filter boundaries", async () => {
  const b = inventory(17, 1);
  const a = await largeGuide(b);
  const row = b.items.at(-1);
  await a.turn(2);
  await a.tap("item", row.id);
  await a.save(fields(row, { number: "1" }));
  assert.ok(a.dialog.open);
  assert.deepEqual(a.rows(), [row.id]);
  const room = `A&B "Room" <tags>`;
  const label = "Someone’s new kettle";
  await a.save(fields(row, { room, label, number: "70" }));
  assert.ok(!a.dialog.open, a.error.textContent);
  assert.equal(last(a), piece(row.id));
  assert.equal(a.pick().value, "2");
  assert.doesNotMatch(a.markup(), /<tags>/);
  await a.search("kettle");
  await a.check("pending-pieces", true);
  await a.tap("item", "", room);
  assert.match(a.dialog.innerHTML, /A&amp;B/);
  await a.save(fields(row, { room, label: "Linen", number: "71", packed: "on" }));
  assert.ok(!a.dialog.open, a.error.textContent);
  assert.equal(a.field("piece-search").value, "");
  assert.equal(a.field("pending-pieces").checked, false);
  assert.equal(a.pick().value, "2");
  const added = a.rows().at(-1);
  assert.notEqual(added, row.id);
  assert.equal(last(a), piece(added));
  await a.tap("remove", added, "items");
  await a.save();
  assert.deepEqual(a.rows(), [row.id]);
  assert.equal(last(a), piece(row.id));
  await a.tap("remove", row.id, "items");
  await a.save();
  assert.equal(a.pick(), undefined);
  assert.equal(last(a), piece(idOf(b, 16)));
  assert.deepEqual((await a.copy()).items, b.items.slice(0, 16));
  await a.search("Item 01");
  await a.tap("remove", idOf(b, 1), "items");
  await a.save();
  assert.equal(last(a), "piece-results");
  assert.match(a.status(), /No matches/);
  const one = inventory(1);
  await a.load(one);
  await a.tap("remove", idOf(one, 1), "items");
  await a.save();
  assert.equal(last(a), "heading");
  assert.equal((await a.copy()).items.length, 0);
});

test("B2161–62, B2167–68, B2170–71, B2175, B2185, B2188 • partial pickup, damage, cancellation and a reopened history", async () => {
  const b = mixed(),
    chairs = idOf(b, 17),
    lamp = idOf(b, 173),
    lastItem = idOf(b, 247);
  const a = await largeGuide(b);
  await a.search("chairs");
  await a.pack(chairs, true);
  assert.match(a.root.innerHTML, /6 of 252 packed/);
  assert.match(a.markup(), /all 6 pieces/);
  await a.click("nav", "truck");
  assert.equal(a.field("piece-search").value, "");
  assert.equal(a.pick().value, "1");
  await a.turn(16);
  await a.search("a word that doesn't match");
  await a.click("stage");
  assert.match(a.dialog.innerHTML, /247 unchecked lines/);
  await a.click("close");
  assert.equal(a.field("piece-search").value, "a word that doesn't match");
  await a.click("stage");
  await a.click("inspectPending", "pickup");
  assert.equal(last(a), "pending-pieces");
  assert.equal(a.field("pending-pieces").checked, true);
  assert.equal(a.field("piece-search").value, "");
  await a.turn(2);
  assert.throws(() => a.button("mark", chairs));
  await a.tap("observe", chairs, "pickup");
  await a.save({ present: "7", time });
  assert.ok(a.dialog.open);
  await a.save({ present: "5", time, detail: "Check the last chair" });
  assert.ok(!a.dialog.open, a.error.textContent);
  assert.equal(last(a), piece(chairs));
  assert.equal(a.pick().value, "2");
  assert.match(a.root.innerHTML, /5 of 252 loaded/);
  const old = a.button("mark", idOf(b, 32), "loaded");
  await a.hit(old);
  await a.hit(old);
  assert.equal(last(a), piece(idOf(b, 33)));
  assert.match(a.root.innerHTML, /6 of 252 loaded/);
  await a.turn(16);
  await a.tap("mark", lastItem, "loaded");
  assert.equal(last(a), piece(idOf(b, 246)));
  await a.sticker("007");
  const wrong = a.button("mark", lamp, "loaded");
  await a.click("mode", "delivery");
  assert.equal(a.pick().value, "11");
  assert.equal(a.field("pending-pieces").checked, true);
  await a.hit(wrong);
  assert.match(a.root.innerHTML, /0 of 252 received/);
  await a.tap("mark", lamp, "received");
  assert.equal(last(a), piece(idOf(b, 174)));
  await a.turn(2);
  await a.tap("observe", chairs, "delivery");
  const six = { present: "5", missing: "1", damaged: "1", time, detail: "Photo 19" };
  await a.save(six);
  assert.ok(!a.dialog.open, a.error.textContent);
  assert.equal(last(a), piece(idOf(b, 18)));
  assert.match(a.root.innerHTML, /6 of 252 received/);
  await clear(a);
  await a.turn(2);
  await a.tap("observe", chairs, "delivery");
  const revised = { ...six, present: "6", missing: "0", detail: "Found in hallway" };
  await a.save(revised);
  assert.ok(a.dialog.open);
  assert.match(a.error.textContent, /Confirm/);
  await a.save({ ...revised, reviewedLoss: "on" });
  assert.ok(!a.dialog.open, a.error.textContent);
  assert.equal(last(a), piece(chairs));
  assert.match(a.markup(), /History \(3\)/);
  await a.turn(16);
  await a.search("personal query to forget");
  const saved = await a.copy();
  assert.equal(saved.stage, b.stage);
  assert.equal(saved.items.filter((i) => i.packed).length, 1);
  assert.deepEqual(saved.planning.groups, b.planning.groups);
  assert.deepEqual(saved.planning.stickers, b.planning.stickers);
  assert.equal(saved.conditions.length, 6);
  assert.doesNotMatch(E.serialize(saved), /query to forget|piece-page|piece-results/);
  const load = E.cargo(saved);
  assert.deepEqual([load.loaded, load.received, load.damaged, load.missing], [7, 7, 1, 0]);
  assert.equal(load.lines[172].pickup, null);
  assert.equal(load.lines[172].status, "received");
  assert.deepEqual(
    load.lines[16].notes.map((n) => n.detail),
    ["Check the last chair", "Photo 19", "Found in hallway"],
  );
  await a.load(saved, "truck");
  assert.equal(a.field("piece-search").value, "");
  assert.equal(a.pick().value, "1");
  await a.turn(2);
  for (const note of ["Check the last chair", "Photo 19", "Found in hallway"])
    assert.ok(a.markup().includes(note));
});

test("B2169, B2174, B2185, B2187 • held belongings, a conflict and a personal arrival stay separate", async () => {
  const b = inventory(60, 1);
  b.stage = "delivery";
  const observation = (number, status) =>
    E.make({ subjectId: idOf(b, number), status, detail: null, offerId: null });
  for (let n = 34; n <= 55; n++) b.conditions.push(observation(n, "withheld"));
  b.conditions.push(observation(51, "damaged"));
  X.use(b).groups.push({ itemId: idOf(b, 52), quantity: 4 });
  E.validate(b);
  const a = await largeGuide(b, "truck");
  await a.click("mode", "delivery");
  await a.check("pending-pieces", true);
  await a.check("offload-pieces", true);
  assert.equal(a.field("pending-pieces").checked, false);
  assert.match(a.status(), /22 of 60 lines match · 25 pieces/);
  await a.turn(2);
  assert.throws(() => a.button("mark", idOf(b, 52)));
  assert.throws(() => a.button("observe", idOf(b, 51)));
  const review = (n) => a.tap("separate", idOf(b, n), "truck");
  await review(52);
  await a.save({ choice: "here", count: "3", confirmed: "on" });
  assert.ok(a.dialog.open);
  await a.save({ choice: "here", count: "4", confirmed: "on" });
  assert.ok(!a.dialog.open, a.error.textContent);
  assert.equal(last(a), piece(idOf(b, 52)));
  assert.match(a.markup(), /Brought home separately/);
  await review(51);
  await a.save({ choice: "here", confirmed: "on" });
  assert.ok(a.dialog.open);
  await a.save({ choice: "shipment", confirmed: "on" });
  assert.ok(!a.dialog.open, a.error.textContent);
  assert.equal(last(a), piece(idOf(b, 52)));
  await a.check("pending-pieces", true);
  assert.equal(a.field("offload-pieces").checked, false);
  await a.search("Item 51");
  assert.deepEqual(a.rows(), []);
  await a.click("mode", "pickup");
  assert.deepEqual(a.rows(), [idOf(b, 51)]);
  assert.match(a.markup(), /Pickup unconfirmed/);
  const file = await a.copy();
  const load = E.cargo(file);
  assert.equal(load.personal, 4);
  assert.equal(load.separateConflicts, 0);
  assert.equal(load.damaged, 1);
  assert.equal(load.missing, 0);
  assert.equal(load.lines[50].restored, true);
  assert.equal(load.lines[50].issue.status, "damaged");
  await a.click("nav", "items");
  const home = a.field("home-search");
  home.value = "Item 52";
  await a.root.send("input", home);
  const markup = a.field("home-results").innerHTML;
  assert.match(markup, /Archive 52/);
  await a.turn(4);
  await a.search("Item 11");
  assert.deepEqual(a.rows(), [idOf(b, 11)]);
  assert.equal(home.value, "Item 52");
  assert.equal(a.field("home-results").innerHTML, markup);
  home.value = "Item 24";
  await a.root.send("input", home);
  assert.deepEqual(a.rows(), [idOf(b, 11)]);
  assert.equal(a.field("piece-search").value, "Item 11");
  assert.match(a.field("home-results").innerHTML, /Archive 24/);
});

test("B2161, B2181–83, B2188, B2190 • a filtered screen cannot truncate the print or disclose the search", async () => {
  const b = mixed();
  b.items[198].disposition = "donate";
  b.items[198].label = "Stays behind";
  b.items[99].label = 'A&B <input data-act="never"> "A"';
  b.items[100].room = "The observer's <room>";
  const a = await largeGuide(b);
  const jobs = [];
  a.window.print = () => {
    const markup = a.printer.innerHTML;
    a.window.send("beforeprint");
    assert.equal(a.printer.innerHTML, markup);
    jobs.push(markup);
  };
  async function sheet(key, fields = {}) {
    const prior = jobs.length;
    await a.click("print", key);
    const form = a.ink.form;
    assert.ok(a.dialog.open && form);
    form.values = fields;
    await a.document.send("submit", form);
    assert.equal(jobs.length, prior + 1, a.error.textContent);
    assert.equal(a.printer.innerHTML, "");
    const paper = jobs.at(-1);
    assert.doesNotMatch(
      paper,
      /Stays behind|Item 199|secret kitchen search|piece-range|piece-pages|data-find-id|<input data-act="never"|<room>/,
    );
    assert.match(paper, /Item 247/);
    assert.match(paper, /Box 07/);
    return paper;
  }
  await a.turn(16);
  const deep = await sheet("labels");
  assert.equal(deep.match(/<article>/g).length, 246);
  assert.match(deep, /Item 17 × 6/);
  assert.doesNotMatch(deep, /Kitchen chairs|Lamp/);
  assert.equal(a.pick().value, "16");
  await a.search("secret kitchen search");
  assert.deepEqual(a.rows(), []);
  const empty = await sheet("labels");
  assert.equal(deep, empty);
  assert.equal(a.field("piece-search").value, "secret kitchen search");
  await a.click("nav", "truck");
  await a.turn(15);
  await a.search("secret kitchen search");
  const plain = await sheet("truck");
  assert.doesNotMatch(plain, /Lamp|Archive 3|Kitchen chairs|007/);
  const named = await sheet("truck", { names: "on", stickers: "on" });
  assert.match(named, /Kitchen chairs/);
  assert.match(named, /Lamp/);
  assert.match(named, /007/);
  assert.match(named, /&lt;input/);
  assert.equal((named.match(/(?:Item|Box) [0-9]+/g) ?? []).length, 246);
  assert.equal(a.field("piece-search").value, "secret kitchen search");
  a.field("find-sticker").elements.code.value = "B-010";
  await a.window.send("pagehide");
  assert.equal(a.field("find-sticker").elements.code.value, "");
  assert.equal(a.field("piece-search").value, "");
  assert.equal(a.pick().value, "1");
  assert.equal(await a.window.send("beforeunload"), false);
  const current = await a.copy();
  assert.equal(E.serialize(current), E.serialize(b));
});

test("B2164, B2187 • during unpacking a new piece opens even when the home search is about something else", async () => {
  const b = mixed();
  for (const item of b.items) if (item.room === "Room 8") item.room = "Galería";
  b.stage = "delivery";
  const a = await largeGuide(b);
  const set = async (value) => {
    const entry = a.field("home-search");
    entry.value = value;
    await a.root.send("input", entry);
  };
  await a.check("home-sticker", true);
  await set("007");
  assert.match(a.field("home-results").innerHTML, /Lamp/);
  await a.search("galeria");
  await a.turn(2);
  await a.tap("item", "", "Galería");
  await a.save(fields(b.items[6], { number: "988", label: "Cups for Neha" }));
  assert.ok(!a.dialog.open, a.error.textContent);
  assert.equal(a.field("piece-search").value, "galeria");
  assert.equal(a.pick().value, "2");
  const home = a.field("home-results").innerHTML;
  assert.match(home, /Cups for Neha/);
  assert.equal(a.field("home-sticker").checked, false);
  assert.equal(a.field("home-search").value, "");
  const added = (await a.copy()).items.at(-1);
  assert.equal(added.number, 988);
  assert.equal(last(a), `unpack-${added.id}`);
  await set("cups");
  await a.tap("item", added.id);
  await a.save(fields(added, { label: "Blue cups" }));
  assert.equal(a.field("home-search").value, "cups");
  assert.match(a.field("home-results").innerHTML, /Blue cups/);
  assert.equal(last(a), `unpack-${added.id}`);
  await a.tap("item", added.id);
  await a.save(fields(added, { label: "Plates" }));
  assert.equal(a.field("home-search").value, "");
  assert.match(a.field("home-results").innerHTML, /Plates/);
  assert.equal(last(a), `unpack-${added.id}`);
});

test("B2165, B2177 • only the visible warning opens for the chosen tag", async () => {
  const b = mixed();
  b.items[32].label = "Gasoline";
  const a = await largeGuide(b);
  assert.match(a.root.innerHTML, /2 lines need review/);
  await a.search("Item 33");
  const old = a.button("packReview", "en", idOf(b, 33));
  await a.search("Item 247");
  const tag = idOf(b, 247);
  const current = a.button("packReview", "en", tag);
  await a.hit(old);
  assert.equal(a.dialog.open, false);
  current.dataset.extra = idOf(b, 33);
  await a.hit(current);
  assert.equal(a.dialog.open, false);
  current.dataset.extra = tag;
  await a.hit(current);
  assert.ok(a.dialog.open);
  assert.match(a.dialog.innerHTML, /Item 247/);
  assert.doesNotMatch(a.dialog.innerHTML, /Item 33|Leaking battery|Gasoline/);
  await a.click("close");
  assert.equal(a.field("piece-search").value, "Item 247");
  assert.deepEqual(a.rows(), [tag]);
  assert.equal(await a.window.send("beforeunload"), false);
});

test("B2158 · two similar stickers belong to different lines in the shipped family example", async () => {
  const b = E.parseBytes(readFileSync(new URL("../samples/family.json", import.meta.url)));
  const a = await largeGuide(b, "truck");
  assert.match(a.root.innerHTML, /Find a mover sticker/);
  assert.deepEqual(
    b.items.map((row) => row.label),
    ["Dining chairs", "Cookbooks"],
  );
  for (const [code, item] of [
    ["B-003", b.items[0]],
    ["B-03", b.items[1]],
  ]) {
    // The adjacent household search has a different meaning. A miss there
    // leaves the actual sticker form empty. No automatic reinterpretation.
    await a.search(code);
    assert.deepEqual(a.rows(), []);
    assert.equal(a.field("find-sticker").elements.code.value, "");
    const guidance = a.status();
    const reply = await a.sticker(code);
    assert.equal(reply.hidden, true);
    assert.equal(a.field("find-sticker").elements.code.value, "");
    assert.equal(a.field("piece-search").value, "");
    assert.equal(last(a), piece(item.id));
    assert.deepEqual(
      a.rows(),
      b.items.map((row) => row.id),
    );
    assert.match(a.root.innerHTML, /4 of 7 received/);
    assert.equal(await a.window.send("beforeunload"), false);
    assert.doesNotMatch(guidance, /B-0|Dining chairs|Cookbooks/i);
    assert.match(guidance, /Find a mover sticker/);
    assert.doesNotMatch(a.status(), /Find a mover sticker/);
  }
  await a.click("nav", "items");
  await a.search("B-003");
  assert.doesNotMatch(a.status(), /Find a mover sticker/);
  assert.doesNotMatch(a.root.innerHTML, /id="find-sticker"/);

  // A long list with no sticker form must never send the reader to one.
  await a.load(inventory(33), "truck");
  await a.search("B-003");
  assert.equal(a.rows().length, 0);
  assert.match(a.status(), /No matches/);
  assert.doesNotMatch(a.status(), /Find a mover sticker/);
  assert.doesNotMatch(a.root.innerHTML, /id="find-sticker"/);
  await a.load(mixed(), "truck");
  await a.search("B-003");
  assert.equal(a.rows().length, 0);
  assert.match(a.status(), /Find a mover sticker/);
  await a.search("007");
  assert.equal(a.rows().length, 1);
  assert.doesNotMatch(a.status(), /Find a mover sticker/);
});

test("B6–8 · one of two missing chairs arrives and the earlier remedy stays with the earlier count", async () => {
  const original = E.parseBytes(readFileSync(new URL("../samples/family.json", import.meta.url)));
  const originalLoss = E.issues(original).find((i) => i.kind === "missing");
  assert.match(E.draft(original, originalLoss).text, /\$384\.33/);
  const a = await largeGuide(original, "truck");
  const [chairs, books] = original.items;
  await a.sticker("B-03");
  assert.equal(last(a), piece(books.id));
  await a.sticker("B-003");
  assert.equal(last(a), piece(chairs.id));
  await a.tap("observe", chairs.id, "delivery");
  assert.match(a.dialog.innerHTML, /Dining chairs × 6/);
  const partial = {
    present: "4",
    damaged: "1",
    missing: "1",
    time: "2028-02-29T13:10",
    detail: "Received one more",
  };
  await a.save(partial);
  assert.equal(a.dialog.open, true);
  assert.match(a.error.textContent, /Confirm/);
  assert.match(a.root.innerHTML, /4 of 7 received/);
  assert.equal(a.files.length, 0);
  await a.save({ ...partial, reviewedLoss: "on" });
  assert.ok(!a.dialog.open, a.error.textContent);
  assert.match(a.root.innerHTML, /5 of 7 received/);
  assert.match(a.markup(), /History \(3\)/);

  // Verify the file, then reopen it through the shipping reader in a new instance.
  const saved = await a.copy();
  const reopened = await largeGuide(saved, "truck");
  assert.match(reopened.root.innerHTML, /5 of 7 received/);
  await reopened.sticker("B-03");
  assert.equal(last(reopened), piece(books.id));
  const load = E.cargo(saved);
  assert.deepEqual(
    [load.total, load.loaded, load.received, load.damaged, load.missing, load.unchecked],
    [7, 6, 5, 1, 1, 1],
  );
  assert.deepEqual(saved.entries, original.entries);
  assert.deepEqual(saved.updates, original.updates);
  assert.deepEqual(saved.planning.stickers, original.planning.stickers);
  assert.deepEqual(
    load.lines.find((l) => l.item.id === books.id).notes,
    E.cargo(original).lines.find((l) => l.item.id === books.id).notes,
  );
  assert.throws(() => E.draft(saved, originalLoss), /superseded/);
  const loss = E.issues(saved).find((i) => i.kind === "missing");
  assert.notEqual(loss.id, originalLoss.id);
  assert.match(E.draft(saved, loss).text, /1 missing/);
  assert.doesNotMatch(
    E.draft(saved, loss).text,
    /384\.33|299\.22|85\.11|Trace and repair|Received one more/,
  );
  assert.match(E.issues(saved).find((i) => i.kind === "extra").title, /\$235\.99/);
});
