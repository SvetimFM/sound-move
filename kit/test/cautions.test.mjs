import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { destination, source } from "../make-cautions.mjs";
import { LINKS, RECOVERY, TOPICS, topicsIn } from "../src/cautions.mjs";

test("iOS and the guide use the same public prompts and recovery steps", () => {
  assert.equal(readFileSync(destination, "utf8"), source());
  assert.equal(RECOVERY.length, 8);
  assert.equal(TOPICS.length, 11);
  for (const rows of [TOPICS, RECOVERY]) {
    assert.equal(new Set(rows.map((r) => r.key)).size, rows.length);
    for (const row of rows) {
      assert.match(row.key, /^[a-z]+$/);
      assert.ok(row.name && row.action.length > 40);
      for (const w of row.words ?? []) {
        assert.match(w, /^[a-z0-9]+( [a-z0-9]+)*$/);
        assert.ok(topicsIn(w).includes(row.key));
      }
    }
  }
  assert.ok(Object.values(LINKS).every((link) => new URL(link).protocol === "https:"));
});
test("word matches are only questions, even in a warning or malicious HTML", () => {
  const rows = JSON.parse(
    readFileSync(new URL("../../schemas/vectors/payment-topics.json", import.meta.url), "utf8"),
  ).cases;
  assert.ok(rows.length >= 28);
  rows.forEach(({ input, keys }, i) => {
    assert.deepEqual(topicsIn(input), keys, `case ${i}`);
  });
  assert.deepEqual(topicsIn(`${" ".repeat(4087)}cash only`), ["cash"]);
  assert.equal(topicsIn("x".repeat(4097)), null);
  assert.equal(topicsIn("€".repeat(1366)), null);
});

import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as B from "../src/payment.mjs";
import * as U from "../src/ui.mjs";
import { dataFor, guide, show } from "./helpers.mjs";

test("checking words consumes no payments and keeps private text out of all markup", () => {
  const b = guide();
  const before = E.serialize(b);
  const malicious =
    '<script>alert("gift cards")</script> 206-555-0100 https://example.invalid/tracking/CRYPTO';
  const fd = dataFor({ "topic-hurry": true, "topic-script": true });
  assert.deepEqual(B.checkedTopics(fd), ["hurry"]);
  const output = U.content(B.readWords(malicious, B.checkedTopics(fd)));
  assert.doesNotMatch(output, /<script|evil|example\.invalid|206-555|alert\(/i);
  assert.equal(output.match(/Word match/g).length, 2);
  assert.match(output, /name="topic-hurry" type="checkbox" checked/);
  assert.doesNotMatch(output, /name="topic-gift" type="checkbox" checked/);
  assert.equal(U.content(B.readWords("cash".repeat(1500), [])).includes("too long"), true);
  assert.ok(!U.content(B.choices()).includes("Word match"));
  const root = E.blank();
  for (const data of [root, b]) {
    const help = U.content(F.sheet(F.contacts(data)));
    assert.ok(help.includes('data-act="paymentHelp"') && help.includes('data-act="sent"'));
    for (const hint of [B.payment(data), B.sent()]) {
      assert.equal(hint.temporary, true);
      assert.ok(!hint.label && !hint.apply && !hint.confirm);
      const sheet = U.content(F.sheet(hint));
      for (const [, url] of sheet.matchAll(/href="([^"]+)"/g))
        assert.ok(Object.values(E.LINKS).includes(url.replaceAll("&amp;")));
      assert.doesNotMatch(sheet, /example\.invalid|206-555|<script/i);
    }
  }
  assert.ok(U.content(F.sheet(B.sent())).includes(LINKS.recover));
  const markup = U.content(F.sheet(B.payment(root)));
  assert.doesNotMatch(markup, /name="phrase"/);
  assert.ok(markup.includes('spellcheck="false"'));
  assert.ok(show(b, "money").includes('data-act="paymentHelp"'));
  assert.equal(E.serialize(b), before);
});

import * as Pay from "../src/paypanel.mjs";
import * as Words from "../src/paywords.mjs";
import * as Urgent from "../src/urgent.mjs";

test("B1855–62, B1867–72 · every public payment answer remains usable in either language", () => {
  const question = (lang) => U.content(Pay.content(Pay.start(lang)));
  const sent = (lang) => U.content(Pay.content(Pay.start(lang, true)));
  const field = (r, k, lang) => r[lang === "es" ? `${k}ES` : k];
  for (const lang of ["en", "es"]) {
    const t = Words.language(lang);
    const q = question(lang);
    const s = sent(lang);
    const paper = U.content(Pay.paper(lang));
    assert.ok(q.includes(t("codeWarning")) && s.includes(t("truth")));
    assert.ok(s.indexOf(t("sent")) < s.indexOf(t("request")));
    assert.ok(s.indexOf(t("request")) < s.indexOf(t("what")));
    for (const k of ["verify", "request"]) {
      const body = k === "verify" ? q : s;
      assert.ok(body.includes(t(k)));
      if (lang === "es") assert.ok(body.includes(`lang="en">${Words.words[k][0]}`));
    }
    for (const [rows, markup] of [
      [TOPICS, q],
      [RECOVERY, s],
    ]) {
      for (const row of rows) {
        for (const part of ["name", "action"]) {
          const copy = field(row, part, lang);
          assert.ok(copy?.trim() && copy !== field(row, part, lang === "es" ? "en" : "es"));
          assert.ok(markup.includes(copy) && paper.includes(copy), copy);
        }
      }
    }
    for (const extra of ["identity", "device", "follow"]) {
      const step = t(`${extra}Step`);
      assert.ok(s.includes(step) && paper.includes(step));
    }
    assert.equal((q.match(/type="checkbox"/g) ?? []).length, 11);
    assert.doesNotMatch(q, /type="checkbox" checked/);
    assert.equal((s.match(/data-pay-step=/g) ?? []).length, 11);
    assert.doesNotMatch(s, /<textarea|<input|<form/);
    assert.doesNotMatch(paper, /<textarea|<input|<form|<button|<details|href=|checked=/);
  }
});

test("B1856, B1872 · only the intended fixed links depart from a public check", () => {
  const enHosts = ["consumer.ftc.gov", "www.identitytheft.gov", "reportfraud.ftc.gov"];
  const esHosts = ["consumidor.ftc.gov", "www.robodeidentidad.gov", "reportefraude.ftc.gov"];
  for (const lang of ["en", "es"]) {
    for (const recovery of [false, true]) {
      const expected = recovery ? Words.afterLinks : Words.beforeLinks;
      const body = U.content(Pay.content(Pay.start(lang, recovery)));
      const anchors = Array.from(body.matchAll(/<a [^>]*href="([^"]+)"[^>]*>/g));
      assert.equal(anchors.length, expected.length);
      anchors.forEach(([attr, link], i) => {
        const key = expected[i];
        const us = key === "flags" || key === "blanks";
        assert.equal(link, LINKS[lang === "es" && !us ? `${key}ES` : key]);
        const u = new URL(link);
        assert.ok(
          (us ? ["www.fmcsa.dot.gov"] : lang === "es" ? esHosts : enHosts).includes(u.host),
        );
        assert.equal(u.origin + u.pathname, link);
        assert.match(
          attr,
          /target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer"/,
        );
        if (us && lang === "es") assert.match(Words.language(lang)(key), /en inglés/);
      });
    }
    assert.equal(Words.reference("https://example.invalid", lang), null);
    assert.equal(Words.reference("toString", lang), null);
  }
});

test("B1860–66, B1881 · pasted text, accent marks, control characters and the whole byte limit", () => {
  const rows = JSON.parse(
    readFileSync(new URL("../../schemas/vectors/payment-topics.json", import.meta.url), "utf8"),
  ).cases;
  assert.ok(rows.length >= 56);
  const message = "MÁNDAME EL CÓDIGO";
  const parts = [
    message,
    message.normalize("NFD"),
    "mándame-el-códi\u200bgo",
    "Mándame…el ¿código?",
  ];
  for (const text of parts) {
    assert.deepEqual(topicsIn(text), ["code"]);
    const exact = " ".repeat(4096 - Buffer.byteLength(text)) + text;
    assert.deepEqual(topicsIn(exact), ["code"]);
    const field = { value: `${exact}!` };
    const root = {
      querySelector: (sel) =>
        sel === "#phrase" ? field : sel.includes("topic-cash") ? { checked: true } : null,
    };
    const over = Pay.scan(root, Pay.start("es"));
    assert.equal(field.value, "");
    assert.deepEqual(over, { ...Pay.start("es"), selected: ["cash"], matches: null });
    const result = U.content(Pay.choices(over.matches, over.selected, "es"));
    assert.ok(result.includes(Words.language("es")("tooLong")));
    assert.equal(result.match(/type="checkbox"/g).length, 11);
  }
});

test("B1873–77 · no stale offer substitution, no form, and a complete script-free response", () => {
  const b = guide();
  const start = E.serialize(b);
  const fallback = U.content(Urgent.fallback({ EN: "a", ES: "b" }));
  for (const lang of ["en", "es"]) {
    const t = Words.language(lang);
    const screen = U.content(F.sheet(B.payment(b, "missing-5081", Pay.start(lang))));
    assert.ok(screen.includes(t("gone")) && screen.includes("data-payment"));
    assert.doesNotMatch(screen, /missing-5081|<form|type="submit"|name="phrase"/);
    const article = fallback.split(`id="truck-${lang}"`)[1].split("</article>")[0];
    for (const row of RECOVERY)
      assert.ok(article.includes(lang === "es" ? row.actionES : row.action));
    for (const k of Words.extra) assert.ok(article.includes(t(`${k}Step`)));
    assert.doesNotMatch(article, /<form|<button|<input|<textarea|<details/);
  }
  assert.equal(E.serialize(b), start);
});
