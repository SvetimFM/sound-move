import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as T from "../src/three.mjs";
import * as P from "../src/threeview.mjs";
import * as U from "../src/ui.mjs";
import { apply, reopen, show } from "./helpers.mjs";
import { copies } from "./long-offers.mjs";
import { compareApp } from "./three-adapter.mjs";

const present = (b, c) => U.content(F.sheet(P.panel(b, c)));
const sample = () => copies("bids", 4);
const plain = (h) =>
  h
    .replace(/<select[^>]*>[\s\S]*?<\/select>/g, "")
    .replace(/<[^>]+>/g, " ")
    .replace(/\s+/g, " ");
const hasInOrder = (text, items) => {
  let at = 0;
  for (const token of items) {
    const position = text.indexOf(token, at);
    assert.ok(position >= at, token);
    at = position + token.length;
  }
};
test("B2033–2035, B2040–2051, B2064 • names, custody and common carriers come before cost", () => {
  const book = sample(),
    markup = present(book),
    shown = plain(markup);
  for (const key of ["threeStart", "threeAdd"]) {
    assert.ok(!show(copies("delivery", 2), "movers").includes(`data-act="${key}"`));
  }
  assert.match(show(book, "movers"), /Compare three offers/);
  const three = copies("delivery", 3);
  assert.ok(show(three, "movers").includes("Compare three offers"));
  assert.ok(!present(three).includes('id="three-options"'));
  assert.ok(!present(three).includes("Change offers"));
  assert.ok(markup.includes('role="status"'));
  hasInOrder(shown, [
    "Check before paying",
    "disputed the offer",
    "Review carrier check · Offer #2",
    "Showing 3 of 4",
    "Offer #1 stays in your plan",
    "Who takes custody?",
    "A · #1",
    "Fictional Cedar",
    "Carrier · USDOT",
    "B · #2",
    "Fictional Juniper",
    "Broker · MC",
    "Named carrier · Fictional Ferry",
    "C · #3",
    "Fictional Maple",
    "2 apparent providers",
    "B and C · A carrier name",
    "Subtotals for known work",
  ]);
  assert.ok(markup.indexOf("disputed the offer") < markup.indexOf("$"));
  hasInOrder(shown, [
    "B quotes $570.00 less than A",
    "B’s subtotal is $80.00–$530.00 higher",
    "Binding",
    "Quote · $4,850.00",
    "Deposit requested · $0.00",
    "Non-binding",
    "Quote · $4,280.00",
    "Smaller truck or shuttle · $650.00–$1,100.00",
    "$4,930.00–$5,380.00",
    "Deposit requested · $900.00",
    "1 excluded · Disassembly",
    "1 unpriced or unclear · Elevator",
    "Quote · $4,020.00",
    "3 unpriced or unclear",
  ]);
  assert.ok(!markup.includes("<table"));
  assert.equal(markup.match(/data-act="threePair"/g).length, 3);
  assert.equal(markup.match(/data-act="threeOriginal"/g).length, 3);
  const style = readFileSync(new URL("../src/three.css", import.meta.url), "utf8");
  assert.match(style, /@container \(min-width: 39rem\)/);
  assert.match(style, /@container \(max-width: 14rem\)/);
  assert.match(style, /overflow-wrap: anywhere/);
  const noSelection = apply(book, "choose", {});
  assert.match(present(noSelection), /No offer selected for planning/);
});

test("B2055–2063, B2073 • item agreements, dates and services leave private text in the originals", () => {
  const book = sample();
  book.items[0].label = "Secret piano";
  book.items[0].room = "South private room";
  book.offers[1].terms.terms = "Request <i>private</i> notebook";
  book.bookings[0].label = "Private concierge";
  const data = reopen(book);
  const text = present(data),
    shown = plain(text);
  assert.doesNotMatch(
    text,
    /Secret piano|South private|private|concierge|Freight elevator|<i>|206-555/i,
  );
  hasInOrder(shown, [
    "Loose item lines matching all three · 0 of 4",
    "Different on at least one · 3",
    "Still unchecked · 1",
    "planned box counts differ",
    "4 of 4 match",
    "40 quoted · 40 planned",
    "1 omitted",
    "1 short",
    "1 above list",
    "1 unchecked",
    "30 quoted · 50 planned",
    "4 unchecked",
  ]);
  hasInOrder(shown, [
    "Elevator access",
    "Included",
    "Unchecked",
    "Smaller truck or shuttle",
    "Extra · $650",
    "Disassembly",
    "Excluded",
    "Check booked access against the full dates on B, C",
    "Mar 12",
    "Mar 14",
  ]);
  const cold = copies("delivery", 5);
  cold.offers[1].terms.total = null;
  cold.offers[2].terms.total = { amountCents: 0, currency: "USD" };
  const copy = reopen(cold);
  const chosen = T.start(copy);
  assert.equal(chosen.ids[2], copy.offers[3].id);
  const other = plain(present(copy, T.replace(copy, chosen, "C", copy.offers[2].id)));
  assert.ok(other.includes("Base price missing"));
  assert.ok(other.includes("Check the zero total"));
  assert.ok(other.includes("No loose items to compare yet"));
  assert.ok(!other.includes("quotes $"));
});

test("B2041–2048 • sort a reported denial before a discrepancy and preserve all simultaneous money concerns", () => {
  const b = sample();
  const first = b.offers[0];
  first.terms.cashOnly = true;
  first.terms.blankFields = true;
  first.terms.deposit = { currency: "USD", amountCents: 721000 };
  b.checks.push(
    E.make({
      offerId: first.id,
      subject: "company",
      result: "discrepancy",
      source: "fmcsa",
      registeredName: "Example Business",
      registration: "USDOT 0000009",
    }),
  );
  const text = plain(present(reopen(b)));
  hasInOrder(text, [
    "Review carrier check · Offer #2",
    "Review company check · Offer #1",
    "deposit exceeds",
    "cash-only",
    "blank fields",
    "Subtotals for known work",
  ]);
  const delivery = copies("delivery", 3);
  delivery.offers[2].terms.identifier = "HG88888";
  const other = plain(present(reopen(delivery)));
  hasInOrder(other, [
    "One earlier receipt was left out",
    "Between offers #1 and #3",
    "The registration changed",
    "Confirm credits",
    "Subtotals for known work",
  ]);
});

test("B2034, B2042–2044, B2065–2069, B2074–2075, B2078 • a third offer, new carrier, evidence, recheck and private draft in the built file", async () => {
  const book = sample(),
    a = await compareApp(book),
    id = (n) => book.offers[n - 1].id;
  const original = a.root.innerHTML;
  await a.hit(a.control("bidPair"));
  await a.press("bidSwap");
  await a.press("threeAdd");
  assert.deepEqual(a.order(), [2, 1, 3].map(id));
  assert.ok(a.text().includes("Back to two offers"));
  assert.equal(a.field("A").options.length, 2);
  assert.ok(!a.field("A").options.includes(id(3)));
  await a.choose("A", id(4));
  assert.deepEqual(a.order(), [4, 1, 3].map(id));
  assert.equal(a.focus.at(-1)[0], "threeA");
  assert.ok(a.dialog.querySelector("#three-options").open);
  const announcement = a.dialog.querySelector("#three-status").textContent;
  assert.ok(announcement.includes("A · #4"));
  assert.ok(announcement.includes("disputed the offer"));
  await a.press("concern");
  assert.ok(a.text().includes("Review carrier check · Offer #2"));
  assert.ok(a.text().includes("Later · Offer #4"));
  await a.press("concernCheck");
  assert.ok(a.text().includes("Check the carrier"));
  await a.press("close");
  assert.deepEqual(a.order(), [4, 1, 3].map(id));
  await a.choose("A", id(2));
  await a.press("threePair", "AC");
  assert.match(a.text(), /A · #2/);
  assert.match(a.text(), /B · #3/);
  assert.ok(!a.text().includes("Add a third offer"));
  assert.ok(a.text().includes("Offer #3 is B here and C in the three-offer review."));
  await a.press("bidSwap");
  await a.press("bidQuestions", id(2));
  assert.ok(a.text().includes("Questions · B · #2"));
  assert.ok(!a.text().includes("in the three"));
  assert.ok(a.text().includes("$4,280.00"));
  assert.doesNotMatch(a.text(), /Fictional|\$4,850|\$4,020|Sample note|Pine room/);
  await a.press("close");
  assert.match(a.text(), /B · #2/);
  assert.ok(a.text().includes("Back to three offers"));
  await a.dialog.send("cancel");
  assert.deepEqual(a.order(), [2, 1, 3].map(id));
  await a.press("threePair", "BC");
  await a.press("bidFull", id(1));
  assert.ok(a.text().includes("Questions · A · #1"));
  assert.ok(!a.text().includes("$4,020"));
  await a.press("close");
  await a.press("close");
  assert.deepEqual(a.order(), [2, 1, 3].map(id));
  await a.press("close");
  assert.match(a.text(), /A · #2/);
  assert.match(a.text(), /B · #1/);
  assert.ok(a.text().includes("Add a third offer"));
  await a.press("close");
  assert.equal(a.dialog.open, false);
  assert.equal(a.root.innerHTML, original);
  assert.equal(a.files.length, 0);
});

test("B2065, B2067–2070, B2076, B2078 • all pairs, changed versions and the exact original in a long history", async () => {
  const data = copies("bids"),
    a = await compareApp(data),
    id = (n) => data.offers[n - 1].id;
  const before = a.root.innerHTML;
  await a.start();
  await a.choose("B", id(34));
  await a.choose("C", id(12));
  assert.deepEqual(a.order(), [1, 34, 12].map(id));
  for (const [key, i, j] of [
    ["AB", 1, 34],
    ["BC", 34, 12],
    ["AC", 1, 12],
  ]) {
    await a.press("threePair", key);
    assert.ok(a.text().includes(`A · #${i}`));
    assert.ok(a.text().includes(`B · #${j}`));
    await a.press("close");
    assert.deepEqual(a.order(), [1, 34, 12].map(id));
  }
  await a.press("threeOriginal", id(34));
  assert.equal(a.dialog.open, false);
  assert.equal(a.root.innerHTML, before);
  assert.deepEqual(a.focus.at(-1), [`offer-${id(34)}`, true, true]);
  assert.ok(a.panel(34).body.innerHTML.includes("Check a new agreement"));
  assert.ok(!a.panel(12).open);
  assert.ok(!a.panel("table").open);
});

test("B2038, B2039, B2070–2073 • stale, duplicate, hidden, covered and forged choices never fire or print", async () => {
  const data = sample(),
    a = await compareApp(data),
    id = (n) => data.offers[n - 1].id;
  const start = a.control("threeStart");
  await a.start();
  const hidden = a.field("C"),
    b = a.button("threeOriginal", id(2)),
    pair = a.button("threePair", "AB");
  const evidence = a.button("concern");
  const before = a.text();
  hidden.value = id(4);
  await a.dialog.send("change", hidden);
  assert.equal(a.text(), before);
  hidden.value = id(3);
  a.dialog.querySelector("#three-options").open = true;
  hidden.value = id(2);
  await a.dialog.send("change", hidden);
  assert.equal(hidden.value, id(3));
  assert.ok(a.error.textContent.includes("three different offers"));
  await a.choose("C", id(4));
  const changed = a.text();
  hidden.value = id(3);
  await a.dialog.send("change", hidden);
  for (const old of [start, b, pair, evidence]) await a.hit(old);
  assert.equal(a.text(), changed);
  const wrong = a.button("threePair", "BC");
  wrong.dataset.id = "AB";
  await a.hit(wrong);
  const select = a.field("B");
  select.name = "threeC";
  select.value = id(3);
  await a.dialog.send("change", select);
  assert.equal(a.text(), changed);
  const other = a.document.querySelector("#quote-math");
  other.open = true;
  await a.press("threePair", "AC");
  await a.choose("A", id(3));
  assert.equal(a.text(), changed);
  other.open = false;
  await a.window.send("beforeprint");
  assert.match(a.printer.innerHTML, /pocket checklist/);
  assert.doesNotMatch(a.printer.innerHTML, /Fictional|4,280|Ferry|Juniper|disputed the offer/);
  await a.window.send("afterprint");
  await a.dialog.send("cancel");
  assert.ok(!a.dialog.open);
  const another = sample();
  another.offers[0].terms.vendor = "Independent Example";
  await a.load(another);
  await a.hit(start);
  assert.equal(a.dialog.open, false);
  await a.start();
  await a.hit(b);
  await a.hit(evidence);
  assert.ok(a.dialog.open);
  assert.ok(a.text().includes("Independent Example"));
  assert.equal(a.files.length, 0);
});

test("B2055–2062 • service and loose counts outside current needs do not inflate the comparison", () => {
  const b = sample();
  for (const end of ["origin", "destination"]) b.worksheets.needs[0][end].truck = "suitable";
  b.items[2].disposition = "donate";
  b.items[2].packed = false;
  const updated = reopen(b);
  const r = T.review(updated, T.start(updated));
  assert.equal(r.sides[1].scope.subtotal, "$4,280.00");
  assert.deepEqual(
    r.matches.map((p) => p.flip),
    [null, null, null],
  );
  assert.deepEqual(r.loose, { same: 0, different: 2, unchecked: 1 });
  const panel = plain(present(updated));
  assert.ok(panel.includes("Some service terms are outside the subtotal"));
  assert.ok(panel.includes("Smaller truck or shuttle"));
  assert.ok(!panel.includes("650.00"));
  assert.ok(panel.includes("1 outside list"));
});

test("B2045–2046, B2073 • long names, missing carrier, role conflict and original check status", () => {
  const b = sample();
  b.offers[0].terms.vendor = `${"S".repeat(153)} & Sons`;
  b.offers[0].terms.carrier = "Fictional Substitute";
  b.offers[2].terms.role = "unknown";
  b.offers[2].terms.carrier = null;
  const validated = reopen(b);
  const markup = present(validated);
  assert.ok(markup.includes("&amp; Sons"));
  const shown = plain(markup);
  assert.ok(shown.includes("Also names · Fictional Substitute"));
  assert.ok(shown.includes("Carrier not named"));
  assert.ok(shown.includes("Role unknown"));
  assert.ok(shown.includes("Company check · Not checked"));
  assert.ok(shown.includes("Carrier check · Check the discrepancy"));
});

test("B2065–2067, B2070 • changing a pair does not change the three original letters", async () => {
  const b = sample(),
    a = await compareApp(b);
  await a.start();
  await a.press("threePair", "AC");
  const both = a.dialog.querySelector("#f-bidB");
  both.value = b.offers[3].id;
  await a.dialog.send("change", both);
  assert.match(a.text(), /Offer #4 is outside your three-offer review/);
  await a.press("close");
  assert.deepEqual(
    a.order(),
    b.offers.slice(0, 3).map((o) => o.id),
  );
  await a.press("threePair", "BC");
  const first = a.text();
  both.value = b.offers[0].id;
  await a.dialog.send("change", both);
  assert.equal(a.text(), first);
  await a.press("close");
  await a.press("threeTop");
  assert.equal(a.focus.at(-1)[0], "sheet-title");
  await a.press("close");
  assert.equal(a.dialog.open, false);
  assert.equal(a.focus.at(-1)[0], "threeStart");
});
