import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as I from "../src/identity.mjs";
import * as Listed from "../src/listed.mjs";
import { content } from "../src/ui.mjs";
import * as Verify from "../src/verify.mjs";

const { source, cases, checks } = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/utc-permits.json", import.meta.url)),
);
const raw = ({ end, edits }) => edits.reduce((s, [a, b]) => s.replaceAll(a, b), source + end);
const sample = (title) => raw(cases.find((x) => x.title === title));
const privateText =
  /Marker|555|Río|Brisa|Main Contact|Sample WA|900123456|41234|9807643|example\.invalid|CC003456/;
const at = (key, i) => I.words[key][i];
test("B2301–2309, B2325, B2328 · 49 hand-selected agency blocks with no field candidates", () => {
  assert.equal(cases.length, 49);
  for (const entry of cases) {
    const input = raw(entry);
    const selected = I.selectListing("wa", input);
    const multiple = selected?.multiple;
    assert.equal(I.readListing("wa", input), null);
    assert.equal(Listed.read("washington", input), null);
    assert.deepEqual(Listed.select("washington", input), selected);
    const rows = multiple?.rows.map((r) => `${r.permit}/${r.status}`) ?? null;
    assert.deepEqual(rows, entry.expected, entry.title);
    if (multiple) {
      assert.equal(multiple.accountInactive, entry.accountInactive);
      for (const row of multiple.rows) assert.equal(row.temporary, row.permit.startsWith("THG"));
      assert.deepEqual(Object.keys(multiple).sort(), ["accountInactive", "rows"]);
      assert.doesNotMatch(JSON.stringify(selected), privateText);
      for (const suffix of [`\n${input}`, "\u2060", "\u2028", "x".repeat(16_385)])
        assert.equal(I.selectListing("wa", input + suffix), null);
      for (const version of [input.replaceAll("|", "\t"), input.replaceAll("\n", "\r\n")])
        assert.deepEqual(I.selectListing("wa", version), selected);
    } else assert.equal(selected, null);
    for (const route of ["unknown", "otherState", "interstate"])
      assert.equal(Listed.select(route, input), null);
  }
});

test("B2310–2316, B2330 · the paperwork can point to a canceled or ambiguous row, never an approved option", () => {
  assert.equal(checks.length, 33);
  for (const { title, input, note, indices } of checks) {
    const { multiple } = I.selectListing("wa", sample(title));
    assert.deepEqual(I.comparePermits(multiple, input), { note, indices });
    for (const [i, lang] of ["en", "es"].entries()) {
      const html = content(Verify.permitRows(multiple, input, lang));
      assert.doesNotMatch(html, privateText);
      assert.doesNotMatch(html, /<(button|input|a|select|textarea)\b|data-act|mailto:|tel:|href=/);
      for (const key of ["severalIntro", "severalHeading", note, "severalAsk"])
        assert.ok(html.includes(at(key, i)), key);
      const cells = [...html.matchAll(/<li>([\s\S]*?)<\/li>/g)].map((x) => x[1]);
      assert.equal(cells.length, multiple.rows.length);
      for (const [j, row] of multiple.rows.entries()) {
        assert.ok(cells[j].includes(row.permit));
        assert.ok(cells[j].includes(at(row.status, i)));
        assert.ok(cells[j].includes(at(row.temporary ? "temporary" : "permanent", i)));
        assert.equal(cells[j].includes(at("writtenMark", i)), indices.includes(j));
      }
      assert.equal(html.includes(at("inactiveAccount", i)), multiple.accountInactive);
      assert.equal(
        html.includes(at("needTerm", i)),
        multiple.rows.some((r) => r.temporary),
      );
    }
  }
});

test("B2317–2320, B2326 · an independently typed row and a previous denial remain separate", () => {
  let d = I.blank();
  for (const [key, value] of Object.entries({
    route: "wa",
    role: "carrier",
    row: "207|Household Goods Carriers|Active||HG008888|Permanent",
    offerNumber: "CC000719",
    registryName: "Manual",
    source: true,
    response: "denied",
  }))
    d = I.change(d, key, value);
  d = I.paste(d, sample("prefix"));
  assert.equal(I.useListing(d, true), d);
  assert.ok(d.pasted && !d.listing && !d.source && d.prior);
  for (const key of I.detailFields) assert.equal(I.fromListing(d, key), "");
  assert.equal(I.comparePermits(d.multiple, d.offerNumber).note, "severalRestricted");
  for (const [key, value] of Object.entries({
    offerNumber: "HG000719",
    registryNumber: "HG000719",
    source: true,
    authority: "carrierActive",
    response: "confirmed",
  }))
    d = I.change(d, key, value);
  assert.equal(I.comparePermits(d.multiple, d.offerNumber).note, "severalFound");
  assert.equal(I.report(d).row.permit, "HG008888");
  assert.equal(d.registryName, "Manual");
  const original = Verify.sheet(d, "es", 1);
  const english = Verify.advance(original.verify, "verifyLanguage");
  for (const [i, sheet] of [english, original].entries()) {
    const fields = content(sheet.body);
    assert.ok(fields.includes(at("several", i)));
    assert.doesNotMatch(fields, /name="useListing"/);
    for (const step of [2, 3]) {
      const screen = content(Verify.sheet(d, sheet.verify.lang, step).body);
      assert.ok(screen.includes(at("severalPending", i)));
      assert.ok(screen.includes(at("prior", i)));
      assert.doesNotMatch(screen, /CC000719|HG000719|Marker|206-555/);
    }
  }
  for (const changed of [
    I.removeListing(d),
    I.change(d, "role", "broker"),
    I.change(d, "route", "us"),
    I.paste(d, "bad"),
    I.paste(d, `${source}207|Household Goods Carriers|Active||HG000719|Permanent`),
  ]) {
    assert.equal(changed.multiple, null);
    assert.ok(!changed.source && changed.prior);
    assert.doesNotMatch(JSON.stringify(changed), /CC000719/);
  }
});

test("B2321–2324 · the carrier cannot borrow the seller's paperwork", () => {
  const terms = {
    vendor: "Example One",
    role: "broker",
    carrier: "Example Two",
    identifier: "HG000719",
  };
  const entry = { route: "washington", terms, subject: "carrier" };
  const listing = Listed.select(entry.route, sample("prefix"));
  const fields = {};
  const check = () => I.comparePermits(listing.multiple, Listed.paperNumber(entry, fields)).note;
  assert.equal(check(), "severalPaper");
  fields.carrierPaper = "CC000719";
  assert.equal(check(), "severalRestricted");
  entry.subject = "company";
  assert.equal(check(), "severalFound");
  entry.subject = "carrier";
  for (const reference of ["HG000719", "THG000719", "HG719", "CC000719", ""]) {
    fields.carrierPaper = reference;
    const stop = Listed.assess(entry, listing.record, fields, true);
    assert.equal(stop.stop, "unreadable");
    assert.deepEqual(stop.values, {});
  }
  terms.role = "carrier";
  terms.carrier = terms.vendor;
  assert.equal(check(), "severalFound");
});
