import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { generate, output } from "../make-weight.mjs";
import * as W from "../src/weight.mjs";
import * as T from "../src/weightwords.mjs";

const cases = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/weight-check.json", import.meta.url)),
);
const ticket = cases.tests[0];
const onTruck = { trip: "us", method: "origin", moment: "disclosed" };
test("every prompt, reference, label and pattern matches the iPhone", () => {
  assert.equal(readFileSync(output, "utf8"), generate());
  for (const [k, [a, b]] of Object.entries(T.words)) {
    assert.ok(a.trim() && b.trim(), k);
    assert.notEqual(a, b, k);
  }
  assert.equal(Object.keys(T.links).length, 10);
  assert.match(T.links.usWindow, /375\.517$/u);
  assert.match(T.links.waAgain, /page=48$/u);
  assert.ok(T.links.waOrder.endsWith("/2026/261001/orders"));
  for (const lang of ["en", "es"]) {
    const w = T.language(lang);
    assert.doesNotMatch(
      T.routes.wa.tips.map(w).join(" "),
      /free|FMCSA|gratis|sin cargo|no charge/iu,
    );
    assert.doesNotMatch(T.routes.unsure.tips.map(w).join(" "), /free|gratis|sin cargo|no charge/iu);
    assert.match(w("prices"), /does not authorize|no autoriza/u);
    assert.match(w("usCost"), /up or down|subir o bajar/u);
    assert.match(w("waCost"), /receipt|recibo/u);
    assert.match(w("notice"), /24/u);
  }
});
test("the timely demand appears for exactly one combination and never after a reweigh", () => {
  let demands = 0;
  for (const trip of Object.keys(T.routes))
    for (const method of T.methods)
      for (const moment of T.moments) {
        const key = W.prompt(trip, method, moment);
        if (key === "demand") {
          demands++;
          assert.deepEqual({ trip, method, moment }, onTruck);
        }
        if (trip === "unsure") assert.equal(key, "ask");
        if (moment === "started" && trip !== "unsure") assert.equal(key, "papers");
        if (trip === "us" && moment === "pending") assert.equal(key, "waiting");
        if (trip === "wa" && moment === "before") assert.equal(key, "prices");
        assert.equal(W.prompt(trip, method, moment, true), "papers");
      }
  assert.equal(demands, 1);
  assert.equal(W.procedure("us", "destination", "pending"), "backWeigh");
  assert.equal(W.procedure("us", "alternative", "pending"), "platform");
  assert.equal(W.procedure("wa", "origin", "started"), "after");
  assert.equal(W.procedure("us", "origin", "disclosed", true), "savedReweigh");
});
test("exact decimal input, no controls, sign, exponent or fraction lost", () => {
  for (const [k, n] of Object.entries(cases.valid)) assert.equal(W.pounds(k), n, k);
  for (const k of [...cases.invalid, "1".repeat(400000), 1, {}, false, null, undefined])
    assert.equal(W.pounds(k), null, JSON.stringify(k)?.slice(0, 40));
  for (const k of Object.keys(T.fields)) {
    for (const raw of cases.invalid.filter(Boolean)) {
      const data = { ...ticket.data, [k]: raw };
      assert.deepEqual(W.compare(data, true, true), { issue: { reason: "invalid", field: k } }, k);
    }
  }
});
test("recognition returns only position and integer quantity or nothing", () => {
  for (const r of cases.reads) assert.deepEqual(W.readLines(r.input), r.values, r.input);
  for (const k of [
    ...cases.refuse,
    `Net 17 lb\n${"X".repeat(4100)}`,
    `Net 12 lb${"\n".repeat(60)}`,
    null,
    {},
  ])
    assert.equal(W.readLines(k), null, JSON.stringify(k)?.slice(0, 100));
});
test("an incomplete pair never borrows, rounds, reorders or overwrites", () => {
  for (const { data, second, reason, field } of cases.errors)
    assert.deepEqual(W.compare(data, second, true), { issue: { reason, field } });
  for (const {
    data,
    second,
    first,
    next,
    printedGap,
    secondPrintedGap,
    gaps,
    outcome,
  } of cases.tests) {
    assert.deepEqual(W.compare(data, second, false), {
      issue: { reason: "confirmPairs", field: "samePair" },
    });
    const { result: r } = W.compare(data, second, true);
    assert.equal(r.first.net, first);
    assert.equal(r.first.netGap, printedGap ?? null);
    assert.equal(r.next?.net, next);
    assert.equal(r.next?.netGap ?? null, secondPrintedGap ?? null);
    assert.equal(r.outcome, outcome);
    assert.deepEqual(
      Object.fromEntries(Object.entries(r.gaps).filter(([, n]) => n !== null)),
      gaps,
    );
  }
});
for (const lang of ["en", "es"])
  test(`checked note and separate carrier question · ${lang}`, () => {
    const w = T.language(lang),
      s = { ...onTruck, lang };
    const { result: r } = W.compare(ticket.data, true, true);
    assert.equal(W.note(r, lang), cases[lang]);
    const plain = W.question(s, r, false);
    assert.equal(plain, `${w("papers")}\n\n${w("netQuestion")}`);
    assert.doesNotMatch(plain, /\d/u);
    assert.equal(W.question(s, r, true), [plain, w("header"), cases[lang]].join("\n\n"));
    const { result: first } = W.compare(ticket.data, false, true);
    assert.equal(W.question(s, first, false), lang === "en" ? cases.askEn : cases.askEs);
    assert.equal(
      W.question({ ...s, noPounds: true }, null, true),
      [w("demand"), w("conversions")].join("\n\n"),
    );
  });
test("all readings including the maximum note fit as one untruncated record", () => {
  // Bound every printed number independently, including signed differences.
  const top = 199999999;
  const impossible = { gross: top, tare: top, printed: top, net: top, netGap: -top };
  const gaps = { offerGap: -top, billGap: -top, changeGap: -top, afterGap: -top };
  for (const lang of ["en", "es"]) {
    const upper = W.note(
      { first: impossible, next: impossible, offer: top, bill: top, gaps },
      lang,
    );
    assert.ok(upper.length <= 500, String(upper.length));
  }
});
test("exact differences against a separate BigInt implementation over 12,000 trials", () => {
  let seed = 837;
  const pick = () => {
    seed = (seed * 48271) % 2147483647;
    return BigInt((seed % 199999999) + 1);
  };
  const string = (n) => `${n / 100n}.${String(n % 100n).padStart(2, "0")}`;
  for (let pass = 0; pass < 12000; pass++) {
    const a = pick(),
      b = pick(),
      c = pick(),
      d = pick(),
      p = pick(),
      q = pick(),
      x = pick(),
      y = pick();
    if (a === b || c === d) continue;
    const first = a > b ? a - b : b - a,
      next = c > d ? c - d : d - c;
    const data = {
      gross: string(a > b ? a : b),
      tare: string(a > b ? b : a),
      printed: string(p),
      againGross: string(c > d ? c : d),
      againTare: string(c > d ? d : c),
      againPrinted: string(q),
      offer: string(x),
      bill: string(y),
    };
    const { result: r } = W.compare(data, true, true);
    assert.equal(BigInt(r.first.net), first);
    assert.equal(BigInt(r.next.net), next);
    assert.equal(BigInt(r.first.netGap), p - first);
    assert.equal(BigInt(r.next.netGap), q - next);
    assert.equal(BigInt(r.gaps.changeGap), next - first);
    assert.equal(BigInt(r.gaps.billGap), y - first);
    assert.equal(BigInt(r.gaps.offerGap), first - x);
    assert.equal(BigInt(r.gaps.afterGap), y - next);
    assert.equal(W.pounds(W.digits(Number(first))), Number(first));
  }
});
