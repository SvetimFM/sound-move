import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as Registration from "../src/registration.mjs";
import { apply, guide, reopen, sheet } from "./helpers.mjs";

const favorable = {
  result: "matched",
  registeredName: "Sample carrier",
  registration: "HG12345",
  phoneOffered: "2065550110",
  phoneListed: "206 555 0110",
  authority: "carrier_active",
  callback: "confirmed",
};
function disputed(b = guide()) {
  return apply(
    b,
    "check",
    { ...favorable, result: "discrepancy", callback: "denied" },
    b.selected,
    "carrier",
  );
}
const retry = (b, fields = {}) =>
  apply(b, "check", { ...favorable, resolveConcerns: true, ...fields }, b.selected, "carrier");
const review = (b) => E.authority(b, E.chosen(b), "carrier");
test("a stray number, the wrong register and a one-sided carrier lookup cannot erase an office denial", () => {
  const b = disputed();
  for (const registration of ["UTC 42", "1", "A-4", "HG00000", "USDOT 1234567", "HG12345"]) {
    for (const resolveConcerns of [true, false]) {
      assert.throws(
        () => retry(b, { registration, resolveConcerns }),
        /carrier|permit|paperwork/i,
        registration,
      );
    }
  }
  assert.match(review(b).concerns[0], /office/);
  assert.equal(review(b).current, false);
});

test("the iPhone and guide compare the same written and independent registrations", () => {
  const { base, cases, phones } = JSON.parse(
    readFileSync(new URL("../../schemas/vectors/registration.json", import.meta.url), "utf8"),
  );
  assert.ok(cases.length >= 100);
  for (const { title, edit, accepted, compared } of cases) {
    const row = { ...base, ...edit };
    const check = Registration.compare(row, row, row.route, row.paper);
    assert.equal(check.carrierNumberMatched, compared, title);
    assert.equal(!check.issue, accepted, title);
    if (!accepted) assert.ok(check.issue.length > 15, title);
  }
  for (const [kind, numbers] of Object.entries(phones))
    for (const v of numbers) assert.equal(E.comparePhone(v, "2065550123"), kind, v);
});
test("one written number stays in the tab while only the listed registration goes into the move", () => {
  const b = disputed(),
    paper = { carrierPaper: "hg-12345" };
  const receipt = E.balance(b),
    cargo = E.cargo(b);
  const html = sheet("check", b, b.selected, "carrier");
  assert.match(html, /Number on the carrier’s paperwork/);
  assert.doesNotMatch(html, /value="HG12345"|value="UTC 42"|name="resolveConcerns" checked/);
  assert.doesNotMatch(sheet("check", b, b.selected, "company"), /name="carrierPaper"/);
  for (const partial of [
    { authority: "unclear" },
    { callback: "unanswered" },
    { phoneOffered: "", phoneListed: "" },
    { phoneListed: "2065550111" },
    { result: "unresolved" },
    { carrierPaper: "THG12345" },
    { carrierPaper: "HG012345" },
    { carrierPaper: "2065550110" },
  ])
    assert.throws(() => retry(b, { ...paper, ...partial }), /close earlier/);
  const unresolved = retry(b, { ...paper, resolveConcerns: false });
  assert.equal(review(unresolved).current, false);
  assert.match(review(unresolved).concerns.join(" "), /office/);
  const clean = retry(b, paper);
  assert.deepEqual(review(clean).concerns, []);
  assert.equal(review(clean).current, true);
  assert.ok(!review(clean).gaps.length);
  const later = E.update(clean, (n) => {
    n.stage = "delivery";
  });
  assert.equal(review(later).current, true);
  const serialized = E.serialize(later);
  assert.match(serialized, /HG12345/);
  assert.doesNotMatch(
    serialized,
    /hg-12345|carrierPaper|carrierNumberMatched|2065550110|206 555 0110|resolveConcerns/,
  );
  assert.match(E.callSummary(clean, clean.checks.at(-1)), /paperwork matched/);
  const opened = reopen(later);
  assert.equal(review(opened).current, false);
  assert.match(review(opened).concerns.join(" "), /office/);
  assert.equal(review(opened).fromFile, true);
  const afterRemoval = apply(clean, "remove", {}, clean.checks.at(-1).id, "checks");
  assert.match(review(afterRemoval).concerns.join(" "), /office/);
  for (const copy of [clean, later, opened, afterRemoval]) {
    assert.deepEqual(E.balance(copy), receipt);
    assert.deepEqual(E.cargo(copy), cargo);
  }
  for (const change of [
    (n) => {
      n.profile.toState = "OR";
    },
    (n) => {
      n.checks.at(-1).registration = "HG12346";
    },
    (n) => {
      n.checks.at(-1).registration = "USDOT 12345";
    },
    (n) => {
      n.checks.at(-1).registeredName = "Samplecarrier";
    },
    (n) => {
      n.worksheets.calls.at(-1).inquiry.phone = "different";
    },
  ]) {
    const next = E.update(clean, change);
    assert.match(review(next).concerns.join(" "), /office/);
    assert.equal(review(next).current, false);
  }
  assert.equal(review(clean).current, true);
});
test("the seller number repeated on both carrier lines is never a clear check", () => {
  const b = disputed();
  for (const id of ["HG12345", "hg-12345", "HG012345", "12345"]) {
    const first = E.update(b, (n) => {
      E.chosen(n).terms.identifier = id;
      n.checks[0].registration = id;
    });
    assert.throws(() => retry(first, { carrierPaper: "HG12345" }), /seller/);
    assert.match(review(first).concerns.join(" "), /office/);
  }
});
test("an existing untyped number remains a readable note and can never act as a new resolution", () => {
  const b = disputed();
  for (const registration of ["UTC 42", "1", "A-4", "HG00000", "USDOT 1234567", "HG12345"]) {
    const older = E.update(b, (n) => {
      const check = { ...n.checks.at(-1), id: E.make({}).id, registration, result: "matched" };
      n.checks.push(check);
      n.worksheets.calls.push({
        checkId: check.id,
        inquiry: { phone: "same", authority: "carrier_active", callback: "confirmed" },
      });
    });
    for (const n of [older, reopen(older)]) {
      assert.equal(review(n).current, false);
      assert.match(review(n).registrationIssue, /paperwork|permit/);
      assert.match(review(n).concerns.join(" "), /office/);
      assert.match(E.historyLabel(n, E.chosen(n), n.checks.at(-1)), /recheck/);
    }
  }
  const seller = guide();
  assert.equal(E.authority(seller, E.chosen(seller), "company").current, false);
  assert.doesNotThrow(() => E.serialize(reopen(seller)));
});
test("people can report a problem without being forced to claim a match", () => {
  const b = disputed();
  for (const callback of ["denied", "unanswered"]) {
    const next = retry(b, {
      resolveConcerns: false,
      result: "unresolved",
      registeredName: "",
      registration: "",
      phoneOffered: "",
      phoneListed: "",
      callback,
    });
    assert.match(review(next).concerns.join(" "), /office/);
    assert.equal(review(next).current, false);
  }
  const adverse = retry(b, {
    resolveConcerns: false,
    authority: "restricted",
    registration: "1",
    callback: "denied",
    phoneListed: "2065550111",
  });
  assert.equal(adverse.checks.at(-1).result, "discrepancy");
  for (const key of ["office", "inactive", "phone"])
    assert.match(review(adverse).concerns.join(" "), new RegExp(key));
  const different = retry(b, { carrierPaper: "HG12346", resolveConcerns: false });
  assert.equal(different.checks.at(-1).result, "discrepancy");
  assert.match(review(different).concerns.join(" "), /written registration/);
  assert.doesNotMatch(E.serialize(different), /HG12346/);
  assert.equal(review(reopen(different)).current, false);
});
test("permit rows keep column position, status and term", () => {
  const line = "207 | Household Goods Carriers | Active | 000765 | HG12345 | Permanent";
  assert.equal(E.permitRow(line).permit, "HG12345");
  for (const invalid of [
    line.replace("HG12345", "HG00000"),
    line.replace("HG12345", "THG12345"),
    line.replace("000765 | HG12345", "HG12345 | "),
    line.replace(" | ", " "),
    line.replace("Permanent", "Temporary"),
    `${line}\n${line}`,
    `${line}|`,
  ])
    assert.equal(E.permitRow(invalid), null, invalid);
});
test("editing independent details clears a favorable decision while preserving adverse answers", () => {
  const values = {
    registeredName: favorable.registeredName,
    registration: favorable.registration,
    carrierPaper: "HG12345",
    result: "matched",
    authority: "carrier_active",
    callback: "confirmed",
  };
  const fields = Object.fromEntries(Object.entries(values).map(([k, value]) => [k, { value }]));
  const review = { terms: E.chosen(guide()).terms, subject: "carrier", route: "washington" };
  fields.registration.value = "HG12344";
  assert.match(Registration.edit(review, fields, "registration"), /differs/);
  assert.equal(fields.callback.value, "unanswered");
  assert.equal(fields.authority.value, "unclear");
  assert.equal(fields.result.value, "unresolved");
  fields.result.value = "discrepancy";
  fields.authority.value = "restricted";
  fields.callback.value = "denied";
  Registration.edit(review, fields, "carrierPaper");
  assert.equal(fields.callback.value, "denied");
  assert.equal(fields.authority.value, "restricted");
  assert.equal(fields.result.value, "discrepancy");
});

test("the phone prompt points to the missing or incomplete side while preserving an optional comparison", () => {
  const cases = [
    ["", "", ""],
    ["  ", " ", ""],
    ["2065550138", "206-555-0138", ""],
    ["206 555 0138", "+1 (206) 555-0195", ""],
    ["", "2065550138", "Enter the phone on the offer"],
    ["  ", "2065550138", "Enter the phone on the offer"],
    ["(206) 555-0138", "", "Enter the independent number"],
    ["20655501", "", "Check the phone on the offer"],
    ["20655501", "206-555-0138", "Check the phone on the offer"],
    ["", "206-555-0138 x14", "Check the independent number"],
    ["2065550138", "206-555-0138 x14", "Check the independent number"],
    ["2065550138\n", "2065550138", "Check the phone on the offer"],
    ["\t", "2065550138", "Check the phone on the offer"],
    ["2065550138", "\u200b", "Check the independent number"],
  ];
  for (const [first, other, expected] of cases) {
    const result = Registration.phonePrompt(first, other);
    if (!expected) assert.equal(result, null);
    else {
      assert.ok(result.startsWith(expected), expected);
      assert.equal(Registration.comparePhone(first, other), "unknown");
    }
  }
});
