import assert from "node:assert/strict";
import test from "node:test";
import { build } from "../build.mjs";
import * as PhotoWords from "../src/photowords.mjs";
import { photoGuide } from "./photo-adapter.mjs";

const swatch = Buffer.from(
  "iVBORw0KGgoAAAANSUhEUgAAAEAAAAAwAQMAAACbhe5cAAAAA1BMVEU2ZEj+CsP5AAAADklEQVQYlWNgGAVDCQAAAbAAAZoYlOgAAAAASUVORK5CYII=",
  "base64",
);
const bitmap = () => ({ width: 64, height: 48, close() {} });
const tallyFile = async (options = {}) => {
  const a = await photoGuide({ decode: bitmap, ...options });
  await a.launch();
  await a.file(swatch);
  assert.equal(a.find("#tally-error").textContent, "");
  return a;
};
const tapAt = (a, x, y) =>
  a.tap(a.find("#tally-board"), { clientX: x + a.rect.left, clientY: y + a.rect.top });

test("B2677–79 • practice works without a decoder, in two languages and without a write route", async () => {
  for (const lang of ["en", "es"]) {
    const a = await photoGuide({ lang });
    const t = PhotoWords.text(lang);
    const old = a.form.values;
    await a.launch();
    assert.equal(a.button("choose"), null);
    assert.equal(a.sheet.lang, lang);
    assert.ok(a.find("#tally-start").innerHTML.includes(t.unsupported));
    await a.tap("practice");
    assert.equal(a.find("#tally-choice").value, "chair");
    assert.equal(a.button("review").disabled, true);
    await a.tap("add");
    await a.tap("add");
    a.choose("table");
    await a.tap("add");
    a.choose("carton");
    await a.tap("add");
    await a.tap("review");
    assert.equal(a.focus.id, "tally-heading");
    assert.ok(a.find("#tally-review").innerHTML.includes(t.correct));
    assert.equal(a.button("confirm"), null);
    await a.tap("back");
    await a.tap("undo");
    await a.tap("review");
    assert.ok(a.find("#tally-review").innerHTML.includes(t.again));
    await a.tap("restart");
    await a.tap("exit");
    assert.deepEqual(a.form.values, old);
    assert.equal(a.files.length, 0);
    assert.equal(a.sheet.open, false);
  }
});
test("B2683–87 • resize, reject a nearby mark, add an adjacent item by button and correct by number", async () => {
  const a = await tallyFile();
  const preview = a.find("canvas");
  assert.deepEqual(a.draws, [[0, 0, 64, 48]]);
  assert.equal(preview.width, 64);
  a.choose("chair");
  await tapAt(a, 270, 160);
  assert.match(a.find("#tally-pins").innerHTML, /cx="270" cy="160"/);
  await tapAt(a, 272, 162);
  assert.match(a.find("#tally-error").textContent, /nearby/);
  assert.equal(a.focus.id, "tally-error");
  a.rect.width = 270;
  a.rect.height = 160;
  await a.window.send("resize");
  assert.match(a.find("#tally-pins").innerHTML, /cx="135" cy="80"/);
  await a.tap("add");
  assert.equal(a.find("#tally-error").hidden, true);
  a.choose("table");
  await tapAt(a, 200, 90);
  assert.match(a.find("#tally-list").innerHTML, /Added with the button/);
  const remove = a.find('[data-number="2"]');
  await a.tap(remove);
  await a.tap(remove);
  assert.equal(a.focus.dataset.number, "3");
  assert.match(a.find("#tally-total").textContent, /here · 2/);
  assert.equal(a.find('[data-number="2"]'), null);
  await a.tap("undo");
  await a.tap("undo");
  assert.equal(a.button("undo").disabled, true);
  assert.equal(a.button("review").disabled, true);
  assert.equal(a.focus.dataset.photo, "add");
  await a.tap("close");
  assert.equal(preview.width, 0);
  assert.equal(preview.height, 0);
});
test("B2688–89, B2696 • keep typed work and apply once to the outer form before standard review", async () => {
  const a = await tallyFile({ lang: "es" });
  const old = a.form.values;
  a.choose("chair");
  await a.tap("add");
  a.choose("carton");
  await a.tap("add");
  await a.tap("add");
  const oldPlus = a.button("add");
  await a.tap("review");
  const rows = a.find("#tally-review").innerHTML;
  assert.match(rows, /Ya anotados[\s\S]+<dd>2<\/dd>[\s\S]+<dd>\+1<\/dd>[\s\S]+<strong>3<\/strong>/);
  assert.match(rows, /Cada caja de mudanza/);
  assert.match(rows, /Dining area/);
  assert.doesNotMatch(rows, /private-family-photo/);
  const first = a.button("confirm");
  await a.tap(oldPlus);
  await a.tap("back");
  await a.tap("review");
  await a.tap(first);
  assert.equal(a.sheet.open, true);
  assert.deepEqual(a.form.values, old);
  const current = a.button("confirm");
  await a.tap(current);
  await a.tap(current);
  assert.equal(a.sheet.open, false);
  assert.equal(a.focus.id, "pick-photo-result");
  assert.match(a.focus.textContent, /borrador · 3/);
  assert.equal(a.namedItem("qty-chair").value, "3");
  assert.equal(a.namedItem("qty-carton").value, "2");
  assert.equal(a.namedItem("pickRoom").value, "Dining area");
  assert.equal(a.files.length, 0);
  await a.document.send("submit", a.form);
  assert.match(a.dialog.innerHTML, /name="checkedList"/);
  assert.match(a.dialog.innerHTML, /Silla/);
  assert.doesNotMatch(a.dialog.innerHTML, /private-family-photo|tally-pins|<canvas|image\/png/);
});
test("B2690–91 • Escape confirms, help and printing hide the picture, earlier counts are untouched", async () => {
  for (const step of ["escape", "print", "hide", "pagehide", "help"]) {
    const a = await tallyFile();
    const old = a.form.values;
    const picture = a.find("canvas");
    await a.tap("add");
    assert.equal(await a.window.send("beforeunload"), true);
    if (step === "escape") {
      a.answers.push(false, true);
      await a.sheet.send("cancel");
      assert.match(a.question, /Discard/);
      assert.equal(a.sheet.open, true);
      await a.sheet.send("cancel");
    } else if (step === "hide") await a.hide();
    else if (step === "pagehide") await a.window.send("pagehide");
    else if (step === "help") {
      await a.tap("help");
      assert.equal(a.document.querySelector("#truck-help").open, true);
    } else {
      await a.window.send("beforeprint");
      assert.doesNotMatch(a.printer.innerHTML, /Dining area|private-family-photo|tally-|<canvas/);
    }
    assert.equal(a.sheet.open, false, step);
    assert.equal(picture.width, 0, step);
    assert.equal(a.sheet.innerHTML, "");
    assert.deepEqual(a.form.values, old);
    assert.equal(a.files.length, 0);
  }
});
test("B2692–93 • a picker may hide the start page, but a late bitmap can never paint over another activity", async () => {
  for (const action of ["practice", "cancel", "hide", "print"]) {
    const pending = Promise.withResolvers();
    const started = Promise.withResolvers();
    const a = await photoGuide({
      decode: () => {
        started.resolve();
        return pending.promise;
      },
    });
    await a.launch();
    await a.hide();
    assert.equal(a.sheet.open, true);
    const field = a.find("#tally-file");
    const reading = a.file(swatch);
    await started.promise;
    assert.equal(field.value, "");
    if (action === "hide") await a.hide();
    else if (action === "cancel") await a.tap("close");
    else if (action === "print") await a.window.send("beforeprint");
    else await a.tap("practice");
    let closed = false;
    pending.resolve({
      ...bitmap(),
      close() {
        closed = true;
      },
    });
    await reading;
    assert.equal(closed, true);
    assert.deepEqual(a.draws, []);
    assert.equal(a.sheet.open, action === "practice");
    assert.equal(a.find("canvas"), null);
  }
});
test("B2692 • a damaged file leaves no name or partially drawn canvas and a retry works", async () => {
  const a = await photoGuide({ decode: bitmap });
  await a.launch();
  const picker = a.find("#tally-file");
  await a.file(new Uint8Array(32));
  assert.equal(picker.value, "");
  assert.match(a.find("#tally-error").textContent, /JPEG or PNG/);
  assert.doesNotMatch(a.find("#tally-error").textContent, /private-family/);
  assert.equal(a.find("canvas"), null);
  assert.notEqual(a.find("#tally-file"), picker);
  await a.file(swatch);
  assert.ok(a.find("canvas"));
  assert.equal(a.find("#tally-error").hidden, true);
});
test("B2694–95 • invalid totals, stale fields, covered submit and an old button cannot change the list", async () => {
  const a = await tallyFile({ earlier: "500" });
  a.choose("chair");
  await a.tap("add");
  await a.tap("review");
  assert.match(a.find("#tally-error").textContent, /500/);
  assert.equal(a.button("confirm"), null);
  await a.tap("undo");
  a.choose("lamp");
  await a.tap("add");
  await a.tap("review");
  const before = a.dialog.innerHTML;
  await a.document.send("submit", a.form);
  await a.click("close");
  assert.equal(a.dialog.innerHTML, before);
  assert.equal(a.dialog.open, true);
  a.namedItem("pickRoom").value = "A different place";
  await a.tap("confirm");
  assert.equal(a.sheet.open, true);
  assert.match(a.find("#tally-error").textContent, /room changed/);
  assert.equal(a.namedItem("qty-lamp").value, "");
  assert.equal(a.namedItem("qty-chair").value, "500");
});
test("B2697–98 • no remote permission, inline style, file path or raw household markup", async () => {
  const blocked = await photoGuide({ customRoom: "West <b>room</b>" });
  const trigger = blocked.parent('[data-act="pickPhoto"]');
  trigger.form = blocked.form;
  await blocked.document.send("click", trigger);
  assert.equal(blocked.sheet, undefined);
  assert.match(blocked.parent("#pick-issue").textContent, /plain names/);
  const a = await tallyFile({ customRoom: 'West & "East"' });
  const room = a.find("#tally-edit").innerHTML;
  assert.match(room, /West &amp; &quot;East&quot;/);
  assert.doesNotMatch(room, /West <b>| style=|private-family-photo| src=/);
  const page = build();
  const csp = page.match(/Content-Security-Policy" content="([^"]+)"/)?.[1];
  assert.match(
    csp,
    /default-src 'none'; script-src 'sha256-[^']+'; style-src 'sha256-[^']+'; img-src data:; connect-src 'none'/,
  );
  assert.doesNotMatch(csp, /blob:|https:|unsafe/);
});

test("B2683 • tap the displayed portrait, never a margin of the surrounding frame", async () => {
  const a = await tallyFile();
  const canvas = a.find("canvas");
  canvas.getBoundingClientRect = () => ({ ...a.rect, width: 160, left: a.rect.left + 190 });
  await tapAt(a, 30, 170);
  assert.match(a.find("#tally-error").textContent, /inside the picture/);
  assert.equal(a.button("review").disabled, true);
  await tapAt(a, 230, 170);
  assert.match(a.find("#tally-pins").innerHTML, /cx="230" cy="170"/);
  canvas.getBoundingClientRect = () => ({ ...a.rect, width: 120, left: a.rect.left + 90 });
  await a.window.send("resize");
  assert.match(a.find("#tally-pins").innerHTML, /cx="120" cy="170"/);
});
