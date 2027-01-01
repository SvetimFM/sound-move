import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as Desk from "../src/offerdesk.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { apply, reopen } from "./helpers.mjs";
import { copies, displayed, measure, visibleCaution } from "./long-offers.mjs";

const article = (markup, offer) => markup.split(`id="offer-${offer.id}"`)[1].split("</article>")[0];
const quote = (text) => U.content(U.html`${text}`);

test("B2007, B2008, B2012–2016 • bound the first render and keep all four-bid actions and every comparison cell", () => {
  for (const [name, n, per] of [
    ["delivery", 2, 22],
    ["bids", 4, 25],
    ["delivery", 5, 22],
    ["delivery", 12, 22],
    ["delivery", 40, 22],
    ["bids", 40, 25],
  ]) {
    const book = copies(name, n);
    const before = E.serialize(book);
    const markup = displayed(book);
    const list = measure(markup);
    const ordinary = name === "delivery";
    assert.equal(list.articles, n);
    assert.equal(list.concerns, ordinary ? 0 : n - 2);
    assert.equal(list.panels, n <= 4 ? n : 1);
    assert.equal(list.cells, n <= 4 ? per * n : 0);
    assert.ok(list.controls < (ordinary ? 145 : 190), list.controls);
    assert.ok(list.stops <= (ordinary ? 75 : 113), list.stops);
    assert.ok(list.bytes < (ordinary ? 120000 : 180000), list.bytes);
    const full = n <= 4 ? markup : displayed(book, true);
    const loaded = measure(full);
    assert.equal(loaded.panels, n);
    assert.equal(loaded.cells, per * n);
    assert.equal(loaded.concerns, list.concerns);
    assert.ok(full.includes("Every offer in entry order"));
    assert.ok(full.includes("A deposit isn’t added again"));
    assert.ok(full.includes("Not stated"));
    const columns = [...full.matchAll(/<th scope="col">(\d+)\./g)].map((x) => Number(x[1]));
    assert.deepEqual(
      columns,
      book.offers.map((_, i) => i + 1),
    );
    assert.equal(E.serialize(book), before);
  }
});

test("B2008–2011, B2017, B2019 • verify labels, receipts, proposals, evidence and actions on each version", () => {
  const b = copies("bids"),
    h = displayed(b),
    full = displayed(b, true);
  const ordered = [...h.matchAll(/<article id="offer-([^"]+)"/g)].map((x) => x[1]);
  assert.deepEqual(ordered, [
    b.selected,
    ...b.offers
      .slice(1)
      .reverse()
      .map((o) => o.id),
  ]);
  for (const [i, o] of b.offers.entries()) {
    const info = E.offerReview(b, o);
    const cold = article(h, o),
      expanded = article(full, o);
    const values = [
      `Offer #${i + 1}`,
      E.OFFER[o.kind],
      o.terms.vendor,
      E.ROLE[o.terms.role],
      o.terms.identifier,
      o.terms.carrier,
      E.priceText(o.terms.total),
      E.dayName(E.dayLocal(new Date(o.occurredAt))),
    ].filter(Boolean);
    for (const v of values) assert.ok(cold.includes(quote(v)), v);
    assert.ok(cold.includes(i === 0 ? "<h2>" : "<h3>"));
    if (info.alert) {
      assert.ok(cold.includes(quote(info.alert.summary)));
      assert.ok(cold.includes(`data-act="concern" data-id="${o.id}"`));
      assert.ok(cold.indexOf('data-act="concern"') < cold.indexOf(`id="open-${o.id}"`));
    }
    if (o.baselineId)
      assert.ok(cold.includes(`Revises #${b.offers.findIndex((x) => x.id === o.baselineId) + 1}`));
    if (info.flags.length) assert.ok(cold.includes(quote(info.flags[0])));
    for (const flag of info.flags) assert.ok(expanded.includes(quote(flag)), flag);
    if (i > 0) {
      assert.doesNotMatch(cold, /data-act="(?:choose|offer|remove|check)"/);
      assert.ok(expanded.includes(U.content(P.earlierVersion(b, o, visibleCaution(h, o.id)))));
      assert.ok(expanded.includes(`data-act="check" data-id="${o.id}" data-extra="carrier"`));
    }
    assert.equal(
      expanded.includes(`data-act="choose" data-id="${o.id}"`),
      i !== 0 && o.kind !== "proposed",
    );
    for (const key of [
      "check",
      "offer",
      "scope",
      "readOffer",
      "questions",
      "bidPair",
      "paymentHelp",
      "remove",
    ]) {
      const button = `data-act="${key}" data-id="${o.id}"`;
      assert.ok(expanded.includes(button), button);
      if (key === "remove")
        assert.ok(expanded.indexOf(button) > expanded.indexOf(`id="history-${o.id}"`));
    }
  }
  const other = apply(b, "choose", {}, b.offers[2].id);
  assert.ok(displayed(other).includes("In your plan · #3"));
  const empty = apply(other, "choose", {});
  assert.ok(displayed(empty).includes("No offer selected. Showing the newest entry."));
  assert.match(article(displayed(empty), b.offers[39]), /class="version-work"/);
  assert.equal(reopen(empty).selected, null);
  const carrier = copies("delivery", 5);
  const late = carrier.offers.at(-1);
  late.terms.identifier = "HG00044";
  const warning = E.receipts(carrier, late.id).warning;
  assert.ok(warning);
  const record = article(displayed(reopen(carrier)), late);
  assert.ok(record.includes(quote(warning)));
  assert.ok(record.indexOf(quote(warning)) < record.indexOf(`id="open-${late.id}"`));
  assert.match(record, /1 recorded change/);
});

test("B2026–2028 • long names and angle brackets stay text, notes stay out of collapsed headers", () => {
  const b = copies("delivery", 12),
    o = b.offers[2];
  o.terms.vendor = `${"S".repeat(79)} <a> & Sons`;
  assert.throws(() => reopen(b), /business names/);
  o.terms.vendor = `${"S".repeat(153)} & Sons`;
  o.terms.total = null;
  o.terms.terms = "<a>Ask my sister at the back entrance</a>";
  const data = reopen(b);
  const before = E.serialize(data);
  const cold = article(displayed(data), o);
  assert.ok(cold.includes("Not stated"));
  assert.ok(cold.includes(quote(o.terms.vendor)));
  assert.doesNotMatch(cold, /<a>|Ask my sister/);
  const expanded = article(displayed(data, true), o);
  assert.ok(expanded.includes(quote(o.terms.terms)));
  assert.doesNotMatch(expanded, /<a>/);
  assert.equal(E.serialize(data), before);
});

test("B2024, B2030 • the right earlier offer on a full thousand-piece list", () => {
  const b = copies("delivery");
  for (let i = 1; i <= 1000; i++) {
    b.items.push(
      E.make({
        number: i,
        label: `Line ${i}`,
        room: "Bedroom",
        type: i % 3 ? "item" : "box",
        fragile: false,
        packed: false,
        disposition: "move",
      }),
    );
  }
  const book = reopen(b);
  assert.equal(book.items.length, 1000);
  const search = Desk.sheet(book).offerSearch;
  const id = book.offers[11].id;
  assert.equal(Desk.destination(book, search, id, "2", "#2"), null);
  assert.equal(Desk.destination(book, search, id, "12", "#12"), `offer-${id}`);
  const h = displayed(book);
  assert.equal(measure(h).panels, 1);
  assert.ok(article(h, book.offers[11]).includes('data-version="12"'));
  const earlier = U.content(P.earlierVersion(book, book.offers[11]));
  assert.ok(earlier.includes(`data-act="scope" data-id="${id}"`));
  assert.ok(earlier.includes("667"));
  assert.ok(!earlier.includes("Line 999"));
  const table = U.content(P.comparison(book));
  assert.equal((table.match(/667 unchecked/g) ?? []).length, 40);
});

test("B2011 • a changed first warning is never skipped when the resident reopens a version", () => {
  const book = copies("delivery", 5),
    offer = book.offers[0];
  const current = visibleCaution(displayed(book), offer.id);
  const first = E.offerReview(book, offer).flags[0];
  assert.ok(first && current.includes(first));
  const matching = U.content(P.earlierVersion(book, offer, current));
  const changed = U.content(P.earlierVersion(book, offer, "A different check was here"));
  const item = quote(first);
  assert.ok(!matching.includes(`<li>${item}</li>`));
  assert.ok(changed.includes(`<li>${item}</li>`));
});
