import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as L from "../src/linecheck.mjs";
import * as Amounts from "../src/pricerows.mjs";
import * as Reading from "../src/reading.mjs";

const quotes = [
  "Moving service: $5,000.00\nCredit: packing: ($300.00)\nFuel $150.00\nTotal: $4,850.00\nDeposit: $200.00",
  "Transporte: $5,000.00\nCrédito por embalaje: − $300\nCombustible $150\nTotal estimado: $4,850.00\nAnticipo: $200",
];
const fresh = (s) => L.start(Amounts.scan(s));
const add = (sheet, role, amount, label = "") => L.edit(sheet, null, { role, amount, label });
const omit = (sheet, i) => L.edit(sheet, i, { role: "omit" });
const issue = (code, fn) => assert.throws(fn, (e) => e.message === code);
test("the same 92 whole USD entries including signs, separators and damaged strings", () => {
  const { entries } = JSON.parse(
    readFileSync(new URL("../../schemas/vectors/quote-numbers.json", import.meta.url)),
  );
  assert.ok(entries.length >= 92);
  for (const { text, cents } of entries)
    assert.equal(Amounts.cents(text), cents ?? undefined, text);
});
for (const [i, body] of quotes.entries())
  test(`review only signed charges tied to their own line ${i}`, () => {
    const raw =
      body.replaceAll("\n", "\r\n") +
      "\r\nSubtotal: $5,000.00\r\nPaid: $100.00\r\nBalance: $200.00\r\nHourly rate: $218/hr";
    const sheet = fresh(raw);
    assert.deepEqual(
      sheet.rows.map((x) => x.role),
      ["charge", "credit", "charge", "total", "deposit", "omit", "omit", "omit", "omit"],
    );
    assert.equal(sheet.rows[1].origin.number, 2);
    assert.equal(sheet.rows[1].origin.excerpt, body.split("\n")[1]);
    issue("confirm", () => L.review(sheet, false));
    issue("confirm", () => L.review(sheet, "true"));
    const answer = L.review(sheet, true);
    assert.deepEqual(
      [
        answer.total,
        answer.deposit,
        answer.charges,
        answer.credits,
        answer.sum,
        answer.difference,
        answer.count,
        answer.left,
      ],
      [485000, 20000, 515000, 30000, 485000, 0, 3, 4],
    );
    assert.deepEqual(L.use(sheet, answer, ["deposit"]), { deposit: "200.00" });
    assert.deepEqual(L.use(sheet, answer, ["deposit", "total"]), {
      deposit: "200.00",
      total: "4850.00",
    });
    issue("choose", () => L.use(sheet, answer, []));
    for (const invalid of ["sum", "charges", "label", "__proto__"])
      issue("choose", () => L.use(sheet, answer, [invalid]));
    assert.match(L.question(answer), /deposit be applied/);
    assert.match(L.question(answer, "es"), /depósito/);
    for (const text of [L.question(answer), L.question(answer, "es"), JSON.stringify(answer)])
      assert.doesNotMatch(text, /Fuel|Combustible|parking|label|origin/i);
  });

test("suggestions keep the direction, including a detached sign or unmarked adjustment", () => {
  for (const s of [
    "Packing credit: $50",
    "Descuento: $50",
    "Refund $300",
    "Fuel: - $300",
    "Fuel: $- -300",
    "Reembolso: +$50",
    "Packing $1,23.50",
    "Packing: $10.005",
    "Packing: $12 or $15",
    "Fuel: $1,23",
    "Credit: $0",
    "Total: − $500",
    "Total: $11 to $15",
    "Deposit: ($30)",
    "x: $35",
    "Fee: USD 1,234.5.67",
  ]) {
    const sheet = fresh(s);
    assert.equal(sheet.rows[0].role, "open", s);
    issue("openLines", () => L.review(sheet, true, true));
  }
  for (const text of ["$−300", "-$300", "($300)", "300", "− 300.00", "USD 300"]) {
    const checked = L.entry({ role: "credit", label: "Packing credit", amount: text });
    assert.equal(checked.value, -30000);
  }
  for (const amount of ["+300", "$+300", "0", "$0"])
    issue("direction", () => L.entry({ role: "credit", label: "Packing", amount }));
  for (const role of ["charge", "deposit", "total"])
    issue("direction", () => L.entry({ role, label: "Fuel", amount: "-300" }));
  issue("credit", () => L.entry({ role: "charge", label: "Descuento", amount: "300" }));
  for (const text of ["−", "−15.000", "USD 200 CAD", "198/hr", "1 234.14", "2,75", "$3.0.0", ""])
    issue("amount", () => L.entry({ role: "charge", label: "Fuel", amount: text }));
});

test("competing prices, deposits, rates and unsupported currencies cannot prefill an agreement", () => {
  for (const [field, start, second] of [
    ["total", "Total: $4,850", "Revised total $5,850"],
    ["total", "Total: $4,850", "Grand total:\n$5,850"],
    ["total", "Total: $4,850", "New price $5,850.00"],
    ["total", "Total: $4,850", "TOTAL $4,950 + fuel"],
    ["total", "Total: $4,850", "Total estimado: $5,850.00"],
    ["total", "Total: $4,850", "Precio total $6,000"],
    ["total", "Total: $4,850", "Estimated total $200/hr"],
    ["total", "Total: $4,850", "All listed prices in CAD"],
    ["total", "Total: $4,850", "Deposit $500 EUR"],
    ["deposit", "Deposit: $200", "A deposit of $800"],
    ["deposit", "Deposit: $200", "Booking deposit: $0.00"],
    ["deposit", "Deposit: $200", "Anticipo $100"],
    ["deposit", "Deposit: $200", "Depósito:\n$300"],
  ])
    for (const pair of [
      [start, second],
      [second, start],
    ]) {
      const found = Reading.read(pair.join("\n"));
      assert.equal(found.terms[field], null, second);
      assert.ok(found.unresolved.includes(field), second);
      assert.ok(found.hints.filter((h) => h.field === field).every((h) => !h.used));
    }
  const stable = Reading.read("Deposit: $50\nTotal: $4,850\nTotal weight: 4,850 lb\nDeposit $50");
  assert.equal(stable.terms.total.amountCents, 485000);
  assert.equal(stable.terms.deposit.amountCents, 5000);
});

test("edits recompute both directions and cannot revive an earlier approval", () => {
  const original = fresh(quotes[0]);
  const approved = L.review(original, true);
  for (const n of [-1, 0, 1, -100, 100, 10000]) {
    const edited = L.edit(original, 3, {
      role: "total",
      amount: E.priceInput(E.amount(485000 + n)),
    });
    assert.equal(edited.rows[3].origin.excerpt, "Total: $4,850.00");
    const report = L.review(edited, true);
    assert.equal(report.difference, n);
    if (n !== 0) {
      assert.ok(L.question(report).includes(n < 0 ? "lower" : "higher"));
      assert.ok(L.question(report, "es").includes(n < 0 ? "menor" : "mayor"));
    }
    issue("changed", () => L.use(edited, approved, ["total"]));
    issue("changed", () => L.use(original, report, ["deposit"]));
    issue("changed", () => L.use(edited, { ...report }, ["total"]));
  }
  assert.ok(Object.isFrozen(original.rows[0].origin) && Object.isFrozen(approved));
  const removed = omit(original, 1);
  assert.equal(L.review(removed, true).difference, -30000);
  assert.equal(L.review(L.restore(removed, 1), true).difference, 0);
  const example = L.start(Amounts.scan(quotes[0]), true);
  issue("changed", () => L.use(example, L.review(example, true), ["deposit"]));
});

test("every scalar and duplicated service must be decided explicitly", () => {
  let s = fresh(`${quotes[0]}\nFuel: $125\nTotal: $4,850.00\nDeposit: $0`);
  assert.deepEqual(L.inspect(s).unresolved, [3, 4, 6, 7]);
  assert.deepEqual(L.inspect(s).duplicate, [2, 5]);
  issue("openLines", () => L.review(s, true, true));
  s = omit(omit(s, 6), 7);
  issue("duplicate", () => L.review(s, true, false));
  assert.equal(L.review(s, true, true).difference, -12500);
  s = omit(s, 5);
  assert.equal(L.review(s, true).difference, 0);
  const copy = add(s, "charge", "150.00", " FU-EL. ");
  issue("duplicate", () => L.review(copy, true));
  const replaced = L.edit(copy, 8, { role: "charge", label: "Handling", amount: "150" });
  assert.equal(L.review(replaced, true).difference, -15000);
  assert.equal(omit(replaced, 8).rows.length, 8);
  assert.equal(L.review(omit(replaced, 8), true).difference, 0);
  issue("changed", () => omit(s, 100));
});

test("zero, missing, negative net and a deposit larger than the price stay distinct", () => {
  let s = L.start();
  issue("noPrices", () => L.review(s, true));
  s = add(s, "credit", "100.25", "Refund");
  let x = L.review(s, true);
  assert.equal(x.sum, -10025);
  assert.equal(x.total, null);
  assert.equal(x.deposit, null);
  assert.equal(x.difference, null);
  issue("choose", () => L.use(s, x, ["total"]));
  s = add(s, "total", "0");
  s = add(s, "deposit", "0");
  x = L.review(s, true);
  assert.equal(x.total, 0);
  assert.equal(x.deposit, 0);
  assert.equal(x.difference, 10025);
  assert.deepEqual(L.use(s, x, ["total", "deposit"]), { total: "0.00", deposit: "0.00" });
  assert.match(L.question(x), /\$0\.00/);
  s = L.edit(s, 2, { role: "deposit", amount: "120" });
  assert.equal(L.review(s, true).depositAbove, true);
  s = omit(s, 0);
  x = L.review(s, true);
  assert.equal(x.sum, null);
  assert.equal(x.difference, null);
  assert.equal(x.total, 0);
  assert.match(L.question(x), /itemized/);
});

test("sensitive fields, long input and malformed copies do not become line labels", () => {
  for (const s of ["Door code: 2314", "Access pin:\n2121", "Código de la puerta: 4423"]) {
    const raw = `Parking: $75\n${s}`;
    const parsed = Amounts.scan(raw);
    assert.equal(parsed.issue, "private", s);
    assert.doesNotMatch(JSON.stringify(parsed), /2314|2121|4423/u);
  }
  for (const raw of [
    "<img src=x onerror=alert(1)> Fuel",
    "123 Example Street",
    "Call 206-555-0198",
    "Account: 12345",
    "puerta código 4567",
    "a@b.example",
    "https://example.com",
    "Card 4242 4242 4242 4242",
    "Parking\u200b",
    "Call 555-2345",
    "Gate pin 4321",
  ]) {
    issue("label", () => L.entry({ role: "charge", label: raw, amount: "10" }));
    assert.ok(!JSON.stringify(Amounts.scan(`${raw}: $150`)).includes(raw), raw);
  }
  for (const s of [
    "Total: CAD $500",
    "Fuel €125",
    "Pesos mexicanos\nTotal: $500",
    "$10 AUD",
    "C$125",
    "Total: NZD 200",
  ])
    assert.equal(Amounts.scan(s).issue, "currency", s);
  assert.equal(Amounts.scan("😀".repeat(50001)).issue, "tooLong");
  assert.equal(Amounts.scan(`${"X".repeat(301)} $450`).issue, "longRow");
  assert.equal(Amounts.scan("a\n".repeat(5001)).issue, "tooLong");
  assert.equal(Amounts.scan("Wing\nUnit $50\n").rows[0].role, "open");
  assert.equal(Amounts.scan("4,850 lb\n30 boxes\nUSDOT 8888888").rows.length, 0);
});

test("near the row limit, never truncate or use floating point for the difference", () => {
  const body = Array(500).fill("Moving service: $9,999,999.99").join("\n");
  const s = fresh(`${body}\nTotal: $0\nDeposit: $0`);
  assert.equal(s.rows.length, 502);
  assert.equal(L.inspect(s).duplicate.length, 500);
  const result = L.review(s, true, true);
  assert.equal(result.sum, 499999999500);
  assert.equal(result.difference, -499999999500);
  assert.equal(Amounts.scan(`${body}\nFuel: $1`).issue, "tooMany");
  assert.equal(Amounts.scan(`Fuel: $1\n${body}\nTotal: $0`).rows.length, 0);
  issue("tooMany", () => add(s, "charge", "1", "Handling"));
  const revised = add(omit(s, 499), "credit", "9,999,999.99", "Refund");
  assert.equal(L.review(revised, true, true).sum, 498 * 999999999);
});
