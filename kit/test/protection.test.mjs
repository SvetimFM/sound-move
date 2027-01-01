import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-protection.mjs";
import * as E from "../src/engine.mjs";
import * as Loss from "../src/loss.mjs";
import * as P from "../src/pages.mjs";
import * as V from "../src/protection.mjs";
import * as U from "../src/ui.mjs";
import { dataFor, guide, sheet, show } from "./helpers.mjs";

const vectors = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/one-article.json", import.meta.url), "utf8"),
);
const base = vectors[0].input;
const form = (d) =>
  dataFor(Object.fromEntries(Object.entries(d).map(([k, v]) => [`loss-${k}`, v])));
const markup = (d = {}, lang = "en", show = true) =>
  U.content(Loss.sheet({ ...base, ...d }, lang, show));

test("the devices use the same text, regulator links, choices and questions", () => {
  assert.equal(source(), readFileSync(destination, "utf8"));
  for (const [id, pair] of Object.entries(V.words)) {
    assert.equal(pair.length, 2);
    assert.ok(pair.every(Boolean), id);
    assert.notEqual(pair[0], pair[1], id);
  }
  for (const route of V.choices.route)
    for (const kind of V.choices.kind)
      for (const [i, lang] of ["en", "es"].entries()) {
        const d = { ...V.empty(), route, kind };
        const view = markup(d, lang, false);
        for (const key of [...V.routes[route].steps, V.ask[kind], "recordNote", "privacy"])
          assert.ok(view.includes(V.words[key][i]), key);
        for (const k of V.routes[route].links) assert.ok(view.includes(V.sites[k]));
        assert.equal(view.includes('name="loss-one"'), route !== "unsure" && kind === "weight");
        if (route !== "interstate")
          assert.doesNotMatch(view, /60¢|60 cents|60 centavos|\$0\.60|72¢|74¢/);
        if (route === "washington") assert.match(view, /UTC/);
        assert.doesNotMatch(
          view,
          /data-act="(offer|save|choose|entry|update|report)"|mailto:|tel:|https?:\/\/(?!www\.(?:utc\.wa|fmcsa\.dot)\.gov)/,
        );
      }
});

test("259 decisions match the decimal oracle and do not round in favor of either side", () => {
  assert.equal(vectors.length, 259);
  assert.equal(vectors.filter((x) => x.example).length, 146);
  for (const [i, { input, ...expected }] of vectors.entries()) {
    assert.deepEqual(V.assess(input), expected, `case ${i}`);
    assert.deepEqual(V.assess(Loss.values(form(input))), expected, `form ${i}`);
    const actual = Loss.result(input, "es");
    if (expected.state === "guide") {
      assert.equal(actual, null);
      continue;
    }
    const view = U.content(actual);
    assert.ok(view.includes(V.words[expected.state][1]));
    if (expected.example) {
      const { min, max, gapMin, gapMax } = expected.example;
      for (const amount of [min, max, ...(gapMax ? [gapMin, gapMax] : [])])
        assert.ok(view.includes(E.dollars(amount)), i);
      assert.ok(view.includes(V.words.limits[1]));
    } else assert.doesNotMatch(view, /paperwork|lb<\/dt>/);
  }
});

test("one calculation is temporary and its language can change without carrying it into new terms", () => {
  for (const lang of ["en", "es"]) {
    const view = markup({}, lang);
    assert.match(view, /60¢ × 25 lb/);
    for (const v of ["$15.00", "$700.00", "$685.00"]) assert.ok(view.includes(v));
    assert.doesNotMatch(markup({}, lang, false), /\$685\.00/);
    assert.doesNotMatch(markup({ price: "" }, lang), /\$685\.00/);
    assert.match(markup({ price: "" }, lang), /Add a replacement|Añade un precio/);
    assert.match(markup({ price: "8" }, lang), /reaches|alcanza/);
    assert.doesNotMatch(markup({ range: true, high: "" }, lang), /\$15\.00/);
    assert.doesNotMatch(markup({ rate: "72" }, lang), /\$685\.00/);
    assert.match(markup({ rate: "72" }, lang), /differs|difiere/);
    assert.doesNotMatch(markup({ one: false }, lang), /\$15\.00/);
    assert.doesNotMatch(markup({ kind: "different" }, lang), /loss-low|data-act=|685\.00/);
    assert.doesNotMatch(
      markup({ rate: '" onfocus="launch()"><script>' }, lang),
      /<script>| onfocus="launch/,
    );
  }
  assert.deepEqual(Loss.values(form({ ...base, route: "washington" }), "loss-route"), {
    ...V.empty(),
    route: "washington",
  });
  assert.deepEqual(Loss.values(form({ ...base, kind: "replacement" }), "loss-kind"), {
    ...V.empty(),
    route: base.route,
    kind: "replacement",
  });
  assert.equal(Loss.values(form({ ...base, high: "40" }), "loss-range").high, "");
  assert.deepEqual(Loss.values(new FormData()), V.empty());
  assert.doesNotMatch(U.content(Loss.sheet()), /name="loss-(rate|price)"|\$685/);
});

test("the guide opens outside the book and while checking a first estimate or revision", () => {
  const b = guide();
  const saved = E.serialize(b);
  for (const entry of [
    U.content(P.welcome()),
    show(b, "movers"),
    sheet("offer", b),
    sheet("offer", b, b.offers[0].id),
  ]) {
    assert.match(entry, /type="button"[^>]+data-act="loss"/);
    assert.doesNotMatch(entry, /name="loss-(rate|price|low|high)"/);
  }
  for (const v of vectors) Loss.result(v.input, "en");
  assert.equal(E.serialize(b), saved);
});
