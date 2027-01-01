import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as A from "../src/agreement.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as Reading from "../src/reading.mjs";
import * as T from "../src/transport.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, fixtureIDs, guide, reopen, sheet, show } from "./helpers.mjs";
import { displayed } from "./long-offers.mjs";

const [sample] = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/agreement-terms.json", import.meta.url)),
).comparisons;

function filled(t, kind) {
  const {
    vendor,
    role,
    carrier,
    identifier,
    quoteType,
    total,
    deposit,
    pickup,
    delivery,
    valuation,
    cancellationOn,
    terms,
    written,
    surveyed,
    cashOnly,
    blankFields,
  } = t;
  return dataFor({
    vendor,
    role,
    carrier,
    identifier,
    quoteType,
    total: E.priceInput(total),
    deposit: E.priceInput(deposit),
    pickup1: pickup?.earliestOn,
    pickup2: pickup?.latestOn,
    delivery1: delivery?.earliestOn,
    delivery2: delivery?.latestOn,
    valuation,
    cancellationOn,
    terms,
    written,
    surveyed,
    cashOnly,
    blankFields,
    kind,
  });
}
function previous() {
  const b = guide();
  const before = Reading.read(sample.previous).terms;
  return E.update(b, (n) => {
    n.offers.push(E.make({ kind: "estimate", terms: before, baselineId: null }));
    n.offers.push(
      E.make({
        kind: "estimate",
        terms: { ...before, vendor: "Example Transfer East LLC" },
        baselineId: null,
      }),
    );
    n.selected = n.offers[2].id;
  });
}
function intake(b, earlier, selection = sample.next) {
  const { id, reading } = A.readForm(b, dataFor({ earlier, selection }));
  const form = F.fromText(b, id, reading);
  const fd = filled(reading.terms, earlier ? "proposed" : "estimate");
  return { form, fd, reading };
}
test("review, draft and save the exact version without changing payments or planning", () => {
  const b = previous();
  const which = b.offers[2];
  const markup = sheet("readOffer", b, which.id);
  assert.match(markup, /#3 · Example Transfer LLC/);
  assert.match(markup, /#4 · Example Transfer East LLC/);
  const { form, fd } = intake(b, which.id);
  const html = U.content(F.sheet(form));
  assert.match(html, /Check labeled lines/);
  assert.match(html, /no shuttle fee/);
  assert.match(html, /type="radio" name="kind" value="proposed" checked><span>Proposed change/);
  assert.doesNotMatch(html, /name="kind" value="(?:agreed|estimate)" checked/);
  assert.equal(html.match(/type="radio" name="kind"/g).length, 3);
  assert.ok(!html.includes("Transfer East"));
  const original = E.serialize(b);
  const proof = A.stage(form, b, fd);
  const panel = U.content(proof.panel);
  for (const entry of [
    "$370.00 higher",
    "Pickup ends 2 days later",
    "Delivery ends 7 days later",
    "2027",
    "$250.25",
    "Full value",
    "Released value",
    "checkedTerms",
    "Confirm access",
  ])
    assert.ok(panel.includes(entry), entry);
  assert.equal(E.serialize(b), original);
  assert.throws(() => proof.verify(form, b, fd), /tick/);
  fd.set("checkedTerms", "on");
  proof.verify(form, b, fd);
  const saved = reopen(E.update(b, (n) => form.apply(n, fd)));
  const next = saved.offers.at(-1);
  assert.equal(next.baselineId, which.id);
  assert.equal(next.kind, "proposed");
  assert.equal(next.terms.total.amountCents, 522000);
  for (const key of ["selected", "entries", "profile", "bookings"])
    assert.deepEqual(saved[key], b[key]);
  assert.deepEqual(saved.offers.slice(0, -1), b.offers);
  const list = show(saved, "movers");
  assert.ok(list.includes(`id="open-${next.id}"`));
  // Inspect every version after expansion, including the just-saved fifth.
  const page = displayed(saved, true);
  const current = page.split(`id="offer-${next.id}"`)[1].split("</article>")[0];
  assert.ok(current.includes(`data-act="clarify" data-id="${next.id}"`));
  assert.match(current, /Changes from #3/);
  assert.match(page, /Draft a request for clarification/);
  assert.match(page, /Changes from #3/);
  const letter = sheet("clarify", saved, next.id);
  for (const entry of ["4,850.00", "5,220.00", "2027-07-02", "2027-06-25", "2027-06-17"])
    assert.ok(letter.includes(entry), entry);
  for (const text of [letter, E.serialize(saved), list, page])
    assert.doesNotMatch(text, /no shuttle fee|nonrefundable at noon|Only if additional/);
  assert.doesNotMatch(letter, /Sample broker|HG000729|Transfer LLC|Transfer East/);
});

test("one cent, version, date, size, edited text, stale plan and form replacement invalidate review", () => {
  const b = previous();
  const { form, fd } = intake(b, b.offers[2].id);
  const proof = A.stage(form, b, fd);
  fd.set("checkedTerms", "on");
  const changes = {
    total: "5220.01",
    deposit: "250.26",
    kind: "agreed",
    delivery2: "2027-07-03",
    terms: "Extra notes",
    volumeCuFt: "1700",
    cashOnly: "on",
    carrier: "Another company",
    written: "on",
    blankFields: "on",
  };
  for (const [field, value] of Object.entries(changes)) {
    const changed = dataFor({ ...Object.fromEntries(fd), [field]: value });
    assert.throws(() => proof.verify(form, b, changed), /changed/, field);
  }
  const wrong = intake(b, b.offers[3].id);
  assert.throws(() => proof.verify(wrong.form, b, fd), /changed/);
  const changed = E.update(b, (n) => E.changeProfile(n, { ...n.profile, pickupOn: "2027-01-07" }));
  assert.throws(() => proof.verify(form, changed, fd), /changed/);
  fd.set("deposit", "0");
  const check = U.content(A.stage(form, b, fd).panel);
  assert.match(check, /Edited after reading · Deposit/);
  assert.match(check, /\$0\.00/);
  assert.doesNotMatch(check, /name="checkedTerms" type="checkbox" checked/);
});

test("missing and conflicting labels stay open, pasted markup is escaped and discarded", (t) => {
  fixtureIDs(t);
  const b = previous();
  const which = b.offers[2];
  const { form, fd, reading } = intake(
    b,
    which.id,
    [
      "Company: Example Transfer LLC",
      "Total: $2,100",
      "Total: $2,150",
      "Deposit: $0",
      "Gate code 7382",
      "Accessorial fee if requested </textarea><img src=x onerror='bad'>",
      "Carrier: 501 Pine Street, Seattle WA",
      "Cancel by: June 31, 2027",
    ].join("\n"),
  );
  const html = U.content(F.sheet(form));
  assert.match(html, /Left open/);
  assert.doesNotMatch(
    html,
    /<img |onerror='bad'|7382|501 Pine Street|value="4850.00"|HG000729|June 17/,
  );
  assert.match(html, /Compared with #3 · Example Transfer LLC · Estimate · \$4,850\.00/);
  assert.equal(reading.terms.total, null);
  assert.equal(reading.terms.deposit.amountCents, 0);
  for (const key of ["pickup", "delivery", "cancellationOn", "identifier", "carrier"])
    assert.equal(reading.terms[key], null);
  const proof = A.stage(form, b, fd);
  fd.set("checkedTerms", "on");
  proof.verify(form, b, fd);
  const next = E.update(b, (n) => form.apply(n, fd));
  const o = next.offers.at(-1);
  assert.equal(o.terms.total, null);
  assert.doesNotMatch(E.serialize(next), /7382|501 Pine Street|Accessorial fee|onerror|bad|<img/);
  assert.doesNotMatch(
    A.request(next, o),
    /7382|501 Pine Street|Accessorial fee|onerror|<img|2,100|2,150/,
  );
  assert.throws(() => intake(b, "not-found"), /unavailable/);
  assert.throws(() => intake(b, which.id, "p".repeat(200001)), /200 KB/);
});

test("quick quote has paste and manual paths. Unknown fields can be added before review", () => {
  const b = E.blank();
  assert.match(sheet("offer", b), /data-act="readOffer"/);
  assert.match(sheet("readOffer", b), /data-act="agreementManual"/);
  const { form, fd } = intake(b, "", "Nothing obvious in this text.");
  assert.match(U.content(F.sheet(form)), /No supported labels/);
  assert.throws(() => A.stage(form, b, fd));
  fd.set("vendor", "Hand entered LLC");
  const review = A.stage(form, b, fd);
  assert.match(U.content(review.panel), /Hand entered LLC/);
  assert.equal(b.offers.length, 0);
});

test("manual, pasted, agreed terms and rental amendments all use separate reviews", () => {
  let b = guide();
  const o = b.offers.at(-1);
  const agreed = F.record("offer", b, o.id);
  const info = filled(o.terms, "agreed");
  assert.equal(agreed.reviewTerms, "offer");
  assert.match(U.content(A.stage(agreed, b, info).panel), /already agreed/);
  const row = {
    kind: "labor",
    vendor: "Fictional crew",
    workers: "2",
    hours: "3.5",
    total: "275.80",
    startFirst: "2027-01-08",
  };
  assert.equal(F.record("rental", b, "").reviewTerms, "booking");
  b = apply(b, "rental", row);
  const earlier = T.all(b).at(-1);
  const form = F.record("rental", b, earlier.id);
  const fd = dataFor({ ...row, total: "390.00", workers: "3", startFirst: "2027-01-09" });
  const review = A.stage(form, b, fd);
  const text = U.content(review.panel);
  assert.match(text, /\$275\.80 → \$390\.00/);
  assert.match(text, /Workers<\/strong> · 2 → 3/);
  fd.set("checkedTerms", "on");
  review.verify(form, b, fd);
  fd.set("startFirst", "2027-01-10");
  assert.throws(() => review.verify(form, b, fd), /changed/);
  assert.equal(T.all(b).at(-1).id, earlier.id);
});

test("empty differs from literal fallback text and a carrier omitted from a later offer", () => {
  const before = { ...E.terms("Example"), role: "carrier" };
  const later = { ...before, carrier: "Example", identifier: "Not stated", terms: "Not stated" };
  const differences = E.differences(before, later);
  assert.equal(differences.length, 3);
  assert.ok(
    differences.some((x) => x.name === "Carrier" && x.from === "Not named" && x.to === "Example"),
  );
  assert.ok(differences.some((x) => x.name === "Other terms" && x.from === "No entry"));
});
