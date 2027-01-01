import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as U from "../src/ui.mjs";
import { apply, guide, reopen, sheet, show } from "./helpers.mjs";

const same = {
  result: "matched",
  registeredName: "Sample broker",
  registration: "UTC 42",
  authority: "broker_active",
  phoneOffered: "+1 (206) 555-0115",
  phoneListed: "206.555.0115",
  callback: "confirmed",
};
const carrier = {
  ...same,
  registeredName: "Sample carrier",
  registration: "HG12345",
  carrierPaper: "HG-12345",
  authority: "carrier_active",
};

test("office denial, phone discrepancy and authority beat a copied name and permit at pickup and payment", () => {
  let b = guide();
  const id = b.selected;
  E.chosen(b).terms.identifier = b.checks[0].registration = "HG12346";
  b = apply(b, "check", { ...same, registration: "HG12346" }, id, "company");
  assert.match(E.authority(b, E.chosen(b), "company").gaps[0], /Ask UTC/);
  b = apply(
    b,
    "check",
    { ...carrier, phoneListed: "206 555 0116", callback: "denied", authority: "restricted" },
    id,
    "carrier",
  );
  assert.equal(E.handoff(b).concerns.length, 3);
  const check = E.authority(b, E.chosen(b), "carrier");
  assert.equal(check.current, false);
  assert.deepEqual(check.call, { phone: "different", authority: "restricted", callback: "denied" });
  const ref = E.serialize(b);
  assert.doesNotMatch(ref, /206[^a-zA-Z0-9]{0,3}555[^a-zA-Z0-9]{0,3}011[56]/);
  b.stage = "pickup";
  for (const page of ["movers", "truck", "money"]) {
    const text = show(b, page);
    for (const fragment of [
      "office you called disputed",
      "phone differs",
      "inactive or restricted",
    ])
      assert.ok(text.includes(fragment), page);
  }
  assert.match(E.priority(b).flags[0].detail, /disputed/);
  const stillOpen = apply(b, "check", carrier, id, "carrier");
  assert.equal(E.handoff(stillOpen).concerns.length, 3);
  assert.equal(E.authority(stillOpen, E.chosen(stillOpen), "carrier").current, false);
  const clean = apply(stillOpen, "check", { ...carrier, resolveConcerns: true }, id, "carrier");
  assert.equal(E.handoff(clean).concerns.length, 0);
  assert.equal(E.authority(clean, E.chosen(clean), "carrier").current, true);
  const opened = reopen(clean);
  for (const again of [
    opened,
    E.update(opened, (n) => {
      n.stage = "delivery";
    }),
  ]) {
    const carrier = E.authority(again, E.chosen(again), "carrier");
    assert.equal(carrier.current, false);
    assert.equal(carrier.fromFile, true);
    assert.match(carrier.label, /recheck/i);
  }
  assert.equal(E.handoff(opened).concerns.length, 3);
  const after = apply(opened, "check", { ...carrier, resolveConcerns: true }, id, "carrier");
  assert.equal(E.authority(after, E.chosen(after), "carrier").fromFile, false);
  assert.equal(E.authority(after, E.chosen(after), "company").fromFile, true);
  assert.doesNotMatch(E.serialize(after), /206[^a-zA-Z0-9]{0,3}555[^a-zA-Z0-9]{0,3}011[56]/);
});

test("a fresh v1 name match has gaps, and one role or an old call never clears the other", () => {
  const b = guide();
  delete b.worksheets;
  const now = new Date(b.checks[0].occurredAt);
  const seller = E.authority(b, E.chosen(b), "company", now);
  assert.ok(!seller.call && seller.gaps.some((x) => x.includes("independent")));
  b.profile.toState = "OR";
  E.chosen(b).terms.identifier = b.checks[0].registration = "MC 00042";
  const one = apply(b, "check", { ...same, registration: "MC 00042" }, b.selected, "company");
  const interstate = { ...carrier, registration: "USDOT 00093", carrierPaper: "US DOT 00093" };
  assert.equal(E.authority(one, E.chosen(one), "company").gaps.length, 0);
  assert.ok(E.handoff(one).concerns.length >= 1);
  const other = apply(
    one,
    "check",
    { ...interstate, authority: "broker_active" },
    b.selected,
    "carrier",
  );
  assert.match(E.handoff(other).concerns[0], /role/);
  const matched = apply(other, "check", interstate, b.selected, "carrier");
  assert.equal(E.handoff(matched).concerns.length, 2);
  const valid = apply(
    matched,
    "check",
    { ...interstate, resolveConcerns: true },
    b.selected,
    "carrier",
  );
  assert.deepEqual(E.handoff(valid), { concerns: [], gaps: [] });
  assert.ok(
    E.handoff(valid, E.chosen(valid), new Date(Date.now() + 31 * 86400000)).gaps.length >= 2,
  );
  valid.profile.toState = "WA";
  assert.ok(E.handoff(valid).gaps.length >= 2);
});

test("numbers are ephemeral and unclear formats prompt a correction", () => {
  for (const phone of ["+1 2065550115", "(206) 555-0115", "1.206.555.0115"])
    assert.equal(E.comparePhone(phone, "2065550115"), "same");
  for (const phone of ["2065550115 ext.2", "+2065550115", "123", "555 0115", "2065550115\n#"])
    assert.equal(E.comparePhone(phone, "2065550115"), "unknown");
  const b = guide();
  assert.throws(
    () => apply(b, "check", { ...same, phoneListed: "" }, b.selected, "company"),
    /both full US numbers/,
  );
});

test("only a household goods permit line can suggest a status", () => {
  const active = "207\tHousehold Goods Carriers\tActive\t1234\tHG12345\tPermanent";
  const canceled = "207 Household Goods Carriers Canceled THG999 Temporary";
  assert.equal(E.permitRow(active).authority, "carrier_active");
  assert.equal(E.permitRow(canceled).authority, "restricted");
  assert.equal(E.permitRow(canceled).temporary, true);
  for (const s of [
    "Account: Active",
    `${active}\n${canceled}`,
    active.replace("207", "202"),
    active.replace("Active", "Pending"),
    `Active ${active}`,
  ])
    assert.equal(E.permitRow(s), null);
  const b = guide(),
    id = b.selected,
    form = sheet("check", b, id, "carrier");
  assert.ok(form.includes(E.LINKS.waDirectory.replace("&", "&amp;")));
  assert.throws(
    () => apply(b, "check", { ...carrier, permitLine: canceled }, id, "carrier"),
    /don’t agree/,
  );
  const saved = apply(b, "check", { ...carrier, permitLine: active }, id, "carrier");
  assert.ok(!E.serialize(saved).includes("Permanent"));
});

test("a person at the truck can get route-conditional phone help or keep just a dated note", () => {
  const b = E.blank();
  assert.match(show(null, "plan"), /Goods held or price changed/);
  const help = () => U.content(F.sheet(F.contacts(b)));
  for (const s of ["1-888-333-9882", "1-888-368-7238", "holdNote", "holdCharge", "written reason"])
    assert.ok(help().includes(s));
  b.profile.toState = "WA";
  for (const s of ["1-888-333-9882", "1-888-368-7238"]) assert.ok(help().includes(s));
  b.profile.fromState = "WA";
  assert.ok(help().includes("1-888-333-9882") && !help().includes("1-888-368-7238"));
  b.profile.toState = "ID";
  assert.ok(help().includes("1-888-368-7238") && !help().includes("1-888-333-9882"));
  b.profile.fromState = "ID";
  assert.doesNotMatch(help(), /1-888-/);
  b.profile.method = "rental";
  assert.match(help(), /rental, labor/);
  const note = apply(
    b,
    "journal",
    { kind: "note", detail: "Asked for a written reason", time: "2027-01-08T14:35" },
    "hold",
  );
  assert.equal(note.journal.length, 1);
  assert.equal(note.entries.length, 0);
  assert.equal(note.profile.pickupOn, null);
});
