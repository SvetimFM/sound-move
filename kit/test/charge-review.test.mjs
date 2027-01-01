import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-charges.mjs";
import * as Check from "../src/linecheck.mjs";
import * as Amounts from "../src/pricerows.mjs";
import * as Reading from "../src/reading.mjs";

test("B1568–1569 • English and Spanish prices, cautions and practice labels agree with the iPhone", () => {
  assert.equal(readFileSync(destination, "utf8"), source());
});
const vectors = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/charge-review.json", import.meta.url)),
);

test("B1544–1554 • written limits, refunds and conditional prices are questions, never prices to add", () => {
  const failures = [];
  for (const label of vectors.questions) {
    const rows = Amounts.scan(`${label}: $150.00`).rows;
    if (
      !rows.length ||
      rows.some((row) => row.value !== null || !["open", "omit"].includes(row.role))
    )
      failures.push(label);
    try {
      Check.entry({ role: "charge", label, amount: "150" });
      failures.push(`manual: ${label}`);
    } catch (error) {
      assert.ok(["label", "separateLabel", "credit"].includes(error.message));
    }
  }
  assert.deepEqual(failures, []);
});
test("B1541–1576 • compare the same written prices, omissions, signs, references and differences on iPhone and in the guide", () => {
  assert.ok(vectors.cases.length >= 47);
  for (const c of vectors.cases) {
    const scan = Amounts.scan(c.text);
    assert.equal(scan.issue, c.issue ?? null, c.text);
    assert.equal(scan.omitted, c.ignored, c.text);
    assert.deepEqual(
      scan.rows.map(({ role, value, label, source }) => ({
        number: source.number,
        role,
        ...(value !== null ? { cents: value } : {}),
        ...(label ? { label } : {}),
        note: source.note,
        shown: !!source.excerpt,
      })),
      c.lines,
      c.text,
    );
    if (c.issue) {
      assert.throws(() => Check.start(scan));
      continue;
    }
    const sheet = Check.start(scan);
    const compare = () => Check.review(sheet, true, true);
    if (!c.comparison) assert.throws(compare);
    else assert.deepEqual(compare(), c.comparison);
  }
});

test("B1545 • short apartment and suite numbers stay out of the price review", () => {
  for (const label of [
    "Apt 9",
    "Delivery apt. 2",
    "Mudanza apto. 7",
    "Delivery suite 3",
    "Traslado piso 8",
    "Unit ４",
    "Shuttle Apt 2",
    "Delivery 32 Via Corte",
  ]) {
    assert.throws(() => Check.entry({ role: "charge", label, amount: "25" }));
    const sheet = Check.start(Amounts.scan(`${label} $25\nTotal $25`));
    assert.equal(sheet.rows[0].origin.note, "hidden", label);
    assert.equal(sheet.rows[0].origin.excerpt, null, label);
    assert.ok(!JSON.stringify(sheet).includes(label));
  }
});

test("B1582–1595 • distinguish a complete previous hourly price from terms that qualify the line below or above", () => {
  const failures = [];
  for (const sample of vectors.boundaries) {
    const index = sample.text.split("\n").indexOf(sample.row);
    const scan = Amounts.scan(sample.text);
    const hit = scan.rows.find((r) => r.source.number === index + 1);
    const role = sample.field === "line" ? "charge" : sample.field;
    const label = sample.text.replaceAll("\n", " / ");
    if (
      !hit ||
      (sample.expected ? hit.role !== role || hit.value !== sample.value : hit.value != null)
    )
      failures.push(label);
    if (role === "charge") continue;
    const terms = Reading.read(sample.text).terms;
    if ((terms[role]?.amountCents ?? null) !== (sample.expected ? sample.value : null))
      failures.push(`offer ${label}`);
  }
  assert.deepEqual(failures, []);
});
test("B1590 • a repeated amount with a unit cannot silently settle the earlier flat price", () => {
  for (const [heading, field] of [
    ["Total", "total"],
    ["Deposit", "deposit"],
  ]) {
    for (const qualifier of ["por hora", "por cada persona", "per pound", "sujeto a cambios"]) {
      const text = `${heading}: $130\nPacking: $80\n${heading}: $130\n${qualifier}`;
      const proposal = Reading.read(text);
      assert.equal(proposal.terms[field], null);
      assert.ok(proposal.unresolved.includes(field));
      assert.ok(Amounts.scan(text).blocked.includes(field));
    }
  }
});
