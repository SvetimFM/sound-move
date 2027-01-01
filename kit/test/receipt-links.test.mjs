import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Bills from "../src/bills.mjs";
import * as E from "../src/engine.mjs";
import * as P from "../src/pages.mjs";
import * as Prices from "../src/prices.mjs";
import * as Proof from "../src/proof.mjs";
import * as Receipts from "../src/receipts.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, reopen, sheet, show } from "./helpers.mjs";

const amount = (offer, cents, kind = "payment", reason = "Private deposit record") =>
  E.make({ kind, offerId: offer?.id ?? null, amount: E.amount(cents), reason });
const make = (change = {}, before = {}) => {
  const b = E.example("2026-12-26");
  const [first, , rev] = b.offers;
  Object.assign(first.terms, {
    vendor: "Example Rainier",
    role: "broker",
    carrier: "Sample Ferry",
    identifier: "USDOT 12345",
    ...before,
  });
  Object.assign(rev.terms, first.terms, change);
  b.selected = rev.id;
  rev.kind = "agreed";
  b.entries.push(
    amount(first, 48789),
    amount(rev, 50000, "extra_requested", "Request for an extra stop"),
  );
  return E.validate(b);
};
for (const [field, text] of Object.entries({
  vendor: "ExampleRainier",
  carrier: "SampleFerry",
  identifier: "USDOT 1234.5",
})) {
  test(`a similarity in ${field} is too weak to put a deposit into another company’s draft`, () => {
    const b = make({ [field]: text });
    const issue = E.issues(b).find((x) => x.offer?.id === b.selected);
    const draft = E.draft(b, issue, { includePayments: true });
    assert.doesNotMatch(draft.text, /\$487\.89|Private deposit record/);
    const balance = E.balance(b);
    assert.equal(balance.paid, 48789);
    assert.equal(balance.linked, 0);
    assert.equal(balance.otherCount, 1);
    assert.deepEqual([...E.chain(b, b.selected)], [b.selected]);
    assert.deepEqual(E.linkedPayments(b, E.chosen(b)), []);
    assert.equal(E.linkedPayments(b, b.offers[0]).length, 1);
  });
}

test("the same 58 pairs of written names and numbers govern both clients", () => {
  const rows = JSON.parse(
    readFileSync(new URL("../../schemas/vectors/receipt-links.json", import.meta.url), "utf-8"),
  );
  const why = {
    role: "role changed",
    name: "name changed",
    number: "registration changed",
    carrier: "carrier changed",
    missing: "incomplete",
  };
  assert.ok(rows.cases.length >= 58);
  for (const x of rows.cases) {
    const before = { ...rows.base, ...x.before },
      after = { ...before, ...x.after };
    for (const [a, b] of [
      [before, after],
      [after, before],
    ]) {
      const path = Receipts.trail(
        [
          { id: "first", terms: a, baselineId: null },
          { id: "revision", terms: b, baselineId: "first" },
        ],
        "revision",
      );
      assert.equal(path.included.has("first"), !x.reason, x.title);
      assert.equal(path.earlier.has("first"), !!x.reason, x.title);
      if (x.reason) assert.ok(path.boundary.includes(why[x.reason]), x.title);
      else assert.equal(path.boundary, null, x.title);
    }
  }
});
const revised = (parent, changes = {}, kind = "agreed") =>
  E.make({ kind, terms: { ...parent.terms, ...changes }, baselineId: parent.id });
const paper = (b, notes = false) => U.content(P.paper(b, "money", { notes }));
test("the ledger, bill, offer selector, draft options and cost review explain the exact same skipped receipt", () => {
  let b = make({ identifier: "USDOT 51234" });
  const [first, other, current] = b.offers;
  const receipt = b.entries[1],
    issue = b.entries[2];
  const direct = amount(current, 12015);
  receipt.occurredAt = "2022-01-12T14:00:00.000Z";
  const twin = revised(current);
  twin.baselineId = null;
  b.offers.push(twin);
  b.entries.push(direct, amount(other, 74000), amount(null, 1100), amount(twin, 27000));
  b = reopen(b);
  const initial = E.serialize(b);
  const ledger = E.receipts(b);
  assert.deepEqual(
    [ledger.count, ledger.included, ledger.held, ledger.linkedCents],
    [5, 1, 1, 12015],
  );
  const warning = ledger.warning;
  assert.match(warning, /Between offers #1 and #3 · The registration changed/);
  assert.match(ledger.labels.get(direct.id), /Included · On offer #3/);
  assert.match(ledger.labels.get(receipt.id), /Left out of offer #3/);
  assert.equal(ledger.labels.has(issue.id), false);
  const money = show(b, "money");
  const select = sheet("entry", b, "payment");
  const options = sheet("draft", b, issue.id);
  const before = sheet("choose", b, current.id);
  const viewBill = U.content(Bills.sheet(b).body);
  for (const html of [money, options, before, viewBill, paper(b)]) {
    assert.ok(html.includes(warning));
    assert.doesNotMatch(html, /undefined|>null</);
  }
  for (const page of [select, money, paper(b)]) {
    for (const o of [current, twin]) assert.ok(page.includes(E.offerReference(b, o)));
  }
  assert.match(options, /Linked payments and refunds \(1\)/);
  assert.doesNotMatch(options, /\$487\.89|2022|Private deposit record/);
  assert.match(money, /Confirm earlier credits first/);
  assert.doesNotMatch(money, /Reference less net paid/);
  assert.match(money, /Separate · Another offer/);
  assert.match(money, /Separate · No linked offer/);
  assert.match(paper(b), /Reference · #3/);
  assert.match(paper(b), /Left out of offer #3/);
  assert.doesNotMatch(paper(b), /Private deposit record|Request for an extra stop/);
  assert.match(paper(b, true), /Private deposit record/);
  assert.equal(E.serialize(b), initial);
  const cost = apply(b, "costOption", {
    title: "Door to door",
    method: "professional",
    offerId: current.id,
  });
  const review = Prices.review(cost, Prices.costs(cost).at(-1));
  assert.equal(review.paid, 12015);
  assert.ok(review.gaps.includes(warning));
  assert.equal(review.comparable, null);
  const switched = apply(b, "choose", {}, first.id);
  assert.equal(E.balance(switched).linked, 48789);
  const text = Proof.rebuild(switched, issue.id, dataFor({ includePayments: true }));
  assert.match(text, /\$120\.15/);
  assert.doesNotMatch(
    text,
    /\$487\.89|2022|Private deposit record|registration changed|\$740\.00|\$270\.00|\$11\.00/,
  );
  assert.ok(!text.includes(receipt.id));
  const alternate = amount(first, 11000, "extra_requested", "On original terms");
  switched.entries.push(alternate);
  switched.selected = current.id;
  const earlier = Proof.rebuild(switched, alternate.id, dataFor({ includePayments: true }));
  assert.match(earlier, /\$487\.89/);
  assert.doesNotMatch(earlier, /\$120\.15|Private deposit record/);
});
test("do not tunnel through a changed office, missing version or sibling, including after a reload", () => {
  let b = make({ vendor: "Other Office" });
  const [first, , middle] = b.offers;
  const original = b.entries[1];
  const returned = revised(middle, { vendor: first.terms.vendor });
  const sibling = revised(first, { identifier: "US DOT #12345", total: E.amount(201345) });
  b.offers.push(returned, sibling);
  b.selected = returned.id;
  b = reopen(b);
  const held = E.receipts(b);
  assert.equal(held.held, 1);
  assert.equal(held.included, 0);
  assert.match(show(b, "money"), /No linked payments or refunds/);
  assert.equal(E.balance(b, sibling.id).linked, 48789);
  assert.equal(E.balance(b, sibling.id).difference, 152556);
  const detached = reopen(E.update(b, (n) => E.forget(n, "offers", middle.id)));
  assert.deepEqual([...E.chain(detached, returned.id)], [returned.id]);
  assert.equal(E.offerReference(detached, sibling).slice(0, 2), "#4");
  assert.equal(E.byId(detached.entries, original.id).offerId, first.id);
  const gone = reopen(E.update(detached, (n) => E.forget(n, "offers", first.id)));
  assert.equal(E.receipts(gone, sibling.id).included, 0);
  assert.equal(E.balance(gone).paid, 48789);
  assert.equal(E.byId(gone.entries, original.id).offerId, null);
  const cleared = reopen(E.update(gone, (n) => E.forget(n, "entries", original.id)));
  assert.equal(E.receipts(cleared).count, 0);
  assert.equal(E.balance(cleared).paid, 0);
  assert.doesNotMatch(E.serialize(cleared), /48789|Private deposit record/);
});
test("direct payments stay on incomplete agreements and real zero and negative receipts keep their signs", () => {
  const b = make({}, { identifier: null });
  const o = E.chosen(b);
  assert.equal(E.receipts(b).held, 1);
  assert.match(E.receipts(b).warning, /incomplete/);
  b.entries.push(amount(o, 24575), amount(o, 24575, "refund"));
  const zero = E.receipts(reopen(b));
  assert.equal(zero.included, 2);
  assert.equal(zero.linkedCents, 0);
  assert.match(paper(b), /Net paid on these terms · \$0.00/);
  b.entries.push(amount(o, 2, "refund"));
  assert.equal(E.balance(reopen(b)).linked, -2);
  assert.ok(paper(b).includes(E.dollars(-2)));
  const fresh = apply(
    E.blank(),
    "entry",
    { kind: "payment", amount: "63.11", time: "2026-11-15T10:00" },
    "payment",
  );
  assert.equal(E.balance(reopen(fresh)).paid, 6311);
  assert.equal(E.receipts(fresh).included, 0);
  assert.match(show(fresh, "money"), /Separate · No linked offer/);
});
test("a full ledger at the format limits counts each signed cent in exactly one group", () => {
  const b = make();
  while (b.offers.length < 40) {
    const i = b.offers.length;
    b.offers.push(revised(b.offers[i - 1], i === 21 ? { vendor: "New Office" } : {}));
  }
  b.selected = b.offers.at(-1).id;
  const max = 999999999;
  b.entries = Array.from({ length: 1000 }, (_, i) =>
    amount(i % 40 === 1 ? null : b.offers[i % 40], max - i, i % 3 === 0 ? "refund" : "payment"),
  );
  b.entries.reverse();
  const copy = reopen(b);
  const s = E.receipts(copy);
  assert.equal(s.count, 1000);
  assert.equal(s.included, 19 * 25);
  assert.equal(s.held, 20 * 25);
  const delta = (x) => (x.kind === "refund" ? -1 : 1) * x.amount.amountCents;
  const sum = (rows) => rows.reduce((total, x) => total + delta(x), 0);
  const linked = copy.entries.filter((x) => copy.offers.findIndex((o) => o.id === x.offerId) >= 21);
  assert.equal(s.linkedCents, sum(linked));
  assert.equal(E.balance(copy).paid, sum(copy.entries));
  assert.equal(E.balance(copy).linked, s.linkedCents);
  assert.equal(E.balance(copy).otherCount, 1000 - s.included);
  for (const row of copy.entries) assert.ok(s.labels.has(row.id));
});
