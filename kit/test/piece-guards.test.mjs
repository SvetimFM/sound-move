import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import { largeGuide } from "./piece-adapter.mjs";
import { inventory, mixed } from "./piece-lists.mjs";

const idOf = (b, n) => b.items[n - 1].id;
const text = (a, name) => a.field(name).value;
const rows = (b, start, limit) => b.items.slice(start - 1, start + limit - 1).map((i) => i.id);
const box = (a, id) => a.root.querySelector(`[data-pack="${id}"]`);
const commit = async (a, element, value = true) => {
  element.checked = value;
  await a.root.send("change", element);
};
const select = async (a, element, value) => {
  element.value = value;
  await a.root.send("change", element);
};
const clean = async (a) => assert.equal(await a.window.send("beforeunload"), false);
const setAndRestore = async (o, k, v, action) => {
  const prev = o[k];
  const existed = Object.hasOwn(o, k);
  o[k] = v;
  try {
    await action();
  } finally {
    if (existed) o[k] = prev;
    else delete o[k];
  }
};

test("B2172, B2177–78, B2180, B2191–92 • a hidden selector, an earlier page or an invented jump cannot steer the list", async () => {
  const b = inventory(49, 1),
    a = await largeGuide(b);
  const pick = a.pick(),
    next = a.button("pieceTurn", "1");
  await a.hit(next);
  assert.deepEqual(a.rows(), rows(b, 17, 16));
  await a.hit(next);
  await select(a, pick, "4");
  assert.equal(a.pick().value, "2");
  const now = a.pick(),
    back = a.button("pieceTurn", "-1");
  for (const value of [
    "",
    "-1",
    "1.5",
    "0",
    "5",
    "04",
    " 4",
    "4 ",
    "1a",
    "3\n",
    "1e0",
    "3.0",
    "99999999999999999999",
    "two",
    null,
    {},
    false,
    1,
  ]) {
    await select(a, now, value);
    assert.equal(now.value, "2");
    assert.deepEqual(a.rows(), rows(b, 17, 16));
  }
  for (const [object, key, bad] of [
    [now, "hidden", true],
    [now, "disabled", true],
    [now.parentElement, "inert", true],
    [now, "checkVisibility", () => false],
    [now.dataset, "piecePage", "other"],
    [now, "form", a.field("find-piece")],
  ]) {
    await setAndRestore(object, key, bad, () => select(a, now, "3"));
    assert.equal(now.value, "2");
    assert.deepEqual(a.rows(), rows(b, 17, 16));
  }
  await setAndRestore(back.dataset, "id", "1", () => a.hit(back));
  await setAndRestore(back.dataset, "act", "pieceStart", () => a.hit(back));
  await setAndRestore(back, "disabled", true, () => a.hit(back));
  await a.hit({ ...back });
  await select(a, { ...now }, "3");
  assert.deepEqual(a.rows(), rows(b, 17, 16));
  await a.hit(back);
  assert.deepEqual(a.rows(), rows(b, 1, 16));
  await a.turn(4);
  assert.deepEqual(a.rows(), [idOf(b, 49)]);
  const prior = a.button("pieceTurn", "-1");
  await a.search("Archive");
  await a.turn(4);
  await a.hit(prior);
  assert.equal(a.pick().value, "4");
  await clean(a);
});

test("B2161, B2167, B2177, B2180 • earlier controls cannot touch the same ID in another mode or copy", async () => {
  const b = mixed(),
    a = await largeGuide(b, "truck");
  const id = idOf(b, 173);
  await a.turn(11);
  const change = a.button("observe", id, "pickup");
  const mark = a.button("mark", id, "loaded");
  const move = a.button("pieceTurn", "1");
  const form = a.field("find-sticker");
  const find = a.field("find-piece");
  const reset = a.field("resetFind");
  await a.click("mode", "delivery");
  await a.hit(change);
  await a.hit(move);
  await a.hit(mark);
  assert.equal(a.pick().value, "11");
  assert.ok(!a.dialog.open);
  await clean(a);
  await a.click("mode", "pickup");
  await a.hit(mark);
  await clean(a);
  const current = a.button("mark", id, "loaded");
  const different = E.update(b, (next) => {
    next.items[172].label = "Bedroom chair";
  });
  await a.search("lamp");
  await a.load(different);
  assert.equal(text(a, "piece-search"), "");
  assert.equal(a.pick().value, "1");
  await a.turn(11);
  assert.match(a.markup(), /Bedroom chair/);
  await a.hit(mark);
  await a.hit(current);
  assert.ok(!a.dialog.open);
  await clean(a);
  await a.search("Archive 11");
  const seen = a.focus.length;
  form.elements.code.value = "007";
  await a.document.send("submit", form);
  await a.document.send("submit", find);
  await a.hit(reset);
  assert.equal(text(a, "piece-search"), "Archive 11");
  assert.equal(a.focus.length, seen);
  await a.hit(a.field("resetFind"));
  await a.turn(11);
  const issued = a.button("mark", id, "loaded");
  const line = issued.closest("[data-find-id]");
  const send = () => a.hit(issued);
  for (const [object, key, value] of [
    [issued.dataset, "id", idOf(b, 174)],
    [issued.dataset, "extra", "received"],
    [issued.dataset, "act", "observe"],
    [issued.dataset, "task", "address"],
    [line.dataset, "findId", idOf(b, 174)],
    [line, "hidden", true],
    [issued, "hidden", true],
    [issued, "disabled", true],
    [issued, "form", a.field("find-piece")],
    [issued, "closest", () => null],
  ]) {
    await setAndRestore(object, key, value, send);
    assert.ok(!a.dialog.open);
    await clean(a);
  }
  await a.hit({ ...issued });
  await clean(a);
  await send();
  await send();
  const file = await a.copy();
  assert.deepEqual(
    file.conditions.map((row) => [row.subjectId, row.status]),
    [[id, "loaded"]],
  );
  assert.equal(file.items[172].label, "Bedroom chair");
});

test("B2177–80 • only a newly changed checkbox on its own visible line can mark a piece", async () => {
  for (const count of [2, 33]) {
    const b = inventory(count, 1);
    const a = await largeGuide(b);
    const id = idOf(b, 1),
      other = idOf(b, 2);
    const input = box(a, id);
    await commit(a, input, false);
    await clean(a);
    for (const [owner, key, bad] of [
      [input.dataset, "pack", other],
      [input.dataset, "task", "address"],
      [input.dataset, "piecePage", ""],
      [input, "form", a.field("find-piece")],
      [input, "hidden", true],
      [input, "disabled", true],
      [input, "isConnected", false],
      [input.parentElement, "hidden", true],
      [input.parentElement.dataset, "findId", other],
      [input, "closest", () => null],
    ]) {
      await setAndRestore(owner, key, bad, () => commit(a, input));
      assert.equal(input.checked, false);
      await clean(a);
    }
    await commit(a, { ...input });
    await clean(a);
    await a.search("Item 2");
    await commit(a, input);
    assert.deepEqual(a.rows(), [other]);
    await clean(a);
    await a.hit(a.field("resetFind"));
    const latest = box(a, id);
    if (count > 16) {
      await a.turn(3);
      await commit(a, latest);
      await clean(a);
      await a.turn(1);
    }
    const changed = await a.pack(id, true);
    await commit(a, changed, false);
    const same = box(a, id);
    assert.equal(same.checked, true);
    await commit(a, same, true);
    await a.click("nav", "truck");
    await commit(a, same, false);
    await a.click("nav", "items");
    assert.equal(box(a, id).checked, true);
    const file = await a.copy();
    assert.deepEqual(
      file.items,
      b.items.map((i) => ({ ...i, packed: i.id === id })),
    );
    assert.deepEqual(file.done, b.done);
  }
});

test("B2177–80 • a task under a help overlay, report, copy or calculation stays where it was", async () => {
  const b = mixed(),
    a = await largeGuide(b, "truck");
  await a.turn(3);
  const active = a.rows(),
    id = active[2];
  const button = a.button("mark", id, "loaded");
  const next = a.button("pieceTurn", "1");
  const pick = a.pick();
  const search = a.field("find-piece"),
    sticker = a.field("find-sticker");
  const blocked = async () => {
    const before = a.focus.length;
    await a.hit(button);
    await a.hit(next);
    await select(a, pick, "1");
    await a.document.send("submit", search);
    sticker.elements.code.value = "007";
    await a.document.send("submit", sticker);
    assert.equal(a.focus.length, before);
    assert.equal(a.pick().value, "3");
    assert.deepEqual(a.rows(), active);
    await clean(a);
  };
  for (const id of ["#find-help", "#truck-help", "#loss-help", "#quote-math"])
    await setAndRestore(a.document.querySelector(id), "open", true, blocked);
  await a.tap("observe", id, "pickup");
  const report = a.dialog.innerHTML;
  await blocked();
  assert.equal(a.dialog.innerHTML, report);
  await a.click("close");
  await a.click("save");
  const first = a.dialog.innerHTML;
  await blocked();
  assert.equal(a.dialog.innerHTML, first);
  await a.click("close");
  await a.click("nav", "items");
  await a.turn(4);
  const input = box(a, a.rows()[0]);
  for (const name of ["#find-help", "#truck-help", "#loss-help", "#quote-math", "#sheet"]) {
    await setAndRestore(a.document.querySelector(name), "open", true, () => commit(a, input));
    assert.equal(input.checked, false);
    assert.equal(a.pick().value, "4");
    await clean(a);
  }
});

test("B2179–80 • a delayed filter cannot erase a search behind an editor or jump on a later mode switch", async () => {
  const b = mixed(),
    a = await largeGuide(b, "truck");
  await a.search("Archive");
  await a.turn(5);
  const before = a.rows();
  await a.tap("observe", before[0], "pickup");
  await a.search("Item 173");
  await a.check("pending-pieces", true);
  assert.equal(a.field("piece-search").value, "Archive");
  assert.equal(a.field("pending-pieces").checked, false);
  assert.equal(a.pick().value, "5");
  assert.deepEqual(a.rows(), before);
  await a.click("close");
  await setAndRestore(a.field("piece-search"), "form", a.field("find-sticker"), () =>
    a.search("Item 173"),
  );
  assert.equal(a.field("piece-search").value, "Archive");
  await a.click("mode", "delivery");
  assert.equal(a.field("piece-search").value, "Archive");
  assert.equal(a.field("pending-pieces").checked, false);
  assert.deepEqual(a.rows(), before);
  await a.search("Item 173");
  assert.deepEqual(a.rows(), [idOf(b, 173)]);
  await clean(a);
});

test("B2177, B2180 • matching text in the surrounding screen cannot stand in for the issued mark", async () => {
  for (const length of [2, 33]) {
    const b = inventory(length, 1);
    const a = await largeGuide(b, "truck");
    const item = idOf(b, 1);
    const real = a.button("mark", item, "loaded");
    const fake = {
      dataset: { ...real.dataset },
      focus() {},
      isConnected: true,
      closest: () => null,
    };
    const contains = a.root.contains;
    a.root.contains = (el) => el === fake || contains(el);
    await a.hit(fake);
    await clean(a);
    assert.ok(!a.dialog.open);
    await a.hit(real);
    assert.deepEqual(
      (await a.copy()).conditions.map((c) => c.subjectId),
      [item],
    );
  }
});
