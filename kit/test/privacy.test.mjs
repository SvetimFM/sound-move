import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { renderSwift, renderTS, swift, ts } from "../make-codes.mjs";
import * as I from "../src/codes.mjs";
import * as N from "../src/companies.mjs";
import * as E from "../src/engine.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, guide, reopen } from "./helpers.mjs";

const samples = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/class-e-redaction.json", import.meta.url)),
).cases;
const family = () => E.parseBytes(readFileSync(new URL("../samples/family.json", import.meta.url)));
const time = "2028-02-29T16:02";
test("Swift and TypeScript constants are current. All prompts are also checked by the standalone guide", () => {
  assert.equal(renderTS(), readFileSync(ts, "utf8"));
  assert.equal(renderSwift(), readFileSync(swift, "utf8"));
  assert.ok(samples.length >= 75);
  const b = E.blank();
  for (const { input, expected, name } of samples) {
    assert.equal(I.redact(input), expected, name);
    assert.equal(I.redact(expected), expected, name);
    const save = () => apply(b, "journal", { kind: "note", time, detail: input });
    if (input === expected) {
      assert.equal(reopen(save()).journal.at(-1).detail, input);
      assert.equal(E.shareText(input), input);
    } else {
      assert.throws(save, /access codes/, name);
      assert.throws(() => E.shareText(input), /access codes/, name);
    }
  }
  assert.equal(b.journal.length, 0);
});

test("a failed import or form leaves the previous move exactly as it was. No credential is echoed in the error", () => {
  const b = family(),
    before = E.serialize(b);
  for (const set of [
    (n) => (n.move.offers[0].terms.terms = "lock box 72 15"),
    (n) => (n.move.items[0].label = "Garage 7215"),
    (n) => (n.move.entries[0].reason = "Intercom #7215"),
    (n) => (n.move.checks[0].registration = "passcode 7215"),
    (n) => (n.worksheets.reservations[0].terms.vendor = "PIN 7215"),
    (n) => (n.planning.leads[0].profile.name = "Alarm code 7215"),
    (n) => (n.planning.costs[0].sheet.title = "buzz 7215"),
  ]) {
    const changed = JSON.parse(before);
    set(changed);
    assert.throws(
      () => E.parseBook(JSON.stringify(changed)),
      (error) => !/7215|72 15/.test(error.message),
    );
  }
  const base = E.quickStart({ ...b.profile, toCity: "gate code A7B8" });
  assert.equal(base.omitted, true);
  assert.equal(base.base.profile.toCity, "");
  assert.throws(
    () =>
      apply(
        base.base,
        "entry",
        { kind: "extra_requested", amount: "21.50", time, reason: "Caja de llaves 7215" },
        "extra_requested",
      ),
    /access/,
  );
  assert.equal(base.base.entries.length, 0);
  assert.equal(E.serialize(b), before);
});

test("all draft outputs require the reviewed text. Normal generated requests and corrected edits still work", () => {
  const b = family();
  for (const raw of [
    "",
    "Door 12 34",
    "Use 7654 at the gate",
    "Caja de llaves: a2b3",
    "A\u202eB",
    "A\0B",
    "x".repeat(200001),
  ]) {
    assert.throws(() => U.content(P.paper(b, "draft", raw)));
    assert.throws(() => E.shareText(raw));
  }
  assert.equal(E.shareText("Price?\r\n$150.00"), "Price?\r\n$150.00");
  for (const n of [b, guide(), E.example("2026-12-26")]) {
    const drafts = [
      ...n.offers.map((o) => E.offerReview(n, o).questions),
      ...E.issues(n)
        .filter((i) => i.state !== "resolved")
        .map((i) => E.draft(n, i).text),
    ];
    for (let mask = 0; mask < 16; ++mask)
      drafts.push(
        N.request(
          n,
          "",
          dataFor(
            Object.fromEntries(
              ["cities", "access", "count", "windows"].map((k, i) => [k, Boolean(mask & (1 << i))]),
            ),
          ),
        ),
      );
    for (const text of drafts) assert.equal(E.shareText(text), text);
  }
  // End each list item before a new paragraph starts with numbers.
  for (const extra of [{}, { "need-stairs": true }]) {
    const elevator = apply(E.example("2026-12-26"), "access", { "need-elevator": true, ...extra });
    const request = N.request(elevator, "", dataFor({ access: true, count: true }));
    assert.match(request, /Elevator access\./);
    assert.equal(E.shareText(request), request);
  }
  const app = readFileSync(new URL("../src/app.mjs", import.meta.url), "utf8");
  assert.match(app, /case "saveText":[\s\S]*?E\.shareText\(dialog\.querySelector\("#f-draft"\)/);
  assert.match(app, /const outgoing = E\.shareText\(text\.value\)/);
  assert.match(app, /clipboard\.writeText\(outgoing\)/);
});

test("long access instructions retain neighboring prices and remove each recognized code", () => {
  const excerpt = "Gate code gate code gate code.\nBuzzer: 211633 or 829103. Deposit $300.\n";
  const many = excerpt.repeat(2700);
  const result = I.redact(many);
  assert.equal(result.match(/\[REDACTED\]/g)?.length, 5400);
  assert.equal(result.match(/\$300/g)?.length, 2700);
  assert.doesNotMatch(result, /211633|829103/);
  assert.throws(() => E.shareText(many), /access codes/);
});

test("allow real place and business spelling without making a company or city field a contact book", () => {
  const v = JSON.parse(
    readFileSync(new URL("../../schemas/vectors/public-fields.json", import.meta.url)),
  );
  const b = family();
  for (const s of v.cities) {
    assert.ok(I.city(s), s);
    const move = E.update(b, (n) => {
      n.profile.toCity = s;
    });
    assert.equal(reopen(move).profile.toCity, s);
  }
  for (const s of v.notCities) assert.ok(!I.city(s), s);
  for (const s of v.business) assert.ok(I.publicField(s), s);
  for (const s of v.registration) assert.ok(I.publicField(s, true), s);
  for (const s of v.contact) {
    assert.ok(!I.publicField(s), s);
    assert.ok(!I.publicField(s, true), s);
  }
});

test("correct a misplaced contact in a business field without losing a move", () => {
  const b = family();
  const before = E.serialize(b);
  const phone = "(206) 555-0140";
  for (const set of [
    (n) => (n.move.offers[0].terms.vendor = `Crew ${phone}`),
    (n) => (n.move.offers[0].terms.carrier = "crew@example.org"),
    (n) => (n.move.offers[0].terms.identifier = phone),
    (n) => (n.move.checks[0].registeredName = "Crew (206) 555.0140"),
    (n) => (n.move.checks[0].registration = phone),
    (n) => (n.move.profile.toCity = "Pine St NE"),
    (n) => (n.worksheets.reservations[0].terms.fromCity = "Main Road"),
    (n) => (n.worksheets.reservations[0].terms.vendor = "crew.example"),
    (n) => (n.planning.leads[0].profile.name = `Crew ${phone}`),
    (n) => (n.planning.costs[0].sheet.title = "Crew.example"),
  ]) {
    const doc = JSON.parse(before);
    set(doc);
    assert.throws(
      () => E.parseBook(JSON.stringify(doc)),
      (error) => !/0140|@/.test(error.message),
    );
  }
  assert.equal(E.serialize(b), before);
  const revised = E.update(b, (n) => {
    n.profile.toCity = "Federal Way";
  });
  assert.equal(reopen(revised).profile.toCity, "Federal Way");
});
