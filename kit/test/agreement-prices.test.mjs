import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Agreement from "../src/agreement.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as Opener from "../src/opener.mjs";
import * as Paperwork from "../src/paperwork.mjs";
import * as A from "../src/pricerows.mjs";
import * as R from "../src/reading.mjs";
import * as U from "../src/ui.mjs";

const cases = ["agreement-prices", "price-context"].map((name) =>
  JSON.parse(readFileSync(new URL(`../../schemas/vectors/${name}.json`, import.meta.url))),
);
const main = "Company: Example Movers\nTotal: $4,850\nDeposit: $200";

test("apply the same contrary evidence to the phone and offline agreement readers in both orders", () => {
  assert.ok(cases.flatMap((c) => Object.values(c).flat()).length >= 327);
  for (const [key, lines] of cases.flatMap((c) => Object.entries(c))) {
    const total = ["total", "both"].includes(key) ? null : E.amount(485000);
    const deposit = ["deposit", "both"].includes(key) ? null : E.amount(20000);
    for (const line of lines) {
      for (const body of [
        [line, main],
        [main, line],
      ]) {
        const result = R.read(body.join("\n"));
        for (const [name, expected] of Object.entries({ total, deposit })) {
          assert.deepEqual(result.terms[name], expected, line);
          assert.equal(result.unresolved.includes(name), !expected, line);
          assert.equal(
            result.hints.some((h) => h.field === name && h.used),
            !!expected,
            line,
          );
        }
      }
    }
  }
});
test("a clear label including a repeated price retains its source. Another possible price never fills an unstated field", () => {
  for (const name of ["total", "deposit"]) {
    for (const label of Paperwork.labels[name]) {
      for (const amount of ["$0", "USD 0", "0 USD", "$4,850.00", "USD 4850", "4850 USD"]) {
        const value = amount.includes("4") ? 485000 : 0;
        const line = `${label}: ${amount}`;
        const source = `Company: Example Movers\r\n\r\n${line}\r\n${line}`;
        const result = R.read(source);
        assert.deepEqual(result.terms[name], E.amount(value), line);
        assert.equal(result.hints.find((h) => h.field === name).line, 3, line);
        assert.deepEqual(result.prices.blocked, [], line);
      }
    }
  }
  for (const line of [
    "New price $5200",
    "No deposit required",
    "Grand total $5,600",
    "Sin depósito",
    "Pago inicial $0",
  ]) {
    const result = R.read(line);
    assert.equal(result.terms.total, null);
    assert.equal(result.terms.deposit, null);
  }
});
test("show which part of a selection to inspect and keep raw text out of the conflict locators", () => {
  const source = `${main}\n\nRevised estimate $5,600.00 with a private annotation\nNo deposit required`;
  const read = R.read(source);
  assert.deepEqual(read.prices.questions, [
    { role: "total", lines: [2, 5] },
    { role: "deposit", lines: [3, 6] },
  ]);
  const view = U.content(Agreement.suggestions(read));
  assert.match(view, /Check the total on lines 2 and 5/);
  assert.match(view, /Check the deposit on lines 3 and 6/);
  assert.doesNotMatch(view, /private annotation/);
  assert.doesNotMatch(JSON.stringify(read.prices.questions), /annotation|5,600|4,850/);
  const currency = R.read(`${main}\nAll prices in Canadian dollars`);
  assert.match(U.content(Agreement.suggestions(currency)), /Check the currency/);
  const short = R.read(`${main}\nGate code 3019`);
  const conflict = R.read(`${main}\nGate code 3019\nPrecio nuevo $5500`);
  const privateNotice = U.content(Agreement.suggestions(conflict));
  assert.match(privateNotice, /Check the total on lines 2 and 5/);
  assert.match(privateNotice, /paste only the price lines/);
  assert.doesNotMatch(privateNotice, /3019/);
  assert.equal(short.terms.total.amountCents, 485000);
  assert.deepEqual(short.prices.rows, []);
  assert.doesNotMatch(U.content(F.sheet(F.fromText(E.blank(), "", short))), /3019/);
});
test("an invalid partial setup never enters a record. Use both stops only on a fresh choice", () => {
  const pair = { ...E.blank().profile, fromCity: "Seattle, WA → Kent, WA", pickupOn: "2028-02-29" };
  const draft = Opener.shortcut(pair);
  const choice = draft.firstStops;
  assert.equal(choice.selected, null);
  assert.equal(Opener.chosenBase(choice, null), null);
  assert.equal(Opener.chosenBase(choice, "previous"), null);
  const filled = Opener.chosenBase(choice, "pair");
  assert.equal(filled.profile.fromCity, "Seattle");
  assert.equal(filled.profile.toCity, "Kent");
  assert.equal(filled.profile.pickupOn, "2028-02-29");
  assert.equal(Opener.chosenBase(choice, "pair"), filled);
  assert.equal(E.route(Opener.chosenBase(choice, "open").profile).key, "unknown");
  assert.equal(Opener.shortcut(filled.profile).firstStops, null);
  for (const change of [
    { fromCity: "Gate code 3219" },
    { toState: "OR" },
    { pickupOn: "incomplete" },
    { toCity: "Boise" },
  ]) {
    const { firstStops: s } = Opener.shortcut({ ...pair, ...change });
    assert.equal(Opener.chosenBase(s, "pair"), null);
    assert.doesNotMatch(
      U.content(Opener.quickChoice(s)),
      /Use both cities|3219|Boise|incomplete|Kent/,
    );
    assert.doesNotMatch(JSON.stringify(Opener.chosenBase(s, "open")), /3219|Boise|incomplete|Kent/);
  }
});
test("separating a currency code and spelling a price in letters keep the original from prefill", () => {
  for (const extra of [
    "Your price is five thousand dollars",
    "Final price is to be confirmed",
    "To\u034ftal: $2970",
    "New estimate $4,600 or $5,100",
  ]) {
    assert.ok(A.scan(`${main}\n${extra}`).blocked.includes("total"), extra);
  }
  assert.deepEqual(A.scan(`${main}\nAll prices in C\u200BAD`).blocked, ["total", "deposit"]);
  assert.deepEqual(A.scan(`${main}\nA $450 rate`).blocked, ["total", "deposit"]);
  assert.deepEqual(A.scan(`${main}\nThe mover requests a $100 deposit`).blocked, ["deposit"]);
});
