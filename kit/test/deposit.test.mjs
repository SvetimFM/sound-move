import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Copy from "../make-deposit-words.mjs";
import * as D from "../src/deposit.mjs";
import * as Words from "../src/depositwords.mjs";
import * as E from "../src/engine.mjs";

const suite = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/deposit-review.json", import.meta.url), "utf8"),
);
const input = (scenario) => {
  const sheet = { ...D.start(), ...scenario.input };
  if (scenario.input.lines)
    sheet.lines = scenario.input.lines.map(([kind, value]) => ({ kind, value }));
  return sheet;
};

test("one bilingual request and contact library, including Seattle language access", () => {
  assert.equal(readFileSync(Copy.destination, "utf8"), Copy.source());
  assert.deepEqual(Object.keys(Words.contacts), ["seattleHelp", "localHelp", "waHelp"]);
  assert.equal(Words.contacts.seattleHelp[0], "206-684-5700");
  assert.equal(Words.contacts.localHelp[0], "206-443-9603");
  assert.equal(Words.contacts.waHelp[0], "206-694-6767");
  for (const url of Object.values(Words.links)) {
    const link = new URL(url);
    assert.ok(
      ["app.leg.wa.gov", "www.seattle.gov", "kcdrc.org", "www.solid-ground.org"].includes(
        link.hostname,
      ),
    );
    assert.equal(link.protocol, "https:");
    assert.ok(!link.hash);
  }
  for (const [name, pair] of Object.entries(Words.words)) {
    assert.equal(pair.length, 2);
    for (const phrase of pair) assert.ok(phrase.trim() && !/[<>\p{Cc}\p{Cf}]/u.test(phrase));
    if (name !== "seattle") assert.notEqual(pair[0], pair[1], name);
  }
  for (const lang of ["en", "es"]) {
    const time = D.text("waTime", lang);
    assert.match(time, /30 (days|días)/);
    assert.match(time, /agreement ends and you vacate|termina el contrato y desocupas/);
    assert.match(time, /abandon/i);
    assert.match(D.text("waMail", lang), /first-class US mail|correo de primera clase/);
    assert.match(D.text("safe", lang), /unsafe|no es seguro/);
  }
});

test("integer cents with US grouping, a decimal comma and no silent coercion", () => {
  assert.ok(suite.money.length >= 60);
  for (const { text, amount } of suite.money) {
    assert.equal(D.cents(text), amount, text);
    assert.equal(D.cents(text, true), amount === 0 ? null : amount, text);
  }
  for (const value of [
    true,
    false,
    null,
    undefined,
    35,
    ["1800"],
    {},
    Number.NaN,
    Number.POSITIVE_INFINITY,
    "9".repeat(10000),
  ])
    assert.equal(D.cents(value), null);
});

test("independent renter examples keep the deposit, statement and actual money separate", () => {
  assert.ok(suite.valid.length >= 20);
  for (const row of suite.valid) {
    const sheet = input(row);
    const before = structuredClone(sheet);
    const { report, errors, repeated } = D.analyze(sheet);
    assert.deepEqual(errors, [], row.title);
    assert.deepEqual(repeated, row.repeat, row.title);
    assert.deepEqual(report.amounts, row.amounts, row.title);
    assert.deepEqual(report.differences, row.differences, row.title);
    const all = Object.values(report)
      .flat()
      .filter((n) => typeof n === "string");
    for (const key of row.yes) assert.ok(all.includes(key), `${row.title}: missing ${key}`);
    for (const key of row.no) assert.ok(!all.includes(key), `${row.title}: unexpected ${key}`);
    for (const lang of ["en", "es"]) {
      const draft = D.request(sheet, lang);
      assert.ok(draft);
      assert.doesNotMatch(
        draft,
        /\d|[$]|https?:|@|court|admit|I owe|acepto|tribunal|me comprometo/i,
      );
      assert.ok(draft.includes(D.text("letterEnd", lang)));
      for (const key of report.questions) assert.ok(draft.includes(D.text(key, lang)));
      for (const key of [
        ...report.notes,
        ...report.guidance,
        ...report.contacts,
        ...report.sources,
      ])
        assert.ok(!draft.includes(D.text(key, lang)));
      for (const flag of [1, "true", undefined, false, {}])
        assert.equal(D.request(sheet, lang, flag), draft);
      const withAmounts = D.request(sheet, lang, true);
      assert.equal(withAmounts.includes("$"), row.amounts.length > 0);
      for (const entry of row.amounts) assert.ok(withAmounts.includes(E.dollars(entry.cents)));
    }
    assert.deepEqual(sheet, before);
  }
});

test("never offer arithmetic or a request from incomplete or invalid fields", () => {
  assert.ok(suite.invalid.length >= 18);
  for (const row of suite.invalid) {
    const sheet = input(row);
    const { report, errors } = D.analyze(sheet);
    assert.equal(report, null, row.title);
    assert.deepEqual(
      errors.map((x) => x.field),
      row.errors,
      row.title,
    );
    assert.ok(errors.every((x) => Object.hasOwn(Words.words, x.message)));
    assert.equal(D.request(sheet, "es", true), null, row.title);
  }
  const marker = "FICTIONAL_PRIVATE_827_ADR";
  const sheet = {
    ...D.start(),
    kind: "refundable",
    paid: marker,
    statement: "breakdown",
    lines: [{ kind: "carpet", value: marker }],
    complete: true,
  };
  assert.ok(!JSON.stringify(D.analyze(sheet)).includes(marker));
  for (const kind of ["different", "alternative", "unsure"]) {
    sheet.kind = kind;
    assert.ok(!D.request(sheet, "en", true).includes(marker));
    assert.ok(!JSON.stringify(D.analyze(sheet)).includes(marker));
  }
});

test("English and Spanish cover the same scope across 1,200 answer sets", () => {
  let count = 0;
  for (const place of Words.lists.places)
    for (const kind of Words.lists.kinds)
      for (const statement of Words.lists.statements)
        for (const returned of Words.lists.returns)
          for (const reason of ["damage", "carpet", "staff", "utility", "rent"]) {
            const sheet = {
              ...D.start(),
              place,
              kind,
              statement,
              returned,
              paid: "300.25",
              amount: "100.25",
              written: "100.25",
              lines: [{ kind: reason, value: "200.00" }],
              complete: true,
            };
            const { report } = D.analyze(sheet);
            const state = place !== "elsewhere",
              deposit = kind === "refundable",
              listed = deposit && statement === "breakdown";
            assert.equal(report.guidance.includes("waTime"), state && deposit);
            assert.equal(report.guidance.includes("waFee"), state && kind === "alternative");
            assert.equal(report.contacts.includes("seattleHelp"), place === "seattle");
            assert.equal(
              report.contacts.includes("localHelp"),
              place === "seattle" || place === "county",
            );
            assert.equal(report.contacts.includes("waHelp"), state);
            assert.equal(
              report.guidance.includes("waDamage"),
              state && listed && ["damage", "carpet", "staff"].includes(reason),
            );
            assert.equal(
              report.guidance.includes("waOther"),
              state && listed && ["utility", "rent"].includes(reason),
            );
            assert.equal(report.questions.includes("askCarpet"), listed && reason === "carpet");
            assert.equal(report.questions.includes("askStaff"), listed && reason === "staff");
            assert.equal(report.questions.includes("askRent"), listed && reason === "rent");
            assert.equal(
              report.amounts.some((x) => x.key === "refundReceived"),
              deposit && returned !== "unknownReturn",
            );
            assert.equal(
              report.amounts.some((x) => x.key === "remains"),
              deposit && ["clearPaper", "breakdown"].includes(statement),
            );
            assert.equal(report.amounts.length === 0, !deposit);
            for (const lang of ["en", "es"]) {
              const letter = D.request(sheet, lang);
              assert.ok(letter && !letter.includes("$"));
              assert.ok(report.questions.length > 0);
              assert.ok(report.questions.every((word) => letter.includes(D.text(word, lang))));
            }
            count++;
          }
  assert.equal(count, 1200);
});

test("a change to one cent can change just one question or both questions", () => {
  const sheet = input(suite.valid[0]);
  for (let withheld = 0; withheld < 6000; withheld += 31) {
    const usd = (n) => (n / 100).toFixed(2);
    const paid = 2500,
      written = 1200,
      received = 1300;
    sheet.paid = usd(paid);
    sheet.written = usd(written);
    sheet.amount = usd(received);
    sheet.lines = [{ kind: "utility", value: usd(withheld) }];
    sheet.statement = withheld ? "breakdown" : "clearPaper";
    const { report } = D.analyze(sheet);
    const remain = report.amounts.find((x) => x.key === "remains");
    assert.equal(remain?.cents, withheld > paid ? undefined : paid - withheld);
    assert.equal(report.notes.includes("over"), withheld > paid);
    const gap = report.differences.find((x) => x.key === "compareWritten");
    assert.equal(gap?.cents, withheld > paid ? undefined : Math.abs(paid - withheld - written));
    assert.deepEqual(report.differences.at(-1), {
      key: "compareReceived",
      detail: "gotMore",
      cents: 100,
    });
    assert.equal(
      report.differences.some((x) => x.key === "compareDirect"),
      false,
    );
  }
});
