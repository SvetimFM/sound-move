import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as S from "../src/space.mjs";
import * as V from "../src/spaceview.mjs";
import * as U from "../src/ui.mjs";
import { reopen, show } from "./helpers.mjs";
import { spaceApp } from "./space-adapter.mjs";
import { addLine, studio } from "./space-example.mjs";

const body = (view) => U.content(F.sheet(view));
const html = (app) => app.dialog.innerHTML;
const act = (app, key) => html(app).includes(`data-act="${key}"`);
const choose = (app, n, what) => app.choose(`spacePlan-${n}`, what);
const question = (text) =>
  text.split("<summary>What to ask the mover</summary>")[1].split("</details>")[0];
const field = async (app) => {
  await app.tap("spaceStart");
  await app.choose("spaceHome", "b0");
};

test("B2081–87, B2118–19 • clear scale, uncertain volumes and room facts", () => {
  for (const [numbers, excerpt] of [
    [[250, 250], "At capacity or up to 100 ft³ over"],
    [[250.01, 250.09], "Over by 0.01–100.09 ft³"],
    [[0.01, 0.01], "Under 1%"],
    [[150, 150], "Within this estimate"],
    [[150.01, 150.01], "Space may be tight"],
  ]) {
    const b = E.blank();
    addLine(b, 1, "Shelf", "Guest room", numbers);
    const t = new S.Trial(b);
    assert.doesNotMatch(body(V.panel(b, t)), /150–250 ft³|bedrooms selected/);
    t.size(0);
    const p = body(V.panel(b, t));
    assert.ok(p.includes(excerpt), excerpt);
    assert.match(p, /Studio · 150–250 ft³/);
    assert.match(p, /Low confidence/);
    assert.match(p, /Your group volume/);
    assert.doesNotMatch(p, /Over by 0 ft³|About 0%|<form|NaN|undefined/);
  }
  const b = E.blank();
  assert.doesNotMatch(show(b, "items"), /spaceStart/);
  addLine(b, 5, "Books", "Guest room", null, 12);
  assert.match(show(b, "items"), /Try a smaller load/);
  const p = body(V.panel(b));
  assert.match(p, /0.36–1.68 ft³/);
  assert.match(p, /Rough volume for 12 pieces/);
  assert.match(p, /Rough estimate · book/);
  assert.match(p, /All 12 together/);
  for (const stage of ["pickup", "delivery", "closed"]) {
    b.stage = stage;
    assert.equal(V.launch(b), null);
  }
});
test("B2091–2100, B2116–22, B2125 • private studio rehearsal, undo, filter, save and restore", async () => {
  const b = studio(),
    a = await spaceApp(b);
  await field(a);
  assert.equal(a.focus.at(-1), "f-spaceHome");
  assert.match(a.status(), /0 changes. 291–365 ft³. Over by 41–215 ft³/);
  assert.match(html(a), /One way to free 181–235 ft³/);
  assert.match(html(a), /Only you know what matters/);
  assert.ok(!act(a, "spaceReview"));
  const tryIt = a.button("spaceTry");
  await a.hit(tryIt);
  assert.match(a.status(), /3 changes. 110–130 ft³. Within/);
  assert.match(html(a), /12 pieces · 1 line · 1 room listed/);
  assert.match(html(a), /Out in this trial/);
  assert.ok(!act(a, "spaceTry"));
  const after = html(a);
  await a.hit(tryIt);
  assert.equal(html(a), after);
  await a.tap("spaceAll");
  await a.tap("spaceToggle", 2);
  assert.match(a.status(), /2 changes. 148–180 ft³/);
  assert.deepEqual(a.focus.at(-1), ["spaceToggle", "2"]);
  await a.search("#0003");
  assert.equal(a.focus.at(-1), "space-results");
  assert.doesNotMatch(html(a), /Sectional sofa/);
  assert.match(html(a), /Guest mattress/);
  await a.search("Garage Tools", false);
  assert.match(html(a), /All 12 together/);
  await a.tap("spaceToggle", 4);
  assert.match(a.status(), /3 changes. 38–50 ft³/);
  await a.search("never present");
  assert.match(html(a), /No matches/);
  await a.tap("spaceClear");
  assert.ok(!act(a, "spaceReview"));
  assert.match(a.status(), /291–365/);
  await a.tap("spaceTry");
  await a.tap("spaceReview");
  assert.ok(!act(a, "spaceSave"));
  assert.equal(a.focus.at(-1), "sheet-title");
  await a.tap("spaceNeeded");
  assert.equal(a.focus.at(-1), "f-spacePlan-1");
  await choose(a, 1, "storage");
  assert.equal(a.focus.at(-1), "f-spacePlan-1");
  assert.match(a.status(), /2 left to choose/);
  await choose(a, 2, "donate");
  await a.tap("spaceBack");
  await a.tap("spaceReview");
  assert.equal(a.field("f-spacePlan-1").value, "storage");
  await a.tap("spaceNeeded");
  assert.equal(a.focus.at(-1), "f-spacePlan-3");
  await choose(a, 3, "sell");
  assert.ok(act(a, "spaceSave"));
  const asked = question(html(a));
  assert.doesNotMatch(asked, /Garage|mattress|Tools|sofa|12|291/);
  assert.doesNotMatch(html(a), /mailto:|data-act="print"|<textarea/);
  await a.window.send("beforeprint");
  assert.doesNotMatch(a.printer.innerHTML, /mattress|Tools|sofa|12 pieces/);
  await a.window.send("afterprint");
  assert.equal(await a.window.send("beforeunload"), false);
  assert.equal(a.files.length, 0);
  const save = a.button("spaceSave");
  await a.hit(save);
  assert.match(html(a), /Moving list updated/);
  assert.match(html(a), /110–130 ft³/);
  assert.equal(question(html(a)), asked);
  assert.equal(await a.window.send("beforeunload"), true);
  await a.hit(save);
  assert.equal(a.files.length, 0);
  await a.tap("close");
  const copy = await a.copy();
  assert.deepEqual(
    copy.items.map((i) => i.disposition),
    ["storage", "donate", "sell", "move"],
  );
  assert.deepEqual(copy.worksheets, b.worksheets);
  assert.doesNotMatch(E.serialize(copy), /spacePlan|spaceHome|revised inventory/);
  const reopenApp = await spaceApp(copy);
  await reopenApp.tap("spaceStart");
  assert.equal(reopenApp.field("f-spaceHome").value, "");
  assert.match(html(reopenApp), /Already set aside · 3 pieces · 181–235 ft³/);
  await reopenApp.tap("spaceAside");
  for (const n of [1, 2, 3]) await reopenApp.tap("spaceToggle", n);
  await reopenApp.tap("spaceReview");
  assert.match(html(reopenApp), /Return to moving list/);
  assert.ok(!act(reopenApp, "spaceNeeded"));
  await reopenApp.tap("spaceSave");
  assert.match(html(reopenApp), /291–365 ft³/);
  await reopenApp.tap("close");
  assert.deepEqual(await reopenApp.copy(), reopen(b));
});
test("B2108–14, B2121 • only the current controls, visible choice and current review can change this list", async () => {
  const b = studio(),
    a = await spaceApp(b);
  const before = a.button("spaceStart");
  await a.hit(before);
  const first = html(a);
  const fake = { ...a.button("spaceToggle", 1) };
  await a.hit(fake);
  await a.hit(before);
  assert.equal(html(a), first);
  const toggle = a.button("spaceToggle", 1);
  toggle.dataset.id = "2";
  await a.hit(toggle);
  assert.equal(html(a), first);
  toggle.dataset.id = "1";
  await a.hit(toggle);
  assert.match(html(a), /Review 1 change/);
  await a.tap("spaceReview");
  const old = a.field("f-spacePlan-1");
  await choose(a, 1, "sell");
  const save = a.button("spaceSave");
  const ready = html(a);
  for (const guard of [a.math, a.document.querySelector("#loss-help")]) {
    guard.open = true;
    await a.hit(save);
    guard.open = false;
    assert.equal(html(a), ready);
  }
  for (const guard of ["hidden", "disabled", "inert"]) {
    save[guard] = true;
    await a.hit(save);
    save[guard] = false;
    assert.equal(html(a), ready);
  }
  old.value = "donate";
  await a.dialog.send("change", old);
  assert.equal(a.field("f-spacePlan-1").value, "sell");
  const current = a.field("f-spacePlan-1");
  current.value = "storage";
  await a.hit(save);
  assert.equal(html(a), ready);
  await a.dialog.send("change", current);
  await a.hit(save);
  assert.ok(!html(a).includes("Moving list updated"));
  const other = a.button("spaceSave");
  await a.dialog.send("cancel");
  assert.ok(!a.dialog.open);
  await a.hit(other);
  assert.ok(!a.dialog.open);
  await a.tap("spaceStart");
  await a.tap("spaceToggle", 1);
  await a.tap("spaceReview");
  await choose(a, 1, "discard");
  await a.hit(other);
  assert.equal(a.field("f-spacePlan-1").value, "discard");
  assert.match(html(a), /Review changes/);
  await a.tap("close");
  assert.equal(await a.window.send("beforeunload"), false);
  assert.deepEqual(await a.copy(), reopen(b));
});
test("B2092, B2102–03, B2116 • last line stays reachable from Belongings", async () => {
  const b = E.blank();
  addLine(b, 44, "Desk", "Den", null, 4);
  const a = await spaceApp(b);
  await field(a);
  await a.tap("spaceToggle", 44);
  assert.match(html(a), /No load to estimate/);
  assert.doesNotMatch(html(a), />0 ft³|About 0%/);
  await a.tap("spaceReview");
  await choose(a, 44, "donate");
  await a.tap("spaceSave");
  await a.tap("close");
  await a.tap("spaceStart");
  assert.match(html(a), /Already set aside · 4 pieces/);
  await a.tap("spaceToggle", 44);
  await a.tap("spaceReview");
  await a.tap("spaceSave");
  await a.tap("close");
  assert.deepEqual(await a.copy(), reopen(b));
});
test("B2097, B2100, B2120–22 • a thousand lines and a multi-page decision", () => {
  const b = E.blank();
  for (let i = 1; i <= 1000; i++)
    addLine(b, i, `<i title="unsafe">Futón & chair</i> ${i % 3}`, "Ben's room", [1, 2]);
  const t = new S.Trial(b);
  let view = V.panel(b, t);
  const step = (act, id, value) => {
    view = V.advance(b, view.space, act, id, value);
    assert.ok(view, act);
    return body(view);
  };
  const first = body(view);
  assert.match(first, /1–12 of 1000/);
  assert.equal(first.match(/data-act="spaceToggle"/g).length, 12);
  assert.ok(first.includes("&lt;i title=&quot;unsafe&quot;&gt;"));
  assert.doesNotMatch(first, /<i title="unsafe">/);
  assert.ok(first.length < 20000);
  const firstTag = view.space.page[0].number;
  step("spaceNext");
  assert.equal(V.advance(b, view.space, "spaceToggle", String(firstTag)), null);
  step("spaceSearch", "", "item #999");
  assert.deepEqual(
    view.space.page.map((r) => r.number),
    [999],
  );
  step("spaceToggle", "999");
  const match = step("spaceSearch", "", "futon ben");
  assert.match(match, /1–12 of 1000/);
  const invalid = step("spaceSearch", "", "#0");
  assert.match(invalid, /No matches/);
  assert.equal(t.count, 1);
  step("spaceAll");
  for (let n = 1; n <= 24; n++) t.toggle(t.lines.find((r) => r.number === n));
  assert.equal(t.count, 25);
  step("spaceReview");
  for (let i = 0; i < 3; i++) {
    const page = view.space.page;
    assert.equal(page.length, i === 2 ? 1 : 12);
    assert.equal(body(view).match(/<select/g).length, page.length);
    assert.doesNotMatch(body(view), /spaceSave/);
    if (i !== 2) assert.equal(V.advance(b, view.space, "spaceNext"), null);
    for (const r of page)
      step("spacePlan", String(r.number), r.number === 999 ? "storage" : "sell");
    if (i < 2) step("spaceNext");
  }
  assert.match(body(view), /spaceSave/);
  step("spacePrev");
  assert.doesNotMatch(body(view), /spaceSave/);
  step("spaceNext");
  const saved = t.save(b);
  assert.deepEqual(
    saved.items.filter((r) => r.disposition !== "move").map((r) => r.number),
    [...Array.from({ length: 24 }, (_, i) => i + 1), 999],
  );
  assert.equal(saved.items[998].disposition, "storage");
  assert.deepEqual(saved.worksheets, b.worksheets);
});
