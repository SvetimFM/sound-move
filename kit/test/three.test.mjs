import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Bids from "../src/bids.mjs";
import * as Decide from "../src/decide.mjs";
import * as E from "../src/engine.mjs";
import * as T from "../src/three.mjs";
import { apply, reopen } from "./helpers.mjs";
import { copies } from "./long-offers.mjs";

const v = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/three-offers.json", import.meta.url)),
);
const bids = () => copies("bids", 4);
const usd = (amountCents) => ({ amountCents, currency: "USD" });

test("B2033–2039, B2077 • same 18 starting choices, no price or name ranking", () => {
  assert.equal(v.opening.length, 18);
  for (const { groups, outside, plan, pair, want } of v.opening) {
    const ids = [...groups].map((_, i) => i + 1);
    const providers = {
      common: (i, j) => groups[i - 1] === groups[j - 1],
      outside: new Set(outside),
    };
    const choice = T.opening(ids, plan || null, pair, providers);
    assert.deepEqual(choice ?? [], want, JSON.stringify({ groups, outside, plan, pair }));
    if (choice && !pair.length)
      assert.deepEqual(choice.slice(0, 2), Decide.initial(ids, plan || null, providers));
  }
  assert.equal(T.start(null), null);
  assert.equal(T.start(E.blank()), null);
  assert.equal(T.start(copies("delivery", 2)), null);
  const book = copies("delivery", 40),
    id = (n) => book.offers[n - 1].id;
  const before = E.serialize(book),
    initial = T.start(book);
  assert.deepEqual(initial.ids, [id(2), id(1), id(3)]);
  for (const letter of T.letters)
    for (const [i, o] of book.offers.entries()) {
      const changed = T.replace(book, initial, letter, o.id);
      const positions = ["A", "B", "C"].map((key, k) =>
        key === letter ? id(i + 1) : initial.ids[k],
      );
      assert.deepEqual(changed?.ids ?? null, new Set(positions).size === 3 ? positions : null);
    }
  assert.equal(T.replace(book, initial, "D", id(20)), null);
  assert.equal(T.replace(book, initial, "A", "new"), null);
  assert.deepEqual(T.start(book, { a: id(39), b: id(2) }).ids, [id(39), id(2), id(1)]);
  assert.equal(T.start(book, { a: id(2), b: id(2) }), null);
  assert.equal(T.start(book, { a: id(1), b: "gone" }), null);
  assert.equal(T.review(reopen(book), initial), null);
  assert.equal(T.replace(reopen(book), initial, "B", id(4)), null);
  assert.equal(E.serialize(book), before);
  book.offers[2] = { ...book.offers[2] };
  assert.equal(T.review(book, initial), null);
  const changed = T.start(book);
  book.offers.splice(0, 1);
  assert.equal(T.review(book, changed), null);
});

test("B2057–2062, B2077 • 7 load cases, 10 carton cases and all small count triples", () => {
  assert.equal(v.coverage.length, 7);
  for (const { lines, want } of v.coverage) {
    const result = T.coverage(lines);
    assert.deepEqual([result.same, result.different, result.unchecked], want);
  }
  const small = [null, 0, 1, 2, 3, 4, 5, 6, 7],
    lines = [];
  for (let n = 1; n <= 6; n++)
    for (const a of small)
      for (const b of small)
        for (const c of small) {
          const counts = [a, b, c];
          const answers = counts.filter((x) => x !== null);
          const difference = Number(!answers.every((x) => x === n));
          const complete = Number(answers.length === 3 && !difference);
          const line = [n, ...counts];
          lines.push(line);
          assert.deepEqual(T.coverage([line]), {
            same: complete,
            different: difference,
            unchecked: 1 - complete - difference,
          });
        }
  assert.equal(lines.length, 4374);
  assert.deepEqual(T.coverage(lines), { same: 6, different: 4326, unchecked: 42 });
  assert.equal(v.cartons.length, 10);
  for (const { figures, caution, want } of v.cartons)
    assert.equal(T.cartons(figures, caution), want);
});

test("B2049–2054, B2077 • all pairs of each three ranges in six orders include only strict reversals", () => {
  assert.equal(v.costs.length, 10);
  for (const { rows, shapes, flips } of v.costs) {
    const prices = rows.map(([q, lo, hi]) => Bids.price(q, lo === undefined ? [] : [[lo, hi]]));
    const fixed = T.pairs(prices);
    assert.deepEqual(
      fixed.map((p) => p.key),
      ["AB", "AC", "BC"],
    );
    assert.deepEqual(
      fixed.map((p) => p.difference.shape),
      shapes,
    );
    assert.deepEqual(
      fixed.flatMap((p) => (p.flip ? [p.flip] : [])),
      flips,
    );
    for (const order of [
      [0, 1, 2],
      [0, 2, 1],
      [1, 2, 0],
      [1, 0, 2],
      [2, 0, 1],
      [2, 1, 0],
    ]) {
      const cases = T.pairs(order.map((i) => prices[i]));
      const observed = cases.flatMap((p) =>
        p.flip ? [[...p.flip].map((k) => "ABC"[order["ABC".indexOf(k)]]).join("")] : [],
      );
      assert.deepEqual(observed.sort(), flips.slice().sort());
    }
  }
});

test("B2040–2046, B2051, B2057, B2063, B2068 • check the named carrier before arithmetic in the Seattle rehearsal", () => {
  const b = bids(),
    before = E.serialize(b),
    initial = T.start(b),
    review = T.review(b, initial);
  assert.equal(review.applicable, 2);
  assert.deepEqual(
    review.sides.map((s) => s.label),
    ["A · #1", "B · #2", "C · #3"],
  );
  assert.deepEqual(
    review.sides.map((s) => s.scope.subtotal),
    ["$4,850.00", "$4,930.00–$5,380.00", "$4,020.00"],
  );
  assert.deepEqual(
    review.sides.map((s) => s.access.length),
    [0, 1, 1],
  );
  assert.deepEqual(
    review.matches.map((p) => p.common),
    [null, null, "carrier"],
  );
  assert.equal(review.matches[0].flip, "BA");
  assert.equal(review.matches[0].difference.quoted, -57000);
  assert.deepEqual(review.matches[0].difference.known, [8000, 53000]);
  assert.equal(review.notices.length, 1);
  const notice = review.notices[0];
  assert.equal(notice.alert.subject, "carrier");
  assert.equal(notice.alert.offerId, b.offers[1].id);
  assert.equal(notice.alert.rank, 0);
  assert.deepEqual(notice.letters, ["B"]);
  assert.deepEqual(review.loose, { same: 0, different: 3, unchecked: 1 });
  assert.equal(review.cartons, "differentPlans");
  const proposal = T.replace(b, initial, "B", b.offers[3].id);
  const later = T.review(b, proposal);
  assert.equal(later.notices.length, 1);
  assert.equal(later.notices[0].alert.offerId, b.offers[1].id);
  assert.equal(later.notices[0].alert.contextId, b.offers[3].id);
  assert.equal(later.sides[1].omission, "proposed");
  const both = T.review(b, T.replace(b, initial, "C", b.offers[3].id));
  assert.deepEqual(
    both.notices.map((n) => n.letters),
    [["B", "C"]],
  );
  assert.equal(E.serialize(b), before);
  const cleared = apply(b, "choose", {});
  assert.equal(cleared.selected, null);
  assert.deepEqual(T.start(cleared).ids, initial.ids);
});

test("B2041–2044 • a fourth related record has its own warning, unrelated checks are excluded", () => {
  const b = bids();
  const add = (vendor) =>
    E.make({
      terms: { ...b.offers[0].terms, identifier: null, vendor },
      kind: "estimate",
      baselineId: null,
    });
  b.offers.push(add("Fictional Coast"), add("Fictional Sound"));
  const opening = T.start(b);
  assert.equal(opening.ids[2], b.offers[4].id);
  assert.equal(T.replace(b, opening, "B", b.offers[4].id), null);
  const third = T.replace(b, opening, "C", b.offers[2].id);
  const choice = T.replace(b, third, "B", b.offers[4].id);
  const linked = T.review(b, choice);
  assert.equal(linked.notices.length, 1);
  assert.deepEqual(linked.notices[0].letters, []);
  assert.equal(linked.notices[0].alert.offerId, b.offers[1].id);
  const replacement = T.replace(b, choice, "C", b.offers[5].id);
  assert.equal(T.review(b, replacement).notices.length, 0);
});

test("B2047–2056 • payment concerns, missing totals, service exclusions and receipts stay apart", () => {
  const data = bids();
  const b = data.offers[1].terms;
  b.cashOnly = true;
  b.blankFields = true;
  b.deposit = usd(550000);
  data.offers[2].terms.total = usd(0);
  const compare = reopen(data);
  const selected = T.start(compare, { a: compare.offers[0].id, b: compare.offers[1].id });
  const shown = T.review(compare, selected);
  const side = shown.sides[1];
  assert.match(side.watch.join(" "), /cash-only/);
  assert.match(side.watch.join(" "), /blank fields/);
  assert.match(side.watch.join(" "), /deposit exceeds/);
  assert.equal(side.price.base, 428000);
  assert.deepEqual(side.price.subtotal, [493000, 538000]);
  assert.equal(side.scope.services.filter((s) => s.open).length, 2);
  assert.ok(side.scope.services.some((s) => s.summary === "Excluded"));
  assert.equal(shown.sides[2].price.base, 0);
  assert.equal(shown.sides[2].price.subtotal, null);
  assert.equal(shown.matches[2].difference.shape, "unknown");
  assert.equal(shown.applicable, 1);
  const revised = copies("delivery", 3);
  revised.offers[2].terms.identifier = "HG88994";
  const next = reopen(revised);
  const latest = T.review(next, T.start(next)).sides[2];
  assert.ok(latest.watch.includes(E.receipts(next, latest.id).warning));
  assert.equal(latest.price.base, latest.price.subtotal[0]);
});
