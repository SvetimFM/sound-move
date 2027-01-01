import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { generate, output } from "../make-claim.mjs";
import * as C from "../src/claims.mjs";
import * as W from "../src/claimwords.mjs";
import * as E from "../src/engine.mjs";

const sample = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/loss-letter.json", import.meta.url)),
);
const family = () =>
  E.parseBook(readFileSync(new URL("../samples/family.json", import.meta.url), "utf8"));
function ready(lang = "en") {
  const session = C.start(null, lang);
  Object.assign(session, sample.header);
  for (const row of sample.rows) {
    assert.equal(C.begin(session), null);
    Object.assign(session.editing, row);
    assert.equal(C.keep(session), null);
  }
  return session;
}
function preview(s, book = null) {
  const result = C.review(s, book);
  assert.equal(result.problem, undefined, JSON.stringify(result.problem));
  s.stage = "preview";
  s.preview = result.preview;
  return result.preview.text;
}

test("the same instructions, legal references and limits ship on the phone", () => {
  assert.equal(readFileSync(output, "utf8"), generate());
  for (const [k, [a, b]] of Object.entries(W.words)) {
    assert.ok(a.trim() && b.trim(), k);
    assert.notEqual(a, b, k);
  }
  assert.equal(Object.keys(W.links).length, 8);
  for (const k of ["other", "selfMove"]) {
    const rules = W.rules[k];
    for (const lang of ["en", "es"]) {
      const words = W.language(lang);
      assert.doesNotMatch(
        [...rules.before, ...rules.after].map(words).join(" "),
        /months|meses|UTC|FMCSA/iu,
      );
      assert.deepEqual(rules.links, []);
    }
  }
});
for (const lang of ["en", "es"]) {
  test(`exact letter, deliberate approval and one amount per group · ${lang}`, () => {
    const s = ready(lang);
    assert.equal(C.totals(s), sample.totalCents);
    assert.equal(preview(s), sample.expected[lang]);
    assert.equal(C.approved(s, null), null);
    s.intent = true;
    assert.equal(C.approved(s, null), null);
    s.privateCopy = true;
    assert.equal(C.approved(s, null), sample.expected[lang]);
    assert.equal(C.approved(s, {}), null);
    s.lang = lang === "en" ? "es" : "en";
    assert.ok(!C.current(s, null));
    C.invalidate(s);
    assert.equal(preview(s), sample.expected[s.lang]);
    assert.equal(C.approved(s, null), null);
  });
}
test("every field screens accidental private input, controls and payment directions", () => {
  for (const field of Object.keys(W.sizes)) {
    for (const input of [...sample.untrusted, null, "", true, 1729, "a".repeat(W.sizes[field] + 1)])
      assert.equal(C.clean(field, input), null, `${field} rejected ${String(input)}`);
  }
  for (const id of sample.badID) assert.equal(C.clean("reference", id), null, id);
  for (const id of ["1290345749", "AJ-17", "BOL 12345678", "WB 7/22-4", "P_004/2024"])
    assert.equal(C.clean("reference", id), id);
  for (const input of [
    "Hộp gốm",
    "衣柜",
    "Table (3 ft.)",
    "Meera’s bowls",
    "Silla nº 2",
    "المرآة",
    "Lámpara de pie",
  ])
    assert.equal(C.clean("piece", input), input, input);
});
test("invalid sums and counts never become a total or a letter", () => {
  for (const raw of [...sample.nonmoney, 12, null, undefined, false]) {
    const s = ready();
    s.rows[0].money = raw;
    assert.equal(C.property(s)?.reason, "badAmount", String(raw));
    assert.equal(C.totals(s), null, String(raw));
    assert.equal(C.review(s, null).preview, undefined);
  }
  const s = ready();
  const row = s.rows[0];
  for (const [missing, damaged] of [
    ["", "1"],
    ["3", "3.5"],
    ["0", "0"],
    ["-2", "1"],
    ["500", "1"],
    ["4", "3e1"],
    ["501", "0"],
    ["1", null],
    ["3", 0],
    ["   ", "1"],
  ]) {
    Object.assign(row, { missing, damaged });
    assert.equal(C.property(s)?.reason, "badCount");
  }
  Object.assign(row, { missing: "0", damaged: "500", money: "9,999,999.99" });
  assert.equal(C.totals(s), 1000010003);
  assert.ok(preview(s).includes("$10,000,100.03 USD"));
  row.detail = "";
  assert.equal(C.property(s).reason, "badLine");
  Object.assign(row, { missing: "1", damaged: "0" });
  assert.equal(C.property(s), null);
});
test("near-duplicate names including compatibility characters must be distinguished", () => {
  const s = ready();
  for (const value of [
    "MESA DE ROBLE",
    "Mesa de RÓBLE",
    "  Mesa—de   roble. ",
    "Ｍｅｓａ de roble",
  ]) {
    s.rows[0].piece = value;
    assert.equal(C.property(s)?.reason, "duplicate", value);
  }
  s.rows[0].piece = "Mesa de roble B";
  const before = preview(s);
  s.privateCopy = true;
  s.intent = true;
  assert.equal(C.approved(s, null), before);
  s.rows[0].id = 84;
  assert.equal(C.approved(s, null), null);
  assert.equal(C.review(s, null).preview.text, before);
  s.rows[0].id = s.rows[1].id;
  assert.equal(C.property(s).reason, "duplicate");
});

test("the family sample reuses only the chosen counts and requested amount", () => {
  const b = family(),
    before = E.serialize(b),
    s = C.start(b);
  assert.equal(s.sources.length, 1);
  const first = s.sources[0];
  assert.equal(first.amount, "384.33");
  assert.deepEqual([first.missing, first.damaged], ["2", "1"]);
  assert.equal(first.blocked, false);
  assert.deepEqual(s.rows, []);
  Object.assign(s, sample.header);
  assert.equal(C.begin(s, first.id), null);
  assert.equal(s.editing.piece, "");
  assert.equal(s.editing.money, "");
  Object.assign(s.editing, {
    piece: first.safe,
    money: first.amount,
    detail: "One chipped corner",
  });
  assert.equal(C.keep(s), null);
  assert.equal(C.begin(s, first.id), "duplicate");
  const out = preview(s, b);
  assert.match(out, /Practice only/);
  assert.match(out, /Missing · 2\nReceived damaged · 1/);
  assert.match(out, /\$384.33 USD/);
  for (const omitted of [
    first.carrier,
    first.id,
    b.items[1].label,
    b.profile.fromCity,
    "$235.99",
    "$299.22",
    "$85.11",
    "unchecked",
    b.entries[0].reason,
  ]) {
    if (omitted) assert.ok(!out.includes(omitted), omitted);
  }
  assert.equal(E.serialize(b), before);
  s.intent = true;
  s.privateCopy = true;
  assert.deepEqual(C.differentCarrier(s), [first.carrier]);
  assert.equal(C.approved(s, b), null);
  s.carrierCheck = true;
  assert.equal(C.approved(s, b), out);
  assert.equal(C.approved(s, E.parseBook(before)), null);
  const delivery = b.conditions.find((r) => r.id === first.id);
  delivery.detail = "Checked the item again";
  assert.equal(C.approved(s, b), null);
  assert.equal(C.review(s, b).problem.reason, "stale");
});
test("resolution, prior submission or a recovered piece stay out of the new list", () => {
  for (const state of ["submitted", "resolved"]) {
    const b = family();
    b.updates[0].state = state;
    assert.equal(C.start(E.parseBook(E.serialize(b))).sources.length, 0);
  }
  const b = family(),
    s = C.start(b);
  const row = s.sources[0];
  C.begin(s, row.id);
  Object.assign(s.editing, { piece: "Oak chairs", detail: "One broken leg", money: "10" });
  s.editing.missing = "4";
  assert.equal(C.keep(s).reason, "stale");
  assert.equal(s.editing.piece, "Oak chairs");
  const old = b.conditions.find((r) => r.id === row.id);
  const replacement = E.make(
    { subjectId: old.subjectId, status: "received", offerId: old.offerId, detail: null },
    new Date("2028-03-01T10:00:00Z"),
  );
  b.conditions.push(replacement);
  b.planning.counts.push({
    conditionId: replacement.id,
    point: "delivery",
    tally: { expected: 6, present: 6, missing: 0, damaged: 0 },
  });
  assert.equal(C.start(E.parseBook(E.serialize(b))).sources.length, 0);
});
test("stale offer indices, changed amounts and different linked offers cannot be swept into an approval", () => {
  const b = family();
  const extra = structuredClone(b.offers[0]);
  extra.id = crypto.randomUUID();
  b.offers.push(extra);
  const row = b.conditions.at(-1);
  row.offerId = extra.id;
  row.status = "damaged";
  const s = C.start(b);
  assert.equal(s.sources.length, 2);
  Object.assign(s, sample.header);
  for (const [i, report] of s.sources.entries()) {
    assert.ok(!report.blocked);
    C.begin(s, report.id);
    Object.assign(s.editing, { piece: report.safe, money: "23.80", detail: "Split edge" });
    assert.equal(C.keep(s)?.reason, i === 0 ? undefined : "separate");
  }
  assert.equal(C.review(s, b).problem.reason, "stale");
  s.editing = null;
  preview(s, b);
  s.intent = s.privateCopy = true;
  b.updates[0].amount = E.amount(2400);
  assert.equal(C.approved(s, b), null);
});
test("100 distinct lines sum to cents without hidden integer conversion and a further line is refused", () => {
  const s = ready();
  s.rows.length = 0;
  for (let i = 1; i <= 100; i++) {
    assert.equal(C.begin(s), null);
    Object.assign(s.editing, { piece: `Small bowl ${i}`, missing: "1", money: "$9,999,999.99" });
    assert.equal(C.keep(s), null);
  }
  assert.equal(C.begin(s), "limit");
  assert.match(preview(s), /\$999,999,999.00 USD/);
  s.rows.push({ ...s.rows[0], id: 108, piece: "Large bowl" });
  assert.equal(C.property(s).reason, "limit");
});

function twoReports() {
  const b = E.blank();
  for (const [i, label] of ["Böwls", "Kitchen · 2 × BOWLS, China"].entries()) {
    const item = E.make({
      type: i ? "box" : "item",
      label,
      disposition: "move",
      number: i + 1,
      room: i ? "Kitchen" : "Hall",
      packed: !!i,
      fragile: true,
    });
    b.items.push(item);
    b.conditions.push(
      E.make({ subjectId: item.id, status: "missing", offerId: null, detail: null }),
    );
  }
  return E.parseBook(E.serialize(b));
}
test("a claim cannot count a carton and its recorded contents twice in either order", () => {
  for (const reverse of [false, true]) {
    const b = twoReports(),
      s = C.start(b);
    const ordered = [...s.sources];
    if (reverse) ordered.reverse();
    for (const [i, r] of ordered.entries()) {
      assert.equal(C.begin(s, r.id), null);
      Object.assign(s.editing, {
        piece: r.kind === "item" ? "Two bowls" : "Carton of china",
        money: "100",
      });
      assert.equal(C.keep(s)?.reason, i === 1 ? "overlap" : undefined);
    }
    assert.equal(s.rows.length, 1);
    assert.equal(C.totals(s), 10000);
  }
  const b = twoReports();
  b.items[1].number = b.items[0].number;
  const s = C.start(b);
  for (const r of s.sources) assert.equal(C.begin(s, r.id), "uncertain");
});
test("a claim checks latest counts and the offer on a repeated report", () => {
  const b = family();
  const first = C.start(b).sources[0];
  const latest = b.conditions.find((r) => r.id === first.id);
  const other = E.make({ ...latest });
  other.id = crypto.randomUUID();
  other.offerId = null;
  b.conditions.push(other);
  const prior = b.planning.counts.find((c) => c.conditionId === first.id);
  b.planning.counts.push({ ...prior, conditionId: other.id });
  assert.equal(C.start(b).sources[0].blocked, true);
  other.offerId = latest.offerId;
  assert.equal(C.start(b).sources[0].blocked, false);
  b.planning.counts.at(-1).tally = { ...prior.tally, expected: 4 };
  assert.equal(C.start(b).sources[0].blocked, true);
});
