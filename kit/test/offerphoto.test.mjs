import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as Row from "../src/offerrows.mjs";
import * as PaperWindow from "../src/paperwindow.mjs";
import * as S from "../src/scope.mjs";
import * as U from "../src/ui.mjs";
import { apply, reopen, sheet } from "./helpers.mjs";
import { delay, erased, paper } from "./paper-adapter.mjs";
import { tree } from "./photo-adapter.mjs";

test("B2789 B2791 bilingual instructions and only the offer field can receive focus", async () => {
  for (const lang of ["en", "es"]) {
    const text = U.content(PaperWindow.content(lang, true));
    assert.match(
      text,
      lang === "es" ? /números de fila, precios, exclusiones/ : /row numbers, prices, exclusions/,
    );
    assert.doesNotMatch(text, /\s(?:name|data-act|src|href)=/);
  }
  const a = await paper(undefined, true);
  assert.equal(a.main.querySelector("#f-lines"), null);
  assert.equal(a.field.id, "f-pasted");
  assert.equal(a.field.attrs.get("spellcheck"), "false");
  const earlier = a.field.value;
  const draft = () =>
    a.main
      .descendants()
      .filter((el) => el.name)
      .map((el) => [el.name, el.value]);
  const before = draft();
  await a.load();
  assert.match(a.status(), /Dining chairs/);
  await a.press("rotate");
  await a.slide(75);
  await a.press("lang");
  assert.match(a.status(), /4 × Sillas/);
  assert.equal(a.find("position").value, "75");
  await a.press("type");
  assert.equal(a.focus, a.field);
  assert.equal(a.field.value, earlier);
  assert.deepEqual(draft(), before);
  assert.equal(a.files.length, 0);
});

test("B2790 either fold, print and hidden tabs release pixels while preserving written quantities", async () => {
  const a = await paper(undefined, true);
  for (const mode of ["parent", "section", "print", "tab"]) {
    await a.load();
    const source = a.sources.at(-1),
      preview = a.find("view"),
      control = a.control("type");
    a.focus = null;
    if (mode === "print") await a.window.send("beforeprint");
    else if (mode === "tab") {
      a.document.hidden = true;
      await a.document.send("visibilitychange");
      a.document.hidden = false;
    } else {
      const fold = mode === "parent" ? a.outer : a.panel;
      fold.open = false;
      await fold.send("toggle");
      fold.open = true;
    }
    erased(source);
    erased(preview);
    assert.equal(a.find("tools").hidden, true);
    await a.press(control);
    assert.notEqual(a.focus, a.field);
    assert.equal(a.field.value, "4 × Dining chairs\n18 boxes");
  }
  assert.doesNotMatch(a.printer.innerHTML, /Private|paper-reference|paper-view/);
});

test("B2790 B2793 the whole offer disclosure can interrupt a pending decode", async () => {
  const wait = delay(),
    start = delay();
  const a = await paper(async () => {
    start.resolve();
    return wait.promise;
  }, true);
  const loading = a.load();
  await start.promise;
  a.outer.open = false;
  const n = a.chosen;
  await a.pick();
  assert.equal(a.chosen, n);
  await a.outer.send("toggle");
  a.outer.open = true;
  wait.resolve(a.bitmap());
  await loading;
  assert.equal(a.sources.length, 0);
  assert.equal(a.closed, 1);
  assert.equal(a.find("tools").hidden, true);
});

test("B2791 a delayed file selection can still fill the offer while a reference is visible", async () => {
  const a = await paper(undefined, true);
  a.window.confirm = () => true;
  const raw = "Item,Quantity\nDining chairs,4\nBoxes,18";
  const bytes = new TextEncoder().encode(raw);
  const start = delay(),
    wait = delay();
  const file = a.main.querySelector("#bid-file");
  file.form = a.form;
  file.files = [
    {
      name: "terms.csv",
      size: bytes.length,
      slice: () => ({
        arrayBuffer: () => {
          start.resolve();
          return wait.promise;
        },
      }),
    },
  ];
  const chosen = a.dialog.send("change", file);
  await start.promise;
  await a.load();
  await a.slide(39);
  assert.equal(a.field.value, "4 × Dining chairs\n18 boxes");
  wait.resolve(bytes.buffer);
  await chosen;
  assert.equal(a.field.value, raw);
  assert.equal(a.find("position").value, "39");
  assert.equal(a.sources[0].width, 64);
  await a.rows("start");
  erased(a.sources[0]);
  assert.equal(a.main.querySelector("#scope-fields").hidden, true);
});

test("B2790 B2793 back keeps checked source text and a stale control cannot reach another bid", async () => {
  const a = await paper(undefined, true);
  await a.load();
  const previous = a.find("view");
  await a.rows("start");
  erased(previous);
  assert.equal(a.main.querySelector("#scope-fields").hidden, true);
  const count = a.chosen;
  await a.pick();
  assert.equal(a.chosen, count);
  await a.dialog.send("cancel");
  assert.equal(a.focus, a.field);
  assert.equal(a.field.value, "4 × Dining chairs\n18 boxes");
  assert.equal(a.find("tools").hidden, true);
  await a.load();
  const photo = a.find("view"),
    old = a.control("type");
  const offer = a.offers[1];
  await a.click("scope", offer);
  erased(photo);
  assert.notEqual(a.main.querySelector("#f-pasted"), a.field);
  assert.equal(a.main.querySelector("#f-pasted").value, "");
  a.focus = null;
  await a.press(old);
  assert.equal(a.focus, null);
});

test("B2794 review remains available without a browser image decoder", async () => {
  const a = await paper(null, true);
  await a.press("choose");
  assert.match(a.status(), /can’t show/);
  assert.equal(a.chosen, 0);
  assert.ok(a.main.querySelector("#bid-file"));
  await a.rows("start");
  assert.ok(a.main.querySelector("#bid-heading"));
  assert.equal(a.main.querySelector("#scope-fields").hidden, true);
});

test("B2792 B2795 B2796 six at home, four quoted, 18 of 34 boxes and a lamp still unanswered", () => {
  const initial = E.blank();
  const first = E.make({
    kind: "estimate",
    terms: { ...E.terms("Practice"), total: E.amount(85000), deposit: E.amount(12000) },
    baselineId: null,
  });
  initial.offers.push(first);
  initial.selected = first.id;
  const book = apply(initial, "list", {
    room: "Private room",
    type: "item",
    lines: "6 × Dining chair\nLamp",
  });
  const before = E.serialize(book);
  const editor = sheet("scope", book, first.id);
  assert.ok(editor.includes(U.content(PaperWindow.entry(true))));
  assert.ok(editor.indexOf('id="paper-reference"') < editor.indexOf('id="f-pasted"'));
  const entered = { boxBasis: "manual", plannedBoxes: "34" };
  const targets = S.listTargets(book, (k) => entered[k] ?? "");
  const text = "4 × Dining chairs\n18 × Boxes";
  const rows = Row.begin(text, targets);
  assert.equal(Row.review(rows).gaps.length, 2);
  assert.deepEqual(
    Row.review(rows).open.map((t) => t.label),
    ["Lamp"],
  );
  assert.throws(() => Row.apply(rows, text, targets), { code: "consent" });
  rows.approved = true;
  const changes = Row.apply(rows, text, targets);
  assert.equal(changes.length, 2);
  assert.equal(E.serialize(book), before);
  const filled = Object.fromEntries(changes.map((x) => [x.field, x.quantity]));
  const stored = reopen(apply(book, "scope", { ...entered, ...filled }, first.id));
  const result = S.review(stored, stored.offers[0]);
  assert.equal(result.unchecked.length, 1);
  assert.equal(result.differences.length, 1);
  assert.equal(result.quoted, 18);
  assert.equal(result.planned, 34);
  assert.deepEqual(stored.offers, book.offers);
  assert.deepEqual(stored.items, book.items);
  const privateVersion = S.discrepancyRequest(stored, stored.offers[0]);
  assert.match(privateVersion, /1 different item count/);
  assert.match(privateVersion, /18 boxes\. I expect 34/);
  assert.match(privateVersion, /quantity on 1 line of my inventory/);
  assert.doesNotMatch(privateVersion, /omission|Lamp|Dining chair|Private room/);
  const detailed = S.discrepancyRequest(stored, stored.offers[0], true);
  assert.match(detailed, /Dining chair/);
  assert.doesNotMatch(detailed, /Lamp|Private room/);
  assert.doesNotMatch(
    E.serialize(stored),
    /4 × Dining chairs|18 × Boxes|paper-reference|image\/|Private reference/,
  );
  const form = tree({}).element("main");
  form.innerHTML = sheet("scope", stored, first.id);
  const current = S.listTargets(
    stored,
    (key) => form.querySelector(`[name="${key}"]`)?.value ?? "",
  );
  assert.deepEqual(
    current.map((r) => r.filled),
    ["4", "", "18"],
  );
  assert.equal(Row.review(Row.begin(text, current)).gaps.length, 0);
});
