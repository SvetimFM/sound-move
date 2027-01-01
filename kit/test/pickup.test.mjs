import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-pickup.mjs";
import * as Pick from "../src/pickup.mjs";
import { language, links, words } from "../src/pickupwords.mjs";

const sample = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/pickup.json", import.meta.url)),
);
const entry = (left, wait, need) => ({
  left: String(left),
  wait: String(wait),
  need: String(need),
});

test("B2205–2220, B2241–2244 • question, script and return targets agree in both languages", () => {
  assert.equal(readFileSync(destination, "utf8"), source());
  assert.deepEqual(
    Object.values(links).map((x) => new URL(x).host),
    ["www.utc.wa.gov", "www.fmcsa.dot.gov", "www.seattle.gov"],
  );
  for (const [key, [en, es]] of Object.entries(words)) {
    assert.ok(en && es && en !== es, key);
    assert.equal(language("en")(key), en);
    assert.equal(language("es")(key), es);
    assert.ok(en.trim() === en && es.trim() === es, key);
  }
  assert.equal(sample.paths.length, 12);
  for (const row of sample.paths) {
    const {
      path,
      title,
      note,
      options,
      script = null,
      issues = [],
      access = false,
      sheet = false,
    } = row;
    assert.deepEqual(Pick.review(path), {
      path,
      title,
      note,
      options,
      issues,
      script,
      access,
      sheet,
    });
    if (script) {
      assert.equal(
        words[script].every((text) => text.length < 215),
        true,
        script,
      );
      assert.ok(issues.includes("sent") && issues.includes("pressure"));
    }
    if (options.includes("timing") || sheet) assert.equal(path[0], "keepCare");
    for (const key of Object.keys(words)) {
      const shouldReach = sample.paths.some(
        (item) => item.path.join("/") === [...path, key].join("/"),
      );
      assert.equal(!!Pick.review([...path, key]), shouldReach, `${path} then ${key}`);
    }
  }
  for (const path of [
    ...sample.blocked,
    null,
    42,
    "",
    {},
    ["__proto__"],
    ["constructor"],
    [["keepCare"]],
    ["keepCare", null],
    Array(2),
  ])
    assert.equal(Pick.review(path), null);
  const start = Pick.review([]);
  start.options.push("timing");
  assert.equal(Pick.review(["timing"]), null);
  assert.match(words.deposit[0], /credit.*returned/);
  assert.match(words.curb[0], /Seattle/);
  assert.match(words.curb[1], /Seattle/);
  assert.match(words.keep[0], /isn’t certain/);
  assert.match(words.route[1], /Washington/);
});

test("B2221–2229 • 90/40/60, unknown times, zero, one, a day and invalid pastes", () => {
  const topics = new Set();
  for (const row of sample.cases) {
    const { left, wait, need, kind, advice, amount, after } = row;
    const { result, errors } = Pick.calculate(entry(left, wait, need));
    topics.add(kind);
    assert.deepEqual(errors, []);
    assert.deepEqual(result, {
      kind,
      advice,
      amount,
      after,
      left: +left,
      wait: wait === "" ? null : +wait,
      need: need === "" ? null : +need,
    });
    for (const lang of ["en", "es"]) {
      const summary = Pick.summary(result, lang);
      const details = Pick.details(result, lang);
      assert.doesNotMatch(summary, /undefined|NaN|null|[{}]/);
      if (amount !== null) assert.ok(summary.includes(Pick.minutes(amount, lang)));
      assert.equal(details.length, 1 + (wait === "" ? 0 : 2) + Number(need !== ""));
      if (after !== null)
        assert.equal(
          details.find(([k]) => k === language(lang)("afterWait"))[1],
          Pick.minutes(after, lang),
        );
    }
  }
  assert.equal(topics.size, 9);
  assert.equal(Pick.minutes(1, "en"), "1 minute");
  assert.equal(Pick.minutes(1, "es"), "1 minuto");
  assert.equal(Pick.minutes(0, "es"), "0 minutos");
  for (const row of sample.invalid)
    assert.deepEqual(Pick.calculate(row), { errors: row.errors, result: null });
  assert.ok(sample.bad.length >= 51);
  for (const key of Pick.fields)
    for (const bad of [
      ...sample.bad,
      undefined,
      null,
      NaN,
      false,
      true,
      12,
      ["90"],
      {},
      Symbol(),
      "2".repeat(100000),
    ]) {
      const attempt = { ...entry("90", "40", "60"), [key]: bad };
      assert.deepEqual(Pick.calculate(attempt), { result: null, errors: [Pick.errorsFor[key][0]] });
    }
  assert.deepEqual(Pick.calculate(null).errors, ["badLeft", "badWait", "badNeed"]);
});

test("B2224–2229 • compare every start and finish to the cutoff, independently of the display", () => {
  let count = 0;
  for (let cutoff = 0; cutoff <= 42; cutoff++) {
    for (let work = 1; work <= 43; work++) {
      const latest = Pick.calculate(entry(cutoff, "", work)).result;
      assert.equal(
        latest.kind,
        cutoff === 0 ? "expired" : work > cutoff ? "tooLong" : work === cutoff ? "now" : "latest",
      );
      assert.equal(latest.amount, cutoff === 0 || work === cutoff ? null : Math.abs(cutoff - work));
      for (let start = 0; start <= 43; start++) {
        const end = start + work;
        const answer = Pick.calculate(entry(cutoff, start, work)).result;
        if (!cutoff) assert.equal(answer.kind, "expired");
        else if (start >= cutoff) assert.equal(answer.kind, "noRoom");
        else {
          assert.equal(answer.kind, end > cutoff ? "shortBy" : end === cutoff ? "exact" : "margin");
          assert.equal(answer.amount, end === cutoff ? null : Math.abs(cutoff - end));
        }
        count++;
      }
    }
  }
  assert.equal(count, 81356);
});
