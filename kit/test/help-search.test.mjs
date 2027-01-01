import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-tools.mjs";
import * as Aid from "../src/assistance.mjs";
import * as E from "../src/engine.mjs";
import * as Match from "../src/helpmatch.mjs";
import * as Topics from "../src/helptopics.mjs";
import * as Help from "../src/helpview.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";

const sample = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/help-questions.json", import.meta.url)),
);
const order = Topics.topics.map((t) => t.key);
const keys = (q) => Match.find(q).choices.map((hit) => hit.key);

test("B1501–1516, B1536 • reach the same topics for a resident's question, challenging wording and partial words", () => {
  assert.equal(order.length, 17);
  assert.deepEqual(Object.keys({ ...sample.first, ...sample.expansion }).sort(), [...order].sort());
  for (const [name, minimum] of [
    ["first", 188],
    ["additional", 211],
    ["fragments", 31],
    ["review", 124],
    ["stress", 90],
    ["ambiguity", 35],
    ["expansion", 67],
  ]) {
    let count = 0;
    for (const [key, questions] of Object.entries(sample[name]))
      for (const question of questions) {
        const found = Match.find(question),
          options = keys(question);
        assert.equal(options[0], key, question);
        assert.equal(found.mode, "results", question);
        assert.deepEqual([...new Set(options)], options);
        assert.ok(options.length <= 4);
        for (const lang of ["en", "es"]) {
          const html = U.content(Help.results(found, lang));
          assert.equal(html.match(/data-guide="(.+?)"/)?.[1], key, question);
          assert.equal(html.match(/data-guide="urgent"/g)?.length, 1);
        }
        count++;
      }
    assert.ok(count >= minimum);
  }
});
test("B1499, B1504–1506 • distinguish a payment already made from pressure, a new crew or a held delivery", () => {
  assert.deepEqual(Object.keys(sample.concern).sort(), [...Aid.topics].sort());
  let count = 0;
  for (const [expected, list] of Object.entries(sample.concern))
    for (const q of list) {
      assert.deepEqual(Match.find(q).choices[0], { key: "urgent", concern: expected }, q);
      assert.deepEqual(Help.route("urgent", "es", expected), ["contacts", "es", expected]);
      count++;
    }
  assert.ok(count >= 194);
});
test("B2199–2204 • a missing box, recycling or a rental truck cannot imply a missed mover", () => {
  assert.ok(sample.noPickup.length >= 41);
  for (const q of sample.noPickup)
    assert.equal(
      Match.find(q).choices.some(({ concern }) => concern === "pickup"),
      false,
      q,
    );
  assert.ok(sample.concern.pickup.length >= 80);
  for (const q of [
    "eviction and missed pickup",
    "lockout notice, missed pickup",
    "no llegaron los de la mudanza y me están desalojando",
    "the movers are late and i need shelter",
  ]) {
    const [rent, delay] = Match.find(q).choices;
    assert.equal(rent.key, "housing", q);
    assert.equal(delay.concern, "pickup", q);
  }
});
test("B1601–1606 • explicit danger words show instructions, a street number or routine bill does not", () => {
  assert.ok(sample.safety.length >= 24 && sample.routine.length >= 19);
  for (const [i, l] of ["en", "es"].entries()) {
    for (const q of sample.safety) {
      const answer = Match.find(q);
      const choices = answer.choices;
      assert.deepEqual(choices[0], { key: "urgent", concern: null, safety: true }, q);
      assert.equal(choices.filter((x) => x.key === "urgent").length, 1);
      assert.ok(choices.length <= Match.count);
      const result = U.content(Help.results(answer, l));
      assert.ok(result.includes(Aid.words.danger[i]));
      assert.doesNotMatch(result, /href=|<a\b|tel:|data-act=/);
    }
    for (const q of sample.routine) {
      assert.equal(
        U.content(Help.results(Match.find(q), l)).includes(Aid.words.danger[i]),
        false,
        q,
      );
    }
    for (const [kind, examples] of Object.entries(sample.concern))
      for (const q of examples) {
        const result = U.content(Help.results(Match.find(q), l));
        assert.ok(result.includes(Topics.words[kind][i]));
        assert.equal(result.includes(Aid.words[kind][i]), false, q);
      }
  }
});
test("B1513–1516, B1524–1529 • deterministic bounded fallback, no personal words echoed into markup or status", () => {
  assert.ok(sample.none.length >= 45);
  for (const q of sample.none) assert.deepEqual(Match.find(q), { mode: "empty", choices: [] }, q);
  assert.deepEqual(keys(" \n "), order);
  assert.deepEqual(keys("＋ＭＡＩＬ"), ["mail"]);
  for (const pair of [
    "parking permit",
    "correo cargo",
    "lost mail",
    "truck weight",
    "rental deposit",
    "claim coverage",
  ]) {
    const again = pair + ` ${pair.split(" ").at(-1)}`.repeat(8);
    assert.deepEqual(keys(pair), keys(again));
  }
  for (const q of [
    "☂".repeat(161),
    "🚛".repeat(81),
    `${"\u0301".repeat(200000)}mail`,
    null,
    {},
    undefined,
  ]) {
    assert.deepEqual(Match.find(q), { mode: "limit", choices: [] });
  }
  assert.equal(keys(`mail${" ".repeat(156)}`)[0], "mail");
  for (const lang of ["en", "es"]) {
    for (const raw of [
      `<button data-act="save">secretXYZ</button>`,
      `mail secretXYZ@example.invalid`,
      "#truck-help/secretXYZ",
      `CÓDIGO secretXYZ 987654`,
    ]) {
      const input = Match.find(raw);
      const html = U.content(Help.results(input, lang, "uses"));
      assert.doesNotMatch(
        html + Help.status(input, lang) + JSON.stringify(input),
        /secretXYZ|987654|@example|data-act=|<script|href=/,
      );
    }
    const shell = U.content(Help.sheet(lang));
    assert.match(shell, /<label for="find-words">/);
    assert.match(shell, /role="status"/);
    assert.match(shell, /autocomplete="off" autocorrect="off"/);
    assert.doesNotMatch(shell, /<form|name=|action=|data-act=/);
  }
  for (const action of [
    "",
    "__proto__",
    "copyNext",
    "print",
    "pick",
    "packet",
    "save",
    "file",
    "reset",
    "close",
    "nav",
    "help",
  ])
    assert.equal(Help.route(action, "es"), null);
  assert.deepEqual(Help.route("urgent", "malformed", "reset"), ["contacts", "en", ""]);
});
test("B1500–1503, B1532, B1537 • one bilingual catalogue and a route for every choice, with explicit scope", () => {
  assert.equal(source(), readFileSync(destination, "utf8"));
  assert.equal(new Set(order).size, order.length);
  for (const lang of ["en", "es"]) {
    const found = Match.find("");
    const html = U.content(Help.results(found, lang, "demo"));
    assert.deepEqual(
      Array.from(html.matchAll(/data-guide="(\w+)"/g), (m) => m[1]),
      order,
    );
    assert.equal((html.match(/<h3>/g) ?? []).length, 4);
    assert.doesNotMatch(html, /Se abre en inglés/);
    assert.doesNotMatch(html, /data-act=|href=|<form|<input|<a /);
    for (const item of Topics.topics) {
      const [title, label] = item[lang];
      assert.ok(title && label);
      assert.equal(sample.prompts[lang].length, lang === "en" ? 8 : 6);
      for (const prefix of ["", ...sample.prompts[lang]])
        assert.equal(keys(prefix + title)[0], item.key, prefix + title);
      const route = Help.route(item.key, lang);
      assert.equal(route.length, 3);
      if (lang === "es") assert.ok(route.includes("es"), item.key);
      const mark = U.content(
        Help.results({ mode: "results", choices: [{ key: item.key }] }, lang, "closed"),
      );
      assert.ok(
        mark.includes(
          Topics.words[["both", "web"].includes(item.scope) ? "closed" : "separate"][
            lang === "es" ? 1 : 0
          ],
        ),
        item.key,
      );
    }
  }
});
test("B1497, B1518, B1534 • positions before setup, same traversal as the baseline with more tools expanded", () => {
  const html = U.content(P.view(null, "plan", "", false, E.blank().profile, false));
  const controls = html
    .replace(/<details id="places"\s*>[\s\S]*?<\/details>/g, "<summary>places</summary>")
    .match(/<(button|a(?= )|summary|input|select|textarea)\b[^>]*>/g)
    .filter((x) => !x.includes('type="hidden"') && !x.includes("disabled"));
  const first = controls
    .slice(0, 7)
    .map((x) => [x.match(/data-act="([^"]+)"/)?.[1], x.match(/data-id="([^"]+)"/)?.[1] ?? ""]);
  assert.deepEqual(first, [
    ["open", ""],
    ["findHelp", "en"],
    ["findHelp", "es"],
    ["contacts", ""],
    ["contacts", "es"],
    ["checkMover", ""],
    ["checkMover", "es"],
  ]);
  assert.equal(
    controls.findIndex((c) => /data-act="mailOpen"/.test(c) && /data-extra="es"/.test(c)) + 1,
    29,
  );
  assert.equal(
    controls.findIndex((c) => /data-act="claim"/.test(c) && /data-id="es"/.test(c)) + 1,
    35,
  );
  assert.equal(
    controls.findIndex((c) => /data-act="rentHelp"/.test(c) && /data-id="en"/.test(c)) + 1,
    41,
  );
  assert.equal(
    controls.findIndex((c) => /data-act="rentHelp"/.test(c) && /data-id="es"/.test(c)) + 1,
    42,
  );
  assert.equal(controls.findIndex((c) => /data-act="help"/.test(c)) + 1, 43);
  assert.match(html, /<main [^>]*id="main"(?:(?!<button)[\s\S])*?<button [^>]*data-act="contacts"/);
});

test("B1683 • changed estimates, time of loading, pressure, refusal, damaged goods and unrelated utility charges", () => {
  const questions = JSON.parse(
    readFileSync(new URL("../../schemas/vectors/estimate-questions.json", import.meta.url), "utf8"),
  );
  assert.equal(Object.values(questions).flat().length, 167);
  assert.equal(questions.higher.length, 68);
  for (const [key, list] of Object.entries(questions)) {
    for (const q of list) {
      const first = Match.find(q).choices[0];
      const urgent = ["higher", "held", "pressure", "sent", "crew"].includes(key);
      assert.equal(first?.key, urgent ? "urgent" : key, q);
      assert.equal(first?.concern, urgent ? key : null, q);
    }
  }
});

const signals = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/before-hiring.json", import.meta.url)),
);

for (const [set, rows] of Object.entries(signals)) {
  test(`B2489–2500 · before hiring and at the truck in both languages · ${set}`, () => {
    let count = 0;
    const missed = [];
    const sections = new Set(Aid.topics);
    for (const [key, questions] of Object.entries(rows)) {
      assert.ok(["safety", "routine", ...order, ...sections].includes(key));
      for (const question of questions) {
        count++;
        const found = Match.find(question);
        const first = found.choices[0];
        if (key === "routine") {
          if (found.choices.some((row) => row.safety)) missed.push(question);
          continue;
        }
        const target = sections.has(key) || key === "safety" ? "urgent" : key;
        if (
          first?.key !== target ||
          !!first.safety !== (key === "safety") ||
          (sections.has(key) && first.concern !== key)
        ) {
          missed.push(question);
          continue;
        }
        assert.ok(found.choices.length <= Match.count);
        assert.equal(keys(question).filter((x) => x === target).length, 1);
        for (const [i, lang] of ["en", "es"].entries()) {
          const content = U.content(Help.results(found, lang));
          assert.equal(content.match(/data-guide="(.+?)"/)?.[1], target, question);
          assert.equal(content.match(/data-guide="urgent"/g)?.length, 1);
          if (sections.has(key)) assert.ok(content.includes(Topics.words[key][i]));
          if (key === "safety") assert.ok(content.includes(Aid.words.danger[i]));
        }
      }
    }
    assert.equal(count, { first: 199, more: 160, mixed: 80 }[set]);
    assert.deepEqual(missed, []);
  });
}
