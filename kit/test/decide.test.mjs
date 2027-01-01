import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as BidView from "../src/bidview.mjs";
import * as Decide from "../src/decide.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as S from "../src/scope.mjs";
import * as U from "../src/ui.mjs";
import { apply, reopen } from "./helpers.mjs";
import { movingBids } from "./movingBids.mjs";

const file = readFileSync(
  new URL("../../schemas/vectors/seattle-bids.json", import.meta.url),
  "utf8",
).trim();
const example = () => E.parseBook(file);
const read = (book, i, j) => Decide.pair(book, { a: book.offers[i].id, b: book.offers[j].id });
test("the same Seattle to Portland copy drives browser forms, the portable reader and a real store import", () => {
  assert.equal(movingBids(), file);
  assert.deepEqual(
    JSON.parse(movingBids(true)),
    JSON.parse(readFileSync(new URL("../samples/bids.json", import.meta.url), "utf8")),
  );
  assert.doesNotMatch(file, /555-0133/);
  const book = example(),
    ids = book.offers.map((o) => o.id),
    before = E.serialize(book);
  const selected = Decide.start(book);
  assert.deepEqual(selected, { a: ids[0], b: ids[1] });
  const p = Decide.pair(book, selected);
  assert.equal(p.disputed, true);
  assert.deepEqual(
    p.next.map((x) => x.kind),
    ["dispute", "identity", "access"],
  );
  assert.equal(p.next[0].source, ids[1]);
  assert.match(p.next[0].detail, /Fictional Ferry.*payee/);
  assert.ok(p.b.handoff.parties[0].fromFile && !p.b.handoff.parties[0].current);
  assert.deepEqual(p.a.access, []);
  assert.match(p.b.access[0], /elevator.*Mar 12.*14, 2027/);
  assert.equal(p.difference.quoted, -57000);
  assert.deepEqual(p.difference.known, [8000, 53000]);
  assert.equal(p.difference.reverses, true);
  assert.equal(p.providers.groups.length, 2);
  assert.equal(p.providers.repeated, 1);
  assert.deepEqual([...p.providers.outside], [[ids[3], "proposed"]]);
  assert.equal(p.providers.common(ids[1], ids[2]), "carrier");
  assert.equal(p.providers.common(ids[1], ids[3]), "revision");
  assert.equal(p.b.counts, "0 of 4 match · 1 omitted · 1 short · 1 above list · 1 unchecked");
  assert.equal(p.b.serviceStatus, "1 excluded · 1 unpriced or unclear");
  assert.equal(p.b.boxes, "30 quoted · 50 planned");
  assert.equal(p.a.boxes, "40 quoted · 40 planned");
  assert.deepEqual(
    p.lines.map((l) => [l.a, l.b, l.expected]),
    [
      [5, 3, 5],
      [1, 0, 1],
      [1, 2, 1],
      [1, null, 1],
    ],
  );
  assert.equal(p.b.questions.length, 3);
  assert.match(p.b.draft, /\$650.00–\$1,100.00/);
  for (const side of [p.a, p.b]) {
    assert.doesNotMatch(
      side.draft,
      /Fictional|Pine room|chair|lamp|piano|Sample note|disputed|payee\.$|MC |USDOT|Freight elevator|555-0133/i,
    );
    assert.ok(side.draft.includes(E.priceText(side.offer.terms.total)));
    assert.ok(!side.draft.includes(side === p.a ? "4,280" : "4,850"));
  }
  for (let i = 0; i < 12; i++) {
    const swap = read(book, 1, 0);
    assert.deepEqual(swap.difference.known, [-53000, -8000]);
    assert.equal(swap.a.draft, p.b.draft);
    assert.equal(swap.b.draft, p.a.draft);
  }
  assert.equal(E.serialize(book), before);
});

test("prior and related denials point to a specific record without transferring identity or resolving its call", () => {
  let book = example();
  const [a, b, c, d] = book.offers.map((o) => o.id);
  const other = read(book, 0, 2);
  assert.equal(other.next[0].label, "Possibly related · #2");
  assert.equal(other.next[0].source, b);
  assert.deepEqual(other.b.handoff.concerns, []);
  assert.equal(other.b.handoff.parties[1].check, undefined);
  assert.equal(other.related.length, 1);
  const replacement = read(book, 0, 3);
  assert.equal(replacement.b.id, d);
  assert.equal(replacement.next[0].label, "Earlier · #2");
  assert.equal(read(book, 1, 2).related.length, 0);
  assert.equal(read(book, 1, 2).common, "carrier");
  const details = {
    result: "matched",
    registeredName: "Fictional Ferry",
    registration: "USDOT 0000004",
    carrierPaper: "US DOT 0000004",
    phoneOffered: "206-555-0133",
    phoneListed: "206-555-0133",
    callback: "confirmed",
    authority: "carrier_active",
  };
  book = apply(book, "check", details, b, "carrier");
  assert.equal(read(book, 0, 2).disputed, true);
  book = apply(book, "check", { ...details, resolveConcerns: true }, b, "carrier");
  assert.equal(read(book, 0, 3).disputed, false);
  const cleared = read(book, 0, 2);
  assert.equal(cleared.disputed, false);
  assert.equal(cleared.b.handoff.parties[1].current, false);
  assert.ok(cleared.b.handoff.gaps.length);
  assert.ok(read(reopen(book), 0, 2).disputed);
  for (const invalid of [{ a, b: a }, { a, b: "missing" }, null])
    assert.throws(() => Decide.pair(book, invalid), /different/);
  assert.throws(() => Decide.preview(book, { a, b }, c), /Choose/);
  assert.equal(Decide.start(E.blank()), null);
});

test("an empty value, typed fallback, same day next year and outsize deposit remain distinct", () => {
  const book = E.blank();
  book.profile.toState = "WA";
  for (const year of ["2027", "2028"]) {
    const t = {
      ...E.terms("Sample Rain"),
      total: E.amount(485000),
      role: "carrier",
      deposit: E.amount(0),
      written: true,
      delivery: E.windowOf(`${year}-03-12`, `${year}-03-14`),
    };
    if (year === "2028")
      Object.assign(t, {
        carrier: "Not named",
        identifier: "Not stated",
        terms: "Not stated",
        deposit: E.amount(590000),
        blankFields: true,
        cashOnly: true,
      });
    book.offers.push(E.make({ terms: t, kind: "estimate", baselineId: null }));
  }
  const current = apply(book, "book", {
    kind: "elevator_destination",
    label: "Elevator",
    startOn: "2027-03-12",
    endOn: "2027-03-14",
  });
  const p = read(current, 0, 1);
  assert.equal(p.next[0].kind, "payment");
  assert.equal(p.b.omission, "blanks");
  assert.deepEqual(p.a.access, []);
  assert.ok(p.b.access.length);
  assert.ok(
    p.changes.some(
      (c) => c.name === "Delivery" && c.from.includes("2027") && c.to.includes("2028"),
    ),
  );
  assert.ok(p.changes.some((c) => c.name === "Deposit" && c.from === "$0.00"));
  for (const name of ["Other terms", "Registration", "Carrier"])
    assert.ok(
      p.changes.some((c) => c.name === name && c.from === "No entry" && c.to.includes("“Not")),
    );
  assert.match(p.b.handoff.gaps.join(" "), /different carriers/);
  assert.match(
    E.offerReview(current, p.b.offer).flags.join(" "),
    /deposit exceeds.*cancellation deadline/,
  );
});

test("previews go stale for dates, scope, party checks, choices, revision, load and in-place mutations", () => {
  for (const change of [
    (b) => {
      b.offers[0].terms.deposit = null;
    },
    (b) => {
      b.offers.pop();
    },
    (b) => {
      b.checks.pop();
    },
    (b) => {
      b.bookings.length = 0;
    },
    (b) => {
      b.profile.toState = "WA";
    },
    (b) => {
      b.selected = b.offers[2].id;
    },
    (b) => {
      b.items[0].label = "Changed";
    },
    (b) => {
      b.worksheets.calls.length = 0;
    },
    (b) => {
      S.scope(b, b.offers[1].id).terms.length = 0;
    },
    (b) => {
      b.worksheets.needs.length = 0;
    },
    (_b, s) => {
      s.b = s.a;
    },
  ]) {
    const book = example(),
      select = Decide.start(book),
      draft = Decide.preview(book, select, select.b);
    draft.verifyDraft(book);
    assert.throws(() => draft.verifyDraft(example()), /changed/);
    change(book, select);
    assert.throws(() => draft.verifyDraft(book), /changed/);
  }
  const book = example(),
    changed = apply(book, "access", { "need-assembly": true });
  const revised = read(changed, 0, 1);
  assert.equal(revised.b.price.extras, null);
  assert.equal(revised.difference.reverses, false);
  assert.match(revised.b.scope.findings.join(" "), /Outside your current needs/);
  assert.equal(revised.disputed, true);
});

test("forty versions and 247 pieces compare only the chosen pair, with no loop even on an invalid reference", () => {
  const book = E.parseBytes(
    readFileSync(new URL("../../schemas/vectors/seattle-counts.json", import.meta.url)),
  );
  const first = book.offers[0];
  // The 247-piece fixture records only a verbal amount. Supply the written carrier terms for this long chain.
  assert.equal(first.terms.written, false);
  first.terms = { ...first.terms, written: true, role: "carrier" };
  const peer = E.make({
    terms: {
      ...first.terms,
      vendor: "Another mover",
      identifier: null,
      carrier: null,
      role: "carrier",
      written: true,
    },
    kind: "estimate",
    baselineId: null,
  });
  book.offers.push(peer);
  let earlier = first.id;
  for (let i = 2; i < 40; i++) {
    const row = E.make({
      terms: { ...first.terms },
      kind: i % 2 ? "agreed" : "proposed",
      baselineId: earlier,
    });
    book.offers.push(row);
    earlier = row.id;
  }
  book.selected = earlier;
  const current = reopen(book),
    last = current.offers[39];
  assert.deepEqual(Decide.start(current), { a: last.id, b: peer.id });
  assert.equal(read(current, 0, 39).lines.length, 205);
  const p = read(current, 39, 1);
  assert.equal(p.a.number, 40);
  assert.equal(p.a.scope.unchecked.length, 205);
  assert.equal(p.providers.outside.size, 19);
  assert.equal(read(current, 0, 39).common, "revision");
  current.offers[0].baselineId = last.id;
  assert.equal(read(current, 0, 39).providers.groups.length, 1);
  assert.equal(read(current, 39, 1).a.omission, "reference");
});

test("any pair is a private review with two labelled selectors, case-sensitive escape boundaries and an agency for the route", () => {
  const book = example();
  const include = (string) => new RegExp(string);
  for (const [state, key] of [
    ["OR", "federal"],
    ["WA", "waDirectory"],
    ["", null],
  ]) {
    book.profile.toState = state;
    const panel = BidView.panel(book),
      sheet = U.content(F.sheet(panel));
    assert.match(sheet, /name="bidA"/);
    assert.match(sheet, /name="bidB"/);
    assert.doesNotMatch(sheet, /data-act="(?:choose|offer|check|entry|save|print|nav)"/);
    assert.ok(sheet.indexOf("payee") < sheet.indexOf("$570"));
    assert.match(sheet, /Questions for A/);
    assert.match(sheet, /Questions for B/);
    assert.match(sheet, /Different counts on 4 lines/);
    assert.ok(sheet.includes("2 apparent providers"));
    const sources = [...sheet.matchAll(/href="(.*?)"/g)]
      .map((m) => m[1])
      .filter((s) => s.startsWith("http"));
    if (key)
      assert.match(
        sources.join(" ").replaceAll("&amp;", "&"),
        include(E.LINKS[key].replace(/[?]/g, "\\?")),
      );
    else assert.equal(sources.length, 0);
    for (const url of sources)
      assert.doesNotMatch(url, /Fictional|000000|Juniper|Seattle|Portland/);
  }
  book.offers[0].terms.vendor = 'Unsafe"><img src=x>';
  book.items[0].label = "<a>Fragile</a>";
  const result = U.content(F.sheet(BidView.panel(book)));
  assert.doesNotMatch(result, /<img src=x>|<a>Fragile/);
  assert.match(result, /&lt;img src=x&gt;/);
  assert.match(result, /&lt;a&gt;Fragile/);
});

test("a fresh check expiring during an edit invalidates the question sheet", () => {
  let b = example();
  const o = b.offers[0];
  b = apply(
    b,
    "check",
    {
      result: "matched",
      registeredName: o.terms.vendor,
      registration: o.terms.identifier,
      phoneOffered: "206-555-0183",
      phoneListed: "206-555-0183",
      callback: "confirmed",
      authority: "carrier_active",
    },
    o.id,
    "company",
  );
  const date = new Date(b.checks.at(-1).occurredAt);
  const selection = Decide.start(b),
    draft = Decide.preview(b, selection, o.id, date);
  const panel = F.bidDraft(draft, selection);
  assert.ok(U.content(F.sheet(panel)).includes("Save text"));
  panel.verifyDraft(b, date);
  assert.throws(() => panel.verifyDraft(b, new Date(+date + 31 * 86400000)), /changed/);
});
