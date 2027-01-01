import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Bids from "../src/bids.mjs";
import * as E from "../src/engine.mjs";
import * as X from "../src/planning.mjs";

const vectors = (name) =>
  JSON.parse(readFileSync(new URL(`../../schemas/vectors/${name}.json`, import.meta.url), "utf8"));
const ids = (i) => `record-${i}`;
const families = vectors("bid-families");
test("written providers, revisions and related checks agree in any order", () => {
  assert.equal(families.length, 26);
  for (const x of families) {
    const offers = x.entries.map((e, i) => ({
      id: ids(i),
      kind: e.kind ?? "estimate",
      baselineId: e.parent == null ? null : ids(e.parent),
      terms: {
        ...E.terms(e.name),
        role: e.role ?? "carrier",
        carrier: e.carrier ?? null,
        identifier: e.number ?? null,
        total: e.missing ? null : E.amount(e.zero ? 0 : 485000),
        written: e.written ?? true,
        surveyed: true,
        blankFields: e.blanks ?? false,
        cashOnly: e.cashOnly ?? false,
      },
    }));
    const leads = x.leads.map((l) => ({
      profile: { name: l.name, tradeName: l.trade, usdot: l.usdot },
      offerIds: l.ids.map(ids),
    }));
    for (const reverse of [false, true]) {
      const book = {
        offers: reverse ? [...offers].reverse() : offers,
        planning: { ...X.blank(), leads: reverse ? [...leads].reverse() : leads },
      };
      const original = JSON.stringify(book);
      const review = Bids.providers(book);
      assert.deepEqual(
        new Set(review.groups),
        new Set(x.groups.map((group) => new Set(group.map(ids)))),
        x.caseName,
      );
      assert.equal(
        review.repeated,
        offers.length - x.groups.length - Object.keys(x.outside).length,
        x.caseName,
      );
      assert.equal(review.outside.size, Object.keys(x.outside).length, x.caseName);
      for (const [i, o] of offers.entries()) {
        assert.equal(review.outside.get(o.id), x.outside[i], x.caseName);
        assert.equal(review.common(o.id, o.id), null);
        assert.equal(review.common("absent", o.id), null);
      }
      for (const { a, b, link } of x.links) {
        assert.equal(review.common(ids(a), ids(b)), link, x.caseName);
        assert.equal(review.common(ids(b), ids(a)), link, x.caseName);
      }
      assert.equal(JSON.stringify(book), original, x.caseName);
    }
  }
});

test("known quote differences, contact, overlap and cent-level reversals", () => {
  const input = (row) => Bids.price(row.base, row.charges);
  for (const sample of vectors("bid-prices")) {
    const a = input(sample.a),
      b = input(sample.b),
      d = Bids.difference(a, b);
    for (const key of ["quoted", "known", "shape", "reverses"])
      assert.deepEqual(d[key], sample[key], `${sample.label} · ${key}`);
    const swapped = Bids.difference(b, a);
    assert.deepEqual(swapped.known, d.known && [0 - d.known[1], 0 - d.known[0]], sample.label);
    assert.equal(swapped.reverses, d.reverses);
    if (!a.base) assert.equal(a.subtotal, null);
    for (const text of [d.knownText, d.message, d.quoteText])
      assert.doesNotMatch(text, /winner|cheapest|choose [AB]|\$-|save |best deal|guarantee/i);
  }
  const d = Bids.difference(Bids.price(485000, []), Bids.price(428000, [[65000, 110000]]));
  assert.match(d.quoteText, /\$570\.00 lower/);
  assert.match(d.knownText, /\$80\.00–\$530\.00 higher/);
});
test("subtraction includes every possible cent for thousands of small intervals", () => {
  let n = 0;
  for (let a = 1; a <= 9; a++)
    for (let b = 1; b <= 9; b++)
      for (let x = 0; x <= 6; x++)
        for (let y = 0; y <= 6; y++) {
          const values = new Set();
          for (let p = a; p <= a + x; p++) for (let q = b; q <= b + y; q++) values.add(q - p);
          const d = Bids.difference(Bids.price(a, [[0, x]]), Bids.price(b, [[0, y]]));
          assert.deepEqual(d.known, [Math.min(...values), Math.max(...values)]);
          assert.equal(
            d.reverses,
            (a < b && Math.max(...values) < 0) || (a > b && Math.min(...values) > 0),
          );
          assert.equal(
            ["overlaps", "sameRange", "equal", "touches"].includes(d.shape),
            values.has(0),
          );
          n++;
        }
  assert.equal(n, 3969);
});
