import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as M from "../src/itemized.mjs";
import * as Copy from "../src/itemizedcopy.mjs";
import * as L from "../src/linecheck.mjs";
import * as P from "../src/pages.mjs";
import * as A from "../src/pricerows.mjs";
import * as U from "../src/ui.mjs";

const document = "Moving: $1,200.50\nDiscount: ($300.75)\nTotal: $899.74\nDeposit: $0";
const state = () => M.begin({ prices: A.scan(document) });
const page = (s) => U.content(M.sheet(s));
const command = (s, name, index = null, approved = true) =>
  M.advance(s, name, index, () => approved);
const capture = (s, fields) => M.capture(s, new Map(Object.entries(fields)));
const edit = (s, role, amount, label = "") =>
  capture(s, { "line-role": role, "line-name": label, "line-price": amount });
const submit = (s) => command(s, "submit");
const fail = (key, fn) => assert.throws(fn, (e) => e.message === key);
function approve(s, repeat = false) {
  capture(s, repeat ? { confirmed: "on", repeat: "on" } : { confirmed: "on" });
  submit(s);
  return s.answer;
}

test("the worksheet is reachable before setup, on an active move and inside an unsaved offer", () => {
  const book = E.blank();
  for (const screen of [
    P.welcome(),
    P.view(book, "movers", "pickup", false),
    F.sheet(F.record("offer", book, "")),
  ]) {
    assert.match(U.content(screen), /data-act="checkMath"/);
  }
  assert.match(U.content(P.welcome()), /lang="es">Revisar los cargos/);
  assert.match(page(M.begin()), /Enter by hand/);
  assert.match(page(M.begin({ lang: "es" })), /Ingresar a mano/);
  for (const lang of ["en", "es"]) {
    const s = M.begin({ lang });
    assert.doesNotMatch(page(s), /undefined|\[object |<a |href=|file"|formaction/);
    command(s, "example");
    assert.equal(L.inspect(s.sheet).open.length, 0, lang);
    assert.equal(approve(s).difference, -9500, lang);
    assert.doesNotMatch(page(s), /apply-|undefined|\[object /);
    fail("changed", () => submit(s));
  }
});
test("switching languages preserves a paste, a correction, a checked list, a selection and independent drafts", () => {
  const s = M.begin({ lang: "es", existing: { total: 80000, deposit: "invalid" } });
  capture(s, { prices: document });
  command(s, "language");
  assert.equal(s.raw, document);
  submit(s);
  assert.equal(s.raw, "");
  assert.equal(s.mode, "review");
  assert.match(page(s), /Line 3/);
  command(s, "change", 2);
  edit(s, "total", "899.75");
  command(s, "language");
  assert.equal(s.lang, "es");
  assert.match(page(s), /value="899.75"/);
  assert.match(page(s), /Total: \$899.74/);
  assert.equal(command(s, "escape", null, false).stay, true);
  assert.equal(s.mode, "edit");
  assert.equal(submit(s).focus, "#amount-row-2");
  capture(s, { confirmed: "on" });
  command(s, "language");
  assert.match(page(s), /name="confirmed" type="checkbox" checked/);
  submit(s);
  assert.equal(s.answer.difference, 0);
  assert.match(page(s), /Currently \$800.00/);
  assert.match(page(s), /Check existing entry/);
  assert.doesNotMatch(page(s), /checkbox" checked/);
  fail("choose", () => submit(s));
  const changed = "Only deliver the boxes I marked.";
  capture(s, { question: changed, "apply-deposit": "on" });
  command(s, "language");
  assert.match(page(s), /name="apply-deposit" type="checkbox" checked/);
  assert.doesNotMatch(page(s), /I marked/);
  capture(s, { question: "Tengo una pregunta.", "apply-deposit": "on" });
  command(s, "language");
  assert.match(page(s), /I marked/);
  assert.equal(command(s, "return", null, false).stay, true);
  assert.equal(command(s, "close", null, false).stay, true);
  assert.equal(command(s, "submit", null, false).stay, true);
  assert.deepEqual(submit(s).use, { deposit: "0.00" });
  const receipt = s.answer;
  command(s, "return");
  assert.equal(s.answer, null);
  assert.deepEqual(s.drafts, {});
  assert.deepEqual(s.selected, []);
  command(s, "change", 0);
  edit(s, "charge", "1200.51", "Moving");
  submit(s);
  assert.equal(s.confirmed, false);
  fail("confirm", () => submit(s));
  fail("changed", () => L.use(s.sheet, receipt, ["deposit"]));
  assert.equal(approve(s).difference, -1);
  assert.match(page(s), /lower by \$0.01/);
});

test("read the printed total, add a missing credit and a known zero by hand without assigning a blank", () => {
  const s = M.begin();
  command(s, "manual");
  assert.equal(s.mode, "edit");
  assert.equal(s.fields.role, "total");
  fail("amount", () => submit(s));
  edit(s, "total", "89.50");
  submit(s);
  for (const row of [
    ["charge", "100", "Transportation"],
    ["credit", "10.50", "Fuel credit"],
    ["deposit", "0"],
  ]) {
    command(s, "add");
    edit(s, ...row);
    submit(s);
  }
  assert.equal(approve(s).difference, 0);
  assert.equal(s.answer.deposit, 0);
  capture(s, { question: L.question(s.answer), "apply-total": "on" });
  assert.deepEqual(submit(s).use, { total: "89.50" });
  command(s, "return");
  command(s, "omit", 3);
  assert.equal(approve(s).deposit, null);
  assert.doesNotMatch(page(s), /apply-deposit/);
  command(s, "return");
  command(s, "omit", 0);
  assert.equal(approve(s).sum, 8950);
  assert.doesNotMatch(page(s), /apply-|Start a quote/);
  fail("choose", () => submit(s));
  assert.equal(command(s, "close", null, false).close, true);
});
test("the practice check returns to the actual draft and a declined restart loses nothing", () => {
  const s = M.begin({ existing: { total: 420, deposit: null } });
  capture(s, { prices: document });
  assert.equal(command(s, "current", null, false).stay, true);
  assert.equal(command(s, "manual", null, false).stay, true);
  command(s, "example");
  assert.equal(command(s, "close", null, false).stay, true);
  command(s, "language");
  command(s, "escape");
  assert.equal(s.raw, document);
  assert.equal(s.lang, "es");
  assert.equal(s.sheet.example, false);
  assert.equal(s.current, true);
  command(s, "current");
  assert.deepEqual(
    s.sheet.rows.map((x) => x.value),
    [420],
  );
  assert.equal(command(s, "restart", null, false).stay, true);
  assert.equal(s.sheet.rows.length, 1);
  command(s, "restart");
  assert.equal(s.mode, "paste");
  assert.equal(s.raw, "");
  assert.equal(s.sheet.rows.length, 0);
});
test("suspicious and competing rows remain findable after filtering, omission, correction and restoration", () => {
  const s = M.begin({ prices: A.scan(`${document}\nTotal: $950\nParking $5 or $9\nMoving $30`) });
  assert.match(page(s), /Check which applies/);
  fail("openLines", () => approve(s, true));
  assert.equal(command(s, "resolve").focus, "#amount-row-2");
  assert.equal(s.only, true);
  assert.doesNotMatch(page(s), /id="amount-row-1"/);
  assert.equal(command(s, "omit", 4).focus, "#amount-row-0");
  command(s, "filter");
  assert.match(page(s), /Undo exclusion/);
  command(s, "restore", 4);
  assert.equal(L.inspect(s.sheet).totals.length, 2);
  command(s, "omit", 4);
  assert.equal(command(s, "resolve").focus, "#amount-row-5");
  command(s, "change", 5);
  edit(s, "charge", "5.25", "Parking");
  submit(s);
  fail("duplicate", () => approve(s));
  const result = approve(s, true);
  assert.equal(result.sum, 93500);
  assert.equal(result.difference, -3526);
  command(s, "return");
  command(s, "omit", 6);
  assert.equal(s.only, false);
  assert.equal(s.repeat, false);
  assert.equal(s.confirmed, false);
  assert.equal(L.inspect(s.sheet).flagged.length, 0);
  assert.equal(approve(s).sum, 90500);
});
test("500 charges, a last-page deposit and a late correction never display more than 8 rows at once", () => {
  const raw = Array.from({ length: 500 }, (_, i) =>
    i === 499
      ? "Unknown $10"
      : `Service team${String.fromCharCode(65 + Math.floor(i / 26), 65 + (i % 26))}: $1`,
  );
  raw.push("Total: $500", "Deposit: $25");
  const s = M.begin({ prices: A.scan(raw.join("\n")) });
  assert.deepEqual(L.inspect(s.sheet).open, [499]);
  assert.equal(command(s, "resolve").focus, "#amount-row-499");
  command(s, "change", 499);
  edit(s, "charge", "1", "Reassembly");
  const back = submit(s);
  assert.equal(s.only, false);
  assert.equal(s.page, 62);
  assert.equal(back.focus, "#amount-row-499");
  assert.match(page(s), /497–502 of 502/);
  assert.match(page(s), /Deposit: \$25/);
  fail("changed", () => command(s, "omit", 0));
  command(s, "prev");
  assert.equal((page(s).match(/class="amount-row"/g) ?? []).length, 8);
  command(s, "change", 495);
  assert.equal(command(s, "cancel").focus, "#amount-row-495");
  command(s, "next");
  assert.equal(approve(s).sum, 50000);
});
test("labels and drafts remain data, long names, rates and contextual prices cannot become charges", () => {
  const raw =
    '</textarea><a href="https://example.invalid">Click</a><input name="confirmed" checked>';
  const s = M.begin();
  capture(s, { prices: raw });
  command(s, "language");
  assert.doesNotMatch(page(s), /<a |<input |<iframe |<script|<img/);
  assert.match(page(s), /&lt;\/textarea&gt;/);
  command(s, "manual");
  edit(s, "charge", "100", raw);
  fail("label", () => submit(s));
  assert.doesNotMatch(page(s), /<a |name="confirmed"/);
  edit(s, "charge", "100", "x".repeat(121));
  fail("label", () => submit(s));
  for (const name of [
    "Subtotal",
    "Total",
    "Deposit",
    "Anticipo",
    "Hourly rate",
    "Pago inicial",
    "Amount paid",
    "per hour",
    "Balance",
    "Pago",
    "Tarifa",
    "Saldo",
  ]) {
    edit(s, "charge", "10", name);
    fail("separateLabel", () => submit(s));
  }
  assert.match(U.content(M.preview(s.fields, Copy.words("es"))), /tarifa/);
  edit(s, "charge", "100", "Fuel");
  submit(s);
  approve(s);
  capture(s, { question: raw });
  command(s, "language");
  command(s, "language");
  assert.doesNotMatch(page(s), /<a |name="confirmed"/);
});
test("withdrawing the current review keeps the source and invalidates its confirmation", () => {
  const s = state();
  approve(s);
  command(s, "return");
  command(s, "change", 1);
  assert.equal(s.fields.role, "credit");
  assert.equal(s.fields.amount, "300.75");
  command(s, "cancel");
  assert.equal(s.confirmed, true);
  command(s, "change", 1);
  edit(s, "credit", "$300.74", "Packing credit");
  submit(s);
  assert.equal(s.confirmed, false);
  assert.match(page(s), /Discount: \(\$300.75\)/);
  assert.match(page(s), /-\$300.74/);
  assert.equal(command(s, "escape", null, false).stay, true);
});
