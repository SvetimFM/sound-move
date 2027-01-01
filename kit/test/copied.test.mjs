import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as X from "../src/planning.mjs";
import * as Roster from "../src/roster.mjs";
import * as U from "../src/ui.mjs";
import { dataFor, reopen } from "./helpers.mjs";

function blank() {
  const b = E.blank();
  b.profile.toCity = "Tacoma";
  b.profile.toState = "WA";
  return b;
}
const html = (v) => U.content(F.sheet(v));
const begin = (b, lines, language = "en", options = {}) =>
  Roster.fromCopied(b, dataFor({ lines, room: "Den", ...options }), language);
const checked = (b, step, fields) =>
  Roster.readCopied(b, step, dataFor({ room: "Den", ...fields }));
const one = { name1: "Dining chairs", pieces1: "4" };
const approve = dataFor({ checkedList: true });
const save = (b, view, fd) => E.update(b, (n) => view.apply(n, fd));

test("B3049 · enter through the list editor without losing regular paste, files or photo reference", () => {
  const b = blank();
  const entry = html(Roster.entry(b));
  assert.match(entry, /Check copied lines/);
  assert.match(entry, /Revisar líneas/);
  assert.match(entry, /Live Text/);
  assert.match(entry, /clipboard/i);
  for (const token of ["listFile", "listSample", "Use a photo for reference", "Review list"])
    assert.ok(entry.includes(token));
  assert.equal(
    Roster.start(b, dataFor({ lines: "2 Chairs", room: "Den" })).rows[0].label,
    "2 Chairs",
  );
});

test("B3050 · every count starts empty, including very plausible numbers and explicit multipliers", () => {
  const b = blank();
  const step = begin(b, "77 Dining chairs\n4 × Lamps\nMirror");
  const source = html(step);
  assert.match(source, /77 Dining chairs/);
  assert.match(source, /value="Dining chairs"/);
  assert.match(source, /value="Lamps"/);
  assert.equal(
    (source.match(/autocorrect="off" autocapitalize="off" spellcheck="false"/g) ?? []).length,
    4,
  );
  for (const n of [1, 2, 3]) {
    const field = source.match(new RegExp(`<input[^>]*name="pieces${n}"[^>]*>`))?.[0];
    assert.ok(field);
    assert.match(field, /value=""/);
    assert.match(field, /inputmode="numeric"/);
  }
  assert.equal(step.apply, undefined);
  assert.throws(
    () => checked(b, step, one),
    (err) => err.line === 2,
  );
  assert.equal(b.items.length, 0);
});

test("B3051 · check 77 as a row number, leave out a mirror, confirm and reopen only the corrected count", () => {
  const b = blank();
  const step = begin(b, "77 Dining chairs\nMirror");
  const draft = checked(b, step, { ...one, skip2: true });
  assert.equal(draft.rows.length, 1);
  assert.equal(draft.rows[0].label, "Dining chairs");
  assert.equal(draft.rows[0].quantity, 4);
  assert.doesNotMatch(JSON.stringify(draft.source), /77|Mirror/);
  const view = Roster.page(b, draft);
  assert.match(html(view), /4 loose/);
  assert.match(html(view), /1 of 2 copied lines/);
  assert.throws(() => save(b, view, approve));
  assert.equal(Roster.approval(view, approve), true);
  const after = reopen(save(b, view, approve));
  assert.equal(after.items.length, 1);
  assert.equal(after.items[0].label, "Dining chairs");
  assert.equal(X.amount(after, after.items[0].id), 4);
  assert.equal(b.items.length, 0);
  assert.throws(() => save(b, view, approve));
});

test("B3052 · a Spanish page can keep both repeated chairs after a separate decision", () => {
  const b = blank();
  const step = begin(b, "2 Sillas\r\n\r\n4 lámparas\nEspejo\n3 Platos\n2 Sillas", "es");
  assert.equal(step.copied.lang, "es");
  assert.match(html(step), /Cantidad/);
  assert.match(html(step), /Línea 6/);
  const draft = checked(b, step, {
    room: "Cocina",
    name1: "Sillas",
    pieces1: "2",
    name3: "Lámparas",
    pieces3: "4",
    skip4: true,
    name5: "Platos",
    pieces5: "3",
    name6: "Sillas",
    pieces6: "2",
  });
  const view = Roster.page(b, draft);
  assert.equal(Roster.approval(view, approve), false);
  assert.equal(Roster.summarize(b, draft).pieces, 11);
  const both = dataFor({ checkedList: true, keepDuplicates: true });
  assert.equal(Roster.approval(view, both), true);
  const after = reopen(save(b, view, both));
  assert.deepEqual(
    after.items.map((r) => r.label),
    ["Sillas", "Lámparas", "Platos", "Sillas"],
  );
  assert.ok(after.items.every((r) => r.room === "Cocina"));
});

test("B3055 · recognize an optional prefix without swallowing the first letter of a name", () => {
  const b = blank();
  for (const prefix of ["", "42 ", "3x ", "2 X ", "2\u00a0× ", "88×", "1\u202f"]) {
    for (const label of [
      "Xbox controllers",
      "XL shirts",
      "Xilófonos",
      "X-ray prints",
      "Televisión",
      "Árbol",
      "Lámparas",
    ]) {
      const text = prefix + label;
      const step = begin(b, text);
      assert.equal(step.copied.rows[0].label, label);
      assert.ok(html(step).includes(text.replace(/\p{Zs}/gu, " ")));
      assert.throws(
        () => checked(b, step, { name1: label }),
        (e) => e.field === "pieces1",
      );
      const draft = checked(b, step, { name1: label, pieces1: "7" });
      assert.equal(draft.rows[0].quantity, 7);
      assert.equal(draft.rows[0].label, label);
    }
  }
});

test("B3056 · do not turn a second number, an amount or a heading into an item", () => {
  for (const text of [
    "77 Dining chairs 4",
    "4 lamps\t2",
    "8 × 10 rug",
    "1 x 2 rugs",
    "3xChair",
    "4",
    "Chairs × 4",
    "Item",
    "Description",
    "Qty",
    "Invoice",
    "Estimate",
    "Quote",
    "Signature",
    "Row ID",
    "Customer",
    "Cotización",
    "Suma",
    "Kitchen:",
    "Cocina",
    "Fila",
    "Artículo",
    "Cantidad",
    "Total",
    "$240",
    "Price 349",
    "USD",
    "Dos o tres $",
    "Excluded",
    "DO NOT MOVE",
    "REQUESTED",
    "4 ×",
    " 3.5 m",
    "+3 Tables",
    "3-5 Chairs",
  ]) {
    assert.throws(
      () => begin(blank(), `Chair\n${text}`),
      (e) => e.line === 2,
      text,
    );
  }
});

test("B3057 · reject private details, unsafe lookalikes and hidden characters without quoting them", () => {
  const b = blank();
  const step = begin(b, "Lamp");
  for (const token of [
    "Mara@example.invalid",
    "Gate code",
    "Alarm 3127",
    "Clave de acceso",
    "12 Calle Uno",
    "10 Garden Ct",
    "Passcode",
    "9 Maple St",
    "Buzzer",
    "Postcode",
    "3 Apt 6",
    "8041 Willow Way",
    "código",
    "1 xcode 2123",
    "NÚMERO DE TARJETA",
    "<script>",
    "=3",
    "Lamp\u202e",
    "Lám\u200bpara",
    "1 Ｇate",
    "=HYPERLINK(A2)",
    "415 555 0153",
    "https://example.invalid",
  ]) {
    for (const trial of [
      () => begin(b, token),
      () => checked(b, step, { name1: token, pieces1: "2" }),
    ]) {
      assert.throws(
        trial,
        (e) => e.line === 1 && !e.message.includes(token) && !JSON.stringify(e).includes(token),
        token,
      );
    }
  }
  for (const token of ["Gate code", "10 Garden Ct", "mara@example.invalid"]) {
    assert.throws(() => begin(b, "Lamp", "es", { room: token }));
    assert.throws(() => checked(b, step, { ...one, room: token }));
  }
});

test("B3058 · keep carton labels and spreadsheets out of loose pieces", () => {
  const b = blank();
  for (const text of [
    "Moving box",
    "18 Boxes",
    "2 Cajas de mudanza",
    "1 Carton",
    "Large boxes",
    "Cartons",
  ]) {
    assert.throws(() => begin(b, text), /carton/i, text);
    assert.throws(
      () => checked(b, begin(b, "Mirror"), { name1: text, pieces1: "4" }),
      /carton/i,
      text,
    );
  }
  assert.doesNotThrow(() => begin(b, "Xbox controllers\nBox spring"));
  for (const options of [{ format: "csv" }, { format: "tsv" }, { type: "box" }])
    assert.throws(() => begin(b, "Lamp", "es", options), /caja/);
  assert.equal(
    Roster.start(b, dataFor({ room: "Hall", lines: "Books", type: "box" })).rows[0].type,
    "box",
  );
});

test("B3059 · bound the exercise, reject empty work and keep real line numbers", () => {
  const b = blank();
  for (const raw of ["", "\n ", "e".repeat(161), "\n".repeat(4097), "Lamp\n".repeat(13)])
    assert.throws(() => begin(b, raw));
  const twelve = begin(b, "Lamp\n".repeat(12));
  assert.equal(twelve.copied.rows.length, 12);
  const fields = { room: "Hall" };
  for (let i = 1; i <= 12; i++) {
    fields[`name${i}`] = "Lamp";
    fields[`pieces${i}`] = String(i);
  }
  const d = checked(b, twelve, fields);
  assert.equal(Roster.summarize(b, d).pieces, 78);
  const step = begin(b, "\n77 Chair\n\nDesk");
  assert.throws(
    () => checked(b, step, { name2: "Chair", pieces2: "4" }),
    (err) => err.line === 4 && err.field === "name4",
  );
  assert.throws(() => checked(b, step, { skip2: true, skip4: true }), /at least one/);
  assert.equal(
    checked(b, step, { skip2: true, name4: "Desk", pieces4: "1" }).rows[0].label,
    "Desk",
  );
});

test("B3060 · stop before changing a different inventory and keep the new quantities unambiguous", () => {
  const b = blank();
  const view = begin(b, "77 Dining chairs");
  for (const pieces1 of ["0", "", "-1", "01", "0.5", "501", "1,2", "4x", "1e2", "4 5", "1 x Chair"])
    assert.throws(
      () => checked(b, view, { ...one, pieces1 }),
      (err) => err.field === "pieces1",
    );
  assert.equal(checked(b, view, { ...one, pieces1: "500" }).rows[0].quantity, 500);
  assert.throws(() => checked(b, view, { ...one, room: " " }));
  assert.throws(() => checked(b, view, { ...one, name1: "3 × Chair" }));
  const other = blank();
  const draft = checked(b, view, one);
  assert.doesNotThrow(() => Roster.checkDestination(b, draft));
  assert.throws(() => Roster.checkDestination(other, draft), /changed/);
  assert.throws(() => Roster.page(other, draft), /changed/);
  assert.throws(() => Roster.page(other, Roster.toggle(draft, 1)), /changed/);
  assert.throws(() => checked(other, view, one), /changed/);
  other.profile.toCity = "Redmond";
  assert.throws(() => checked(other, view, one), /changed/);
  assert.throws(() => checked({ ...b, stage: "closed" }, view, one));
  b.profile.toCity = "Olympia";
  assert.throws(() => checked(b, view, one), /changed/);
  assert.equal(b.items.length, 0);
});
