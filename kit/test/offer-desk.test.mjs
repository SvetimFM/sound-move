import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as Desk from "../src/offerdesk.mjs";
import * as U from "../src/ui.mjs";
import { apply, reopen, sheet, show } from "./helpers.mjs";

const sample = (key) =>
  E.parseBytes(readFileSync(new URL(`../samples/${key}.json`, import.meta.url)));
const bookOf = (count) => {
  const b = sample("delivery");
  while (b.offers.length < count)
    b.offers.push(
      E.make({ terms: { ...b.offers[0].terms }, kind: "agreed", baselineId: b.offers.at(-1).id }),
    );
  return E.validate(b);
};

// Count only navigable markup, excluding descendants of closed details.
// Validate the keyboard count separately using a real Safari window.
function order(book) {
  const h = show(book, "movers").split("<h1")[1].split("</h1>")[1];
  const disclosures = [],
    steps = [],
    records = [];
  for (const tag of h.match(/<\/?(?:details|summary|article|button|select|input|a)\b[^>]*>/gi)) {
    if (tag.startsWith("<details")) disclosures.push(/\sopen\b/.test(tag) ? "open" : "summary");
    if (tag.startsWith("</details")) {
      disclosures.pop();
      continue;
    }
    if (disclosures.includes("closed")) continue;
    if (tag.startsWith("</summary") && disclosures.at(-1) === "summary")
      disclosures[disclosures.length - 1] = "closed";
    else if (tag.startsWith("<article") && tag.includes('id="offer-')) {
      const o = book.offers.find((x) => tag.includes(`offer-${x.id}`));
      assert.ok(o);
      records.push({ id: o.id, after: steps.length });
    } else if (/^<(?:summary|button|select|input|a)\b/.test(tag)) steps.push(tag);
  }
  return {
    records,
    steps,
    count: steps.length,
    to: (key, id) => {
      const i = steps.findIndex(
        (x) => x.includes(`data-act="${key}"`) && (!id || x.includes(`data-id="${id}"`)),
      );
      return i < 0 ? Infinity : i + 1;
    },
  };
}

for (const count of [2, 40]) {
  test(`a selected delivery agreement among ${count} versions is reached before other tools`, () => {
    const b = bookOf(count),
      raw = E.serialize(b),
      metrics = order(b);
    assert.equal(metrics.records[0].id, b.selected);
    assert.equal(metrics.records.length, count);
    assert.ok(metrics.records[0].after <= 3, String(metrics.records[0].after));
    assert.ok(metrics.to("check", b.selected) <= 5, String(metrics.to("check", b.selected)));
    assert.ok(metrics.to("offer", b.selected) <= 8, String(metrics.to("offer", b.selected)));
    assert.ok(metrics.to("bidPair") <= 3);
    assert.ok(metrics.to("offer", null) <= 3);
    assert.ok(metrics.to("findOffer") <= 3);
    assert.equal(metrics.to("remove"), Infinity);
    assert.equal(E.serialize(b), raw);
  });
}
test("a proposal can lead without becoming a selected or payable version", () => {
  const b = sample("bids");
  b.selected = null;
  const last = b.offers.at(-1);
  assert.equal(last.kind, "proposed");
  const page = show(b, "movers");
  assert.match(page, /No offer selected/);
  assert.equal(order(b).records[0].id, last.id);
  assert.ok(!page.includes(`data-act="choose" data-id="${last.id}"`));
  assert.ok(page.includes(`data-act="offer" data-id="${last.id}"`));
  assert.ok(!sheet("entry", b, "payment").includes(last.id));
  assert.throws(() => apply(b, "choose", {}, last.id));
  assert.equal(reopen(b).selected, null);
});

const examples = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/offer-search.json", import.meta.url), "utf8"),
);
function searchBook() {
  const b = E.blank();
  b.profile.method = "professional";
  b.offers = examples.offers.map((t) =>
    E.make({
      kind: "agreed",
      terms: {
        ...E.terms(t.vendor),
        ...t,
        role: t.carrier ? "broker" : "carrier",
        total: E.amount(95000),
        terms: "Private note 2065550148",
      },
      baselineId: null,
    }),
  );
  b.selected = b.offers[examples.selected - 1].id;
  return E.validate(b);
}
test("look up displayed business details only, using the same names and offer numbers as the phone", () => {
  const b = searchBook(),
    initial = E.serialize(b);
  const chosen = E.chosen(b);
  assert.equal(Desk.order(b)[0], chosen);
  const d = Desk.sheet(b);
  assert.doesNotMatch(U.content(d.body), /Private note|2065550148/);
  assert.equal(examples.queries.length, 45);
  for (const { text, positions } of examples.queries) {
    const result = Desk.matches(b, text);
    assert.deepEqual(
      result.map((o) => b.offers.indexOf(o) + 1),
      positions,
      text,
    );
    for (const o of result) {
      const n = String(b.offers.indexOf(o) + 1);
      assert.equal(Desk.destination(b, d.offerSearch, o.id, n, text), `offer-${o.id}`);
    }
  }
  assert.equal(Desk.matches(b, "").length, 12);
  assert.deepEqual(Desk.matches(b, "  "), Desk.order(b));
  assert.equal(E.serialize(b), initial);
});
test("the search button carries the current move, permanent ID and original position", () => {
  const b = searchBook(),
    s = Desk.sheet(b).offerSearch,
    o = b.offers[11];
  assert.equal(Desk.destination(b, s, o.id, "12", "#2"), null);
  assert.equal(Desk.destination(b, s, o.id, "2", "#12"), null);
  assert.equal(Desk.destination(b, s, o.id, "12", "#12"), `offer-${o.id}`);
  assert.equal(Desk.destination(reopen(b), s, o.id, "12", "#12"), null);
  const switched = apply(b, "choose", {}, b.offers[0].id);
  assert.equal(Desk.destination(switched, s, o.id, "12", "#12"), null);
  const removed = apply(b, "remove", {}, b.offers[0].id, "offers");
  assert.equal(Desk.destination(removed, s, o.id, "12", "#12"), null);
  assert.equal(Desk.matches(removed, "#11")[0].id, o.id);
  assert.equal(Desk.matches(removed, "#1")[0].id, b.selected);
  assert.match(sheet("remove", b, o.id, "offers"), /#12 · Ferry Company/);
  b.offers.reverse();
  assert.equal(Desk.destination(b, s, o.id, "12", "#12"), null);
});
test("separate controls remain available to find companies, check offers and compare the same needs", () => {
  const initial = show(E.blank(), "movers");
  assert.match(initial, /Add a quote/);
  assert.match(initial, /Find movers &amp; start a list/);
  assert.match(initial, /Read an agreement/);
  assert.doesNotMatch(initial, /data-act="choose"|data-act="findOffer"|data-act="bidPair"/);
  const b = sample("bids"),
    h = show(b, "movers");
  for (const key of ["checkMover", "checkMath", "access", "estimateRequest", "compare", "print"])
    assert.ok(h.includes(`data-act="${key}"`), key);
  assert.match(h, /Shortlist/);
  assert.match(h, /apparent provider/);
  assert.match(h, /Side by side/);
  assert.match(h, /First|Estimate/);
  const numbers = order(b).records.map((row) => b.offers.findIndex((o) => o.id === row.id) + 1);
  assert.deepEqual(numbers, [1, 4, 3, 2]);
  for (const [i, o] of b.offers.entries()) {
    const article = h.split(`id="offer-${o.id}"`)[1].split("</article>")[0];
    const label = `Offer #${i + 1}`;
    assert.ok(article.includes(label));
    assert.ok(article.includes(`id="history-${o.id}"`));
    assert.ok(article.indexOf('data-act="remove"') > article.indexOf(`id="history-${o.id}"`));
    for (const key of [
      "check",
      "questions",
      "scope",
      "offer",
      "readOffer",
      "bidPair",
      "paymentHelp",
    ])
      assert.ok(article.includes(`data-act="${key}" data-id="${o.id}"`), key);
    assert.ok(article.includes(`Remove offer #${i + 1}`));
    if (i === 1 || i === 3) {
      assert.ok(article.indexOf('data-act="concern"') > 0);
      assert.ok(article.indexOf('data-act="concern"') < article.indexOf(`id="open-${o.id}"`));
    }
  }
  for (const key of ["Record check", "Recheck", "Revise by hand"]) assert.ok(h.includes(key));
});
test("a long name and matching private numbers never escape through the result list", () => {
  const b = bookOf(40);
  const t = b.offers[18].terms;
  t.vendor = "Sample & Pacific ".repeat(7).trim();
  t.terms = "Special code for the household";
  t.carrier = "Transfer <special>";
  const { body } = Desk.sheet(b);
  const html = U.content(body);
  assert.doesNotMatch(html, /Special code|Transfer <special>|undefined/);
  assert.match(html, /Sample &amp; Pacific/);
  assert.match(html, /Transfer &lt;special&gt;/);
  assert.equal(Desk.matches(b, "special code").length, 0);
  assert.deepEqual(Desk.matches(b, "#19"), [b.offers[18]]);
  assert.equal(Desk.matches(b, "#40")[0].id, b.offers.at(-1).id);
  assert.equal(Desk.matches(b, "#41").length, 0);
});

test("selection compares two receipts, fixed days and a changed job without rewriting money or accepting terms", () => {
  let b = sample("delivery");
  const first = b.offers[0],
    prior = E.chosen(b),
    before = E.serialize(b);
  const preview = sheet("choose", b, first.id);
  for (const term of [
    "After this change",
    "Current plan",
    "#1 · Fictional Ferry",
    "#2 · Fictional Ferry",
    "$250.00",
    "$200.00",
    "Timeline",
    "New payments",
    "past payments stay on file",
  ])
    assert.ok(preview.includes(term), term);
  assert.equal(E.serialize(b), before);
  const switched = apply(b, "choose", {}, first.id);
  assert.equal(switched.selected, first.id);
  for (const key of ["checks", "bookings", "offers", "entries"])
    assert.deepEqual(switched[key], b[key]);
  assert.equal(E.balance(switched).linked, 25000);
  const clearing = sheet("choose", switched);
  assert.match(clearing, /No offer selected/);
  assert.match(clearing, /Future charges start without a link/);
  b = apply(switched, "choose", {});
  assert.equal(b.selected, null);
  assert.equal(b.profile.method, "professional");
  assert.equal(E.balance(b).linked, 0);
  assert.equal(E.balance(b).paid, 20000);
  assert.throws(() => apply(b, "choose", {}, prior.id.slice(2)));
  b.profile.method = "rental";
  b.profile.deliveryOn = null;
  b.offers[0].terms.delivery = E.windowOf("2027-05-16", "2027-05-18");
  const hire = sheet("choose", b, first.id);
  assert.match(hire, /will change to Hire movers/);
  assert.match(hire, /Current method · Rent a truck/);
  assert.ok(hire.includes(E.when("2027-05-16", "2027-05-18")));
  assert.equal(apply(b, "choose", {}, first.id).profile.method, "professional");
});
test("offer concerns survive switching and date conflicts show before the decision", () => {
  const b = sample("bids");
  const bad = b.offers[3];
  const denial = E.offerReview(b, bad).alert.summary;
  b.profile.pickupOn = "2029-05-17";
  b.profile.deliveryOn = "2029-05-19";
  assert.ok(
    show(b, "movers").indexOf('id="needs"') < show(b, "movers").indexOf(`id="offer-${bad.id}"`),
  );
  const offer = b.offers[1];
  const projected = { ...b, selected: offer.id };
  const preview = sheet("choose", b, offer.id);
  assert.ok(preview.includes(E.handoff(b, offer).concerns[0]));
  assert.ok(E.conflicts(projected).length > 0);
  for (const issue of E.conflicts(projected)) assert.ok(preview.includes(issue), issue);
  const away = sheet("choose", projected, b.offers[0].id);
  const concern = E.handoff(b, offer).concerns[0];
  assert.ok(away.includes(concern));
  assert.ok(away.indexOf(concern) > away.indexOf("Current plan"));
  assert.ok(preview.indexOf(concern) < preview.indexOf("Current plan"));
  const article = show(b, "movers").split(`id="offer-${bad.id}"`)[1].split("</article>")[0];
  assert.equal(article.split(denial).length, 2);
});

test("unanswered questions are distinct from actual changes, even for two identical prices", () => {
  const b = sample("delivery"),
    h = show(b, "movers");
  assert.match(h, /Revises #1 · No changes in recorded fields/);
  assert.match(h, /Compare with #1 · Fictional Ferry/);
  assert.doesNotMatch(h, /Changes from #1|Start before you have a quote/);
  assert.match(h, /In your plan · #2 · Agreed terms<\/span> <time datetime="\d{4}-\d{2}-\d{2}">/);
  assert.match(h, /Recorded differences \(0\)/);
  const stress = bookOf(40);
  stress.offers[1].terms.vendor = "Evergreen".repeat(14);
  stress.offers[1].terms.total = null;
  const valid = E.validate(stress);
  assert.ok(show(valid, "movers").includes(stress.offers[1].terms.vendor));
  assert.ok(U.content(Desk.sheet(valid).body).includes(stress.offers[1].terms.vendor));
  assert.match(show(valid, "movers"), /Revises #1 · 2 recorded changes/);
  assert.match(show(valid, "movers"), /Not stated/);
  assert.match(show(valid, "movers"), /Changes from #1/);
});
