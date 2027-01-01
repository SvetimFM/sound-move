import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as RateCopy from "../make-rate-words.mjs";
import * as TripCopy from "../make-trip-words.mjs";
import * as Y from "../src/costs.mjs";
import * as Drive from "../src/drive.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as Z from "../src/prices.mjs";
import * as W from "../src/rates.mjs";
import * as R from "../src/ratewords.mjs";
import * as T from "../src/tripwords.mjs";
import * as U from "../src/ui.mjs";
import { dataFor, guide } from "./helpers.mjs";

const prices = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/worksheet-prices.json", import.meta.url)),
);
const trips = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/trip-planning.json", import.meta.url)),
);
const body = (form) => U.content(F.sheet(form));
function fields(x) {
  const values = { loads: "1" };
  for (const [key, value] of Object.entries(x)) {
    if (Array.isArray(value)) {
      values[key] = value[0];
      values[`${key}High`] = value[1];
    } else values[key] = value;
  }
  return dataFor(values);
}
test("B1757–1763, B1782 · missing times × thresholds × loads and returns", () => {
  for (let loads = 1; loads <= 4; ++loads)
    for (const last of [false, true])
      for (let present = 0; present < 8; ++present) {
        const driving = (loads * 2 - 1 + Number(last)) * 13;
        const handling = loads * 27;
        const known =
          (present & 1 ? driving : 0) + (present & 2 ? handling : 0) + (present & 4 ? 7 : 0);
        for (const limit of [
          "",
          "1",
          String(Math.max(1, known - 1)),
          String(Math.max(1, known)),
          String(known + 1),
          "999",
        ]) {
          const input = {
            loads: String(loads),
            returnAfter: last,
            miles: ["5", ""],
            available: limit,
          };
          if (present & 1) input.minutes = ["13", ""];
          if (present & 2) input.handling = ["27", ""];
          if (present & 4) input.extraMinutes = ["7", ""];
          const r = Drive.calculate(input);
          const context = JSON.stringify(input);
          const status =
            limit && known > Number(limit)
              ? "over"
              : present !== 7
                ? "incomplete"
                : limit
                  ? "within"
                  : "noLimit";
          assert.equal(r.status, status, context);
          assert.deepEqual(r.elapsed, known ? [known, known] : null, context);
          assert.deepEqual(r.driving, present & 1 ? [driving, driving] : null, context);
          assert.equal(r.mileage[0], 5 * (loads + loads - 1 + Number(last)), context);
          const gap = Drive.margin(r);
          if (status === "over") assert.ok(gap?.includes(`${known - Number(limit)} min`), context);
          if (status === "incomplete" || status === "noLimit") assert.equal(gap, null, context);
        }
      }
});
test("B1757–1761 · count loading and extra work without a drive time, qualify time on either side of the deadline", () => {
  const x = {
    loads: "2",
    miles: ["11", ""],
    handling: ["45", "55"],
    extraMinutes: ["30", ""],
    available: "90",
  };
  const first = Drive.calculate(x, "es");
  assert.deepEqual(first.handling, [90, 110]);
  assert.deepEqual(first.extra, [30, 30]);
  assert.equal(Drive.margin(first, "es"), "Ya faltan al menos 30 min.");
  const summary = U.content(Drive.result(fields(x), "es"));
  for (const phrase of [
    "2 viajes con carga",
    "1 regreso",
    "2 h–2 h 20 min",
    "120–140",
    "33",
    "Ya faltan al menos 30 min.",
    "Falta el tiempo de · conducción",
    "Carga y descarga de todos los viajes",
    "Tiempo extra y esperas",
  ])
    assert.ok(summary.includes(phrase), phrase);
  assert.doesNotMatch(summary, /Tiempo sobrante|to spare|Time still|Unknown/);
  for (const [available, es] of [
    ["145", "Tiempo que falta · 5–55 min."],
    ["150", "Estimación más corta · sin margen. Estimación más larga · 50 min de más."],
    ["180", "Estimación más corta · 30 min de margen. Estimación más larga · 20 min de más."],
    ["200", "Estimación más corta · 50 min de margen. Estimación más larga · sin margen."],
    ["220", "Tiempo sobrante · 20–70 min."],
  ]) {
    const y = { ...x, minutes: ["10", "20"], available };
    assert.equal(Drive.margin(Drive.calculate(y), "es"), es);
  }
  assert.equal(
    Drive.margin(
      Drive.calculate({
        minutes: ["20", ""],
        handling: ["0", ""],
        extraMinutes: ["0", ""],
        available: "20",
      }),
      "es",
    ),
    "No queda margen.",
  );
});
test("B1762–1765, B1778, B1783 · old and new examples, keep the unit in both languages", () => {
  assert.ok(trips.length >= 65);
  for (const item of trips) {
    const fd = fields(item.input);
    for (const lang of ["en", "es"]) {
      const form = body(Drive.form(lang, fd));
      assert.ok(form.includes(T.say("title", lang)) && form.includes(T.say("range", lang)));
      for (const [key, value] of fd.entries()) {
        const field = form.match(new RegExp(`<input [^>]*name="${key}"[^>]*>`))?.[0];
        assert.ok(field, `${item.name} · ${key}`);
        if (value === "on") assert.match(field, /checked/);
        else if (/^[\d.\s-]*$/.test(value))
          assert.ok(field.includes(`value="${value}"`), `${item.name} · ${key}`);
      }
      if (item.error) {
        assert.throws(
          () => Drive.result(fd, lang),
          (error) =>
            error.code === item.error &&
            error.message.includes(
              T.say(`bad${item.error[0].toUpperCase()}${item.error.slice(1)}`, lang),
            ),
          item.name,
        );
      } else {
        const message = U.content(Drive.result(fd, lang));
        assert.ok(message.includes(T.say(item.result.status, lang)), item.name);
        assert.ok(message.includes(T.say("basis", lang)), item.name);
        if (lang === "es")
          assert.doesNotMatch(
            message,
            /Unknown|counted|drive|mile(s )|extra time|missing|fuel|vehicle| hr\b/,
          );
      }
    }
  }
});
test("B1764–1767, B1770–1775 · translate prices, keep every rate and quantity intact", () => {
  const all = new Set();
  const b = guide(),
    before = E.serialize(b);
  assert.equal(prices.examples.length, 16);
  for (const row of prices.examples) {
    all.add(row.input.basis);
    const fd = dataFor(row.input);
    const line = Z.line(fd);
    for (const lang of ["es", "en"]) {
      const message = Y.worksheet(b, lang, fd);
      assert.equal(message.worksheet, lang);
      assert.equal(message.temporary, true);
      const form = body(message);
      const output = U.content(Y.priceResult(fd, lang));
      assert.deepEqual(Z.line(fd, lang), line);
      const cost = W.calculate(line, lang);
      assert.deepEqual(cost.cents, row.cents, row.name);
      assert.doesNotMatch(cost.method, /\{\d\}|NaN|undefined|null/);
      const phrases = lang === "es" ? row.spanish : row.english;
      for (const part of phrases) {
        assert.ok(cost.method.includes(part), `${row.name} · ${cost.method}`);
        assert.ok(output.includes(part), `${row.name} · ${part}`);
      }
      assert.ok(output.includes(W.display(row.cents)), row.name);
      assert.ok(form.includes(R.say("rateFormat", lang)));
      for (const [key, value] of Object.entries(row.input)) {
        if (["basis", "recording"].includes(key)) {
          assert.match(form, new RegExp(`<option value="${value}"\\s+selected`));
        } else {
          const field = form.match(new RegExp(`<input [^>]*name="${key}"[^>]*>`))?.[0];
          assert.ok(field?.includes(`value="${value}"`), `${row.name} · ${key}`);
        }
      }
      if (lang === "es") {
        assert.match(form, /Calcular una tarifa/);
        assert.doesNotMatch(
          form,
          /Changing the billing unit|Enter a|>Calculate<|Whole number|>Done<|Questions for|>Clear |Worker|name="category"/,
        );
        assert.doesNotMatch(
          output,
          /billed|worker|minimum|mile driven|US gallon|per day|Planning range|Check your/i,
        );
      }
    }
  }
  assert.deepEqual([...all].sort(), Object.keys(W.UNITS).sort());
  assert.equal(E.serialize(b), before);
});
test("B1763, B1774, B1778 · errors state the needed correction, including USD punctuation", () => {
  assert.ok(prices.rejects.length >= 25);
  for (const row of prices.rejects) {
    const fd = dataFor(row.input);
    assert.throws(
      () => Y.priceResult(fd, "es"),
      (error) => error.message.includes(row.warning),
      JSON.stringify(row),
    );
    assert.throws(() => Y.priceResult(fd, "en"), Error);
  }
  const entry = '"><b>PRIVATE</b>';
  const scratch = body(Y.worksheet(null, "es", dataFor({ basis: "fixed", rateLow: entry })));
  assert.doesNotMatch(scratch, /<b>PRIVATE/);
  assert.doesNotMatch(body(Drive.form("es", dataFor({ minutes: entry }))), /<b>PRIVATE/);
});
test("B1776–1777 · questions about a rate never compute a carrier price from a rental distance", () => {
  for (const miles of ["", " 55", "0", "1.5", "55", "56", "100000", "100001", "3e1"]) {
    const html = U.content(Y.guidance("washington", miles, "es"));
    assert.match(html, /www\.utc\.wa\.gov/);
    assert.match(html, /alquiler/);
    const invalid = !["55", "56", "100000"].includes(miles);
    assert.equal(html.includes("55 millas"), invalid || miles === "55");
    assert.equal(html.includes("56 millas"), invalid || miles !== "55");
    assert.equal(html.includes("en millas enteras"), !!miles && invalid);
    assert.equal(html.includes("MovingCompanies"), invalid || miles === "55");
    if (invalid || miles === "55") assert.match(html, /cuarto de hora/);
    assert.doesNotMatch(html, /opens in another tab|Calculat|cargo calculado/i);
  }
  assert.match(U.content(Y.guidance("interstate", "30", "es")), /FMCSA/);
  for (const route of ["unknown", "other_state", "interstate"])
    assert.doesNotMatch(U.content(Y.guidance(route, "55", "es")), /UTC|55|56|Washington/);
});
test("B1778 · the generated phone phrases match the shipped copy, including every numeric slot", () => {
  for (const [doc, copy] of [
    [T, TripCopy],
    [R, RateCopy],
  ]) {
    assert.equal(readFileSync(copy.destination, "utf8"), copy.source());
    const slots = (value) => value.match(/\{\d+\}/g)?.sort() ?? [];
    for (const [key, [en, es]] of Object.entries(doc.words)) {
      assert.ok(en.length && es.length, key);
      assert.deepEqual(slots(en), slots(es), key);
    }
  }
});
