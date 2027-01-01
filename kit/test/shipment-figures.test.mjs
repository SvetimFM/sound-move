import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as Locked from "../src/locked.mjs";
import * as M from "../src/measure.mjs";
import * as V from "../src/proof.mjs";
import { apply, dataFor, guide, reopen, show } from "./helpers.mjs";

const fixtures = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/shipment-figures.json", import.meta.url), "utf8"),
);
const read = ({ volume, weight }) =>
  M.read(
    new Map([
      ["volumeCuFt", volume],
      ["weightLb", weight],
    ]),
  );

test("all unit pairs, including no stated basis and two very different bases", () => {
  const cases = new Set();
  for (const row of fixtures.comparisons) {
    const measurements = [];
    for (const entryId of ["offer", "request"]) {
      const value = read(row[entryId]);
      if (value) measurements.push({ entryId, ...value });
    }
    const offer = { id: "offer", kind: "agreed", occurredAt: "2026-08-10T10:00:00Z" };
    const request = { id: "request", offerId: offer.id, occurredAt: "2026-08-19T10:00:00Z" };
    const book = { offers: [offer], worksheets: { measurements } };
    const original = structuredClone(book);
    const result = M.comparison(book, request);
    assert.equal(result.change, row.change, row.id);
    assert.equal(result.missing, row.gap, row.id);
    assert.equal(Boolean(result.gap), row.gap !== "none", row.id);
    assert.equal(Boolean(result.question), row.gap !== "none", row.id);
    assert.ok(!result.question || result.text.includes(result.question), row.id);
    assert.equal(result.note, null);
    if (row.change !== null)
      assert.ok(
        result.text.some((t) => t.includes(row.change)),
        row.id,
      );
    if (row.gap === "differentUnits") assert.match(result.gap, /units differ/);
    if (row.gap.endsWith("Weight"))
      assert.ok(result.gap.includes("volume alone") && result.question.includes("pounds"));
    if (row.gap.endsWith("Volume"))
      assert.ok(result.gap.includes("weight alone") && result.question.includes("cubic feet"));
    if (row.gap.startsWith("request")) assert.match(result.question, /request/);
    if (row.gap.startsWith("offer")) assert.match(result.question, /offer/);
    const keys = ["offer", "request"].map(
      (key) => (row[key].volume ? 1 : 0) + (row[key].weight ? 2 : 0),
    );
    cases.add(keys.join(","));
    assert.deepEqual(book, original);
  }
  assert.equal(cases.size, 16);
});
test("manual figures must be ordinary positive quantities in range, through hundredths", () => {
  for (const raw of fixtures.invalidBoth) {
    assert.throws(() => read({ volume: raw, weight: "10" }), undefined, raw);
    assert.throws(() => read({ weight: raw, volume: "10" }), undefined, raw);
  }
  for (const raw of fixtures.invalidVolume) {
    assert.throws(() => read({ volume: raw }), undefined, raw);
    assert.equal(read({ weight: raw }).weightLb, Number(raw.replaceAll(",", "")));
  }
  assert.equal(read({ volume: " ", weight: "" }), null);
});

const incident = (b) => E.issues(b).find((row) => row.kind === "extra");
const reference = (b) => incident(b).source.offerId;
const statement = (b) => M.comparison(b, incident(b).source);
const submit = (b, form, input) => E.update(b, (n) => form.apply(n, dataFor(input)));
const protectedCopy = async (b) => {
  const pass = "Rehearsal without real household data 2026";
  const copy = await Locked.protect(b, pass, pass);
  return Locked.unlock(Locked.inspect(copy), pass);
};
test("the missing unit, next question and limited history appear where the household checks the money", () => {
  const start = guide();
  const book = apply(
    start,
    "measurement",
    { volumeCuFt: "1240", weightLb: "4000.29" },
    reference(start),
  );
  const record = incident(book);
  const view = show(book, "money");
  const draft = E.draft(book, record);
  assert.match(view, /\+460 ft³/);
  assert.match(view, /No pounds recorded here for the request/);
  assert.match(view, /difference covers volume alone/);
  assert.match(view, /original paperwork/);
  assert.match(view, /no saved history/);
  assert.match(view, /data-act="checkPrice"/);
  assert.ok(!view.match(/data-act="checkPrice"[^>]*data-id="[^"]+"/));
  assert.match(draft.text, /weight in pounds for the request/);
  assert.match(draft.text, /original list/);
  assert.doesNotMatch(draft.text, /Oak table|321\.00|Deposit|Mugs|Extra service|room 71/);
  assert.match(draft.text, /\$2,400\.00/);
  assert.equal(statement(book).missing, "requestWeight");
  assert.equal(E.balance(book).extras, E.balance(start).extras);
});
test("withdrawing both figures requires an affirmative choice even with every field empty", async () => {
  const start = guide();
  const id = incident(start).id;
  const form = V.edit(start, id);
  const before = structuredClone(start);
  for (const input of [
    {},
    { volumeCuFt: "", weightLb: " " },
    { clearFigures: "off" },
    { clearFigures: true, volumeCuFt: "12" },
  ]) {
    assert.throws(() => submit(start, form, input), /confirm|clear both/i);
    assert.deepEqual(start, before);
  }
  const result = submit(start, form, { clearFigures: true });
  assert.equal(statement(result).reported, null);
  assert.equal(statement(result).missing, "requestMissing");
  assert.equal(statement(result).change, null);
  assert.equal(statement(result).original.volumeCuFt, 1240);
  assert.deepEqual(result.entries, start.entries);
  assert.deepEqual(result.offers, start.offers);
  assert.deepEqual(E.balance(result), E.balance(start));
  assert.throws(() => submit(result, form, { volumeCuFt: "1700" }), /changed/);
  assert.deepEqual(reopen(result), result);
  const safe = await protectedCopy(result);
  assert.deepEqual(safe, result);
  assert.doesNotMatch(E.draft(safe, incident(safe)).text, /1,700 ft³/);
  assert.match(E.draft(safe, incident(safe)).text, /shipment figures and units behind/);
  const restored = apply(safe, "measurement", { weightLb: "0.29" }, id);
  assert.equal(statement(restored).missing, "differentUnits");
  assert.equal(statement(restored).reported.weightLb, 0.29);
  assert.equal(statement(restored).change, null);
});
test("a corrected reference follows the exact offer and leaves every receipt where it was", async () => {
  const b = guide();
  const id = incident(b).id;
  const other = b.offers.find((o) => o.id !== reference(b));
  const twin = apply(b, "measurement", { volumeCuFt: "999.99", weightLb: "112" }, other.id);
  const edit = V.edit(twin, id);
  const input = { volumeCuFt: "1700", offerId: other.id };
  assert.throws(() => submit(twin, edit, input), /checked the paperwork/);
  const yes = { ...input, changeReference: true };
  const changed = submit(twin, edit, yes);
  assert.equal(reference(changed), other.id);
  assert.equal(statement(changed).change, "+700.01 ft³");
  assert.equal(statement(changed).missing, "requestWeight");
  assert.equal(changed.selected, twin.selected);
  assert.deepEqual(
    changed.entries.filter((e) => e.kind !== "extra_requested"),
    twin.entries.filter((e) => e.kind !== "extra_requested"),
  );
  assert.deepEqual(changed.worksheets.measurements, twin.worksheets.measurements);
  assert.equal(E.balance(changed).extras, E.balance(twin).extras);
  assert.deepEqual(await protectedCopy(changed), changed);
  assert.deepEqual(reopen(changed), changed);
  assert.throws(() => submit(changed, edit, yes), /changed/);
  assert.throws(() => submit(twin, edit, { ...yes, offerId: "not-an-offer" }), /changed/);
  const detached = apply(changed, "measurement", { ...yes, offerId: "" }, id);
  assert.equal(reference(detached), null);
  assert.equal(statement(detached).original, null);
  assert.match(statement(detached).note, /no linked offer/);
  assert.doesNotMatch(
    E.draft(detached, incident(detached)).text,
    /1,240|999\.99|4,850|Sample broker/,
  );
});
test("another file, withdrawn offer or intervening correction cannot silently accept an earlier edit", () => {
  const book = guide();
  const id = incident(book).id;
  const form = V.edit(book, id);
  const initial = structuredClone(book);
  const field = { volumeCuFt: "1650" };
  const intervening = apply(book, "measurement", { volumeCuFt: "1800" }, id);
  const gone = E.update(book, (n) => E.forget(n, "offers", reference(book)));
  for (const other of [reopen(book), structuredClone(book), intervening, gone]) {
    const before = structuredClone(other);
    assert.throws(() => submit(other, form, field), /changed/);
    assert.deepEqual(other, before);
  }
  const first = E.update(book, () => {});
  assert.equal(statement(submit(first, form, field)).reported.volumeCuFt, 1650);
  assert.deepEqual(book, initial);
});
