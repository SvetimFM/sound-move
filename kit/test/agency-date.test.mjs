import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as I from "../src/identity.mjs";
import * as Listed from "../src/listed.mjs";
import { statements } from "../src/listing.mjs";

const vectors = (name) =>
  JSON.parse(readFileSync(new URL(`../../schemas/vectors/${name}.json`, import.meta.url)));
const { raw } = vectors("mover-listing");
const { examples } = vectors("federal-data-date");
const sameDay = new Date(2026, 11, 29, 12);
function start() {
  return I.change(I.change(I.blank(), "route", "us"), "role", "carrier");
}
const registry = {
  subject: "company",
  route: "interstate",
  terms: { role: "carrier", vendor: "Río Example Moving LLC", identifier: "USDOT 0007341" },
};
const fields = {
  registeredName: "",
  registration: "",
  phoneOffered: "2065550138",
  phoneListed: "",
  carrierPaper: "",
  permitLine: "",
};

test("B2333–2341, B2349 · the source day is a US calendar day in both languages", () => {
  assert.ok(examples.length >= 52);
  for (const { source, kind, en, es, note } of examples) {
    const block = raw.us.replace("The data is from 12/12/2026", source);
    const d = I.useListing(I.paste(start(), block), true);
    const listed = Listed.read("interstate", block);
    if (kind === "unreadable") {
      assert.equal(d.listing, null, source);
      assert.equal(listed, null, source);
      assert.ok(I.report(d).alerts.includes("noListing"), source);
      assert.equal(d.usingListing, false);
      continue;
    }
    const stamp = d.listing.stamp;
    assert.equal(stamp.kind, kind, source);
    assert.deepEqual(listed.stamp, stamp, source);
    assert.equal(Object.isFrozen(stamp), true);
    assert.deepEqual(I.dataDate(stamp, "en", sameDay), { label: en ?? null, note }, source);
    assert.deepEqual(I.dataDate(stamp, "es", sameDay), { label: es ?? null, note }, source);
    const bad = kind === "impossible";
    assert.equal(I.previewIssues(d).includes("dataInvalid"), bad, source);
    assert.equal(I.report(d).alerts.includes("dataInvalid"), bad, source);
    assert.equal(d.usingListing, !bad, source);
    assert.equal(I.fromListing(d, "registryNumber"), bad ? "" : "0007341", source);
    assert.equal(d.authority, "unknown");
    assert.equal(d.response, "waiting");
    assert.equal(d.source, false);
    const review = Listed.assess(registry, listed, fields, true);
    assert.equal(review.stop, bad ? "date" : null, source);
    assert.equal(Object.keys(review.values).length, bad ? 0 : 3, source);
  }
});
test("B2339, B2341 · local midnight changes only the advisory", () => {
  const { stamp } = I.readListing("us", raw.us.replace("12/12/2026", "12/29/2026"));
  const local = (day) => ({ getFullYear: () => 2026, getMonth: () => 11, getDate: () => day });
  // The same instant can be Dec 28 in Seattle and Dec 29 in Tokyo.
  assert.deepEqual(I.dataDate(stamp, "en", local(28)), {
    label: "December 29, 2026",
    note: "dataFuture",
  });
  assert.deepEqual(I.dataDate(stamp, "en", local(29)), {
    label: "December 29, 2026",
    note: "dataCurrent",
  });
  assert.deepEqual(I.dataDate(stamp, "es", new Date(2026, 11, 28, 23, 59, 59)), {
    label: "29 de diciembre de 2026",
    note: "dataFuture",
  });
  assert.deepEqual(I.dataDate(stamp, "es", new Date(2026, 11, 29)), {
    label: "29 de diciembre de 2026",
    note: "dataCurrent",
  });
});
test("B2338, B2346 · another role and a negative statement stay visible with an impossible date", () => {
  for (const [phrase, alert, stop] of [
    ["negativeText", "listingBlock", "restricted"],
    ["brokerText", "listingRole", "role"],
  ]) {
    const text = raw.us.replace(statements.carrierText, statements[phrase]);
    for (const [day, bad] of [
      ["12/12/2026", false],
      ["2/31/2025", true],
    ]) {
      const copy = text.replace("12/12/2026", day);
      const d = I.paste(start(), copy);
      assert.ok(I.report(d).alerts.includes(alert));
      assert.ok(I.previewIssues(d).includes(alert));
      assert.equal(I.previewIssues(d).includes("dataInvalid"), bad);
      assert.equal(I.report(d).alerts.includes("dataInvalid"), bad);
      assert.equal(
        Listed.assess(registry, Listed.read("interstate", copy), fields, true).stop,
        stop,
      );
      if (bad) {
        assert.equal(I.useListing(d, true), d);
        for (const f of ["registryNumber", "registryName", "registryPhone"])
          assert.equal(I.fromListing({ ...d, usingListing: true }, f), "");
      }
      const clean = I.paste(d, raw.us);
      assert.ok(I.report(clean).alerts.includes("prior"));
      assert.equal(clean.usingListing, false);
    }
  }
});
test("B2333, B2343, B2347–2348 · replacement, removal and route changes cannot carry a date into another review", () => {
  let d = I.useListing(I.paste(start(), raw.us), true);
  assert.equal(d.listing.stamp.kind, "dated");
  const partial = raw.us
    .replace("The data is from 12/12/2026\n", "")
    .replace("SAMPLE WA", "SAMPLE WA 3/4/2026");
  d = I.paste(d, partial);
  assert.equal(d.usingListing, false);
  assert.equal(d.listing.stamp.kind, "missing");
  d = I.removeListing(d);
  assert.equal(d.listing, null);
  d = I.change(I.useListing(I.paste(d, raw.us), true), "route", "wa");
  assert.equal(d.listing, null);
  assert.equal(d.pasted, false);
  assert.equal(I.dataDate(I.paste(d, raw.wa).listing.stamp, "en"), null);
  const several = I.paste(
    d,
    `${raw.wa}\n207|Household Goods Carriers|Canceled|9807643|CC000719|Permanent`,
  );
  assert.ok(several.multiple);
  assert.doesNotMatch(JSON.stringify(several), /stamp|12\/12|dataDay/);
  for (const text of [
    `${raw.us}\n${raw.us}`,
    raw.us + " ".repeat(16385),
    raw.us.replace("SAMPLE WA", "The data is from 12/12/2027"),
  ]) {
    const draft = I.paste(start(), text);
    assert.equal(draft.listing, null);
    assert.ok(I.report(draft).alerts.includes("noListing"));
  }
});
