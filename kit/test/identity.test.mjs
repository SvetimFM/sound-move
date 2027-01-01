import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-identity.mjs";
import * as Identity from "../src/identity.mjs";

const { cases, bases } = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/mover-identity.json", import.meta.url)),
);
function apply(d, key, value) {
  return Identity.change(d, key, key === "source" ? value === "true" : value);
}
function simulate(base, input, edits) {
  let d = Identity.blank();
  const row = { ...bases[base], ...input };
  for (const key of Object.keys(d)) {
    if (Object.hasOwn(row, key)) d = apply(d, key, row[key]);
  }
  for (const [key, value] of edits) d = apply(d, key, value);
  return d;
}
test("agency links and both editions of every instruction stay in sync with the native app", () => {
  assert.equal(readFileSync(destination, "utf8"), source());
  assert.deepEqual(Object.keys(Identity.sites).sort(), [
    "federalFlags",
    "federalHelp",
    "federalList",
    "waHelp",
    "waList",
  ]);
  for (const [en, es] of Object.values(Identity.words)) {
    assert.ok(en && es);
  }
});
test("shared first-contact rehearsals include skipped questions, conflicts and later edits", () => {
  assert.ok(cases.length >= 100);
  for (const { title, base, input, edits, pairs, alerts, tasks, row } of cases) {
    const d = simulate(base, input, edits);
    assert.deepEqual(Identity.report(d), { row, pairs, alerts, tasks }, title);
  }
});
test("invalid inputs cannot introduce conclusions or modify a baseline", () => {
  const d = simulate("us", {}, []);
  for (const [key, value] of [
    ["route", "federal"],
    ["role", "authority"],
    ["authority", "confirmed"],
    ["response", true],
    ["source", "true"],
    ["row", 42],
    ["__proto__", ""],
    ["changed", "false"],
    ["prior", true],
  ]) {
    assert.equal(Identity.change(d, key, value), d);
  }
  for (const key of Identity.detailFields) {
    const next = Identity.change(d, key, `${d[key]} `);
    assert.ok(!next.source && next.changed);
    assert.equal(next.authority, "unknown");
    assert.equal(next.response, "waiting");
    assert.equal(next.complaints, "open");
    assert.ok(d.source);
  }
});
test("all 864 routes, roles, authority, complaint, confirmation and callback combinations", () => {
  let count = 0;
  const c = Identity.choices;
  for (const route of c.route)
    for (const role of c.role)
      for (const authority of c.authority)
        for (const source of ["true", "false"])
          for (const complaints of c.complaints)
            for (const response of c.response) {
              const d = simulate(
                "blank",
                { route, role, authority, source, complaints, response },
                [],
              );
              const { alerts, tasks } = Identity.report(d);
              assert.equal(alerts[0] === "denial", response === "denied");
              assert.equal(tasks.includes("needSource"), source === "false");
              assert.equal(alerts.includes("block"), authority === "restricted");
              assert.equal(alerts.includes("complaintIssue"), complaints === "concern");
              if (role === "broker") assert.ok(tasks.includes("needCarrier"));
              if (route === "unknown" || route === "other") assert.ok(tasks.includes("needRoute"));
              count++;
            }
  assert.equal(count, 864);
});

import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import * as Verify from "../src/verify.mjs";
import { guide, show } from "./helpers.mjs";

test("independent from setup, example and private plan including print and save", () => {
  const before = guide();
  const saved = E.serialize(before);
  for (const view of [
    U.content(P.welcome()),
    show(before, "movers"),
    show(E.example(), "movers"),
    U.content(F.sheet(F.contacts(E.blank()))),
  ]) {
    assert.match(view, /data-act="checkMover"/);
    assert.match(view, /lang="es"[^>]*data-act="checkMover" data-id="es"/);
  }
  const name = 'Stencil <img src="https://example.invalid/x"> & "</textarea>';
  const d = simulate(
    "wa",
    {
      offerName: name,
      registryName: '">private detail',
      row: name,
      offerPhone: "4255550177",
      registryNumber: "HG998815",
      response: "denied",
    },
    [],
  );
  for (const lang of ["en", "es"]) {
    for (let step = 0; step < 4; step++) {
      const descriptor = Verify.sheet(d, lang, step);
      assert.ok(descriptor.temporary);
      assert.ok(!descriptor.confirm && !descriptor.apply && !descriptor.base);
      const view = U.content(F.sheet(descriptor));
      assert.match(view, /tabindex="-1"/);
      assert.match(view, /autocomplete="off"/);
      assert.doesNotMatch(
        view,
        /<img|<script|href="tel:|type="file"|window\.open|data-act="(?:save|copy|print|email|call)"/i,
      );
      for (const [, url] of view.matchAll(/href="([^"]+)"/g)) {
        assert.ok(Object.values(Identity.sites).includes(url.replaceAll("&amp;", "&")));
        assert.match(
          view,
          /rel="noopener noreferrer" target="_blank" referrerpolicy="no-referrer"/,
        );
      }
      if (step === 1) {
        assert.match(view, /Stencil &lt;img/);
        assert.doesNotMatch(view, /value=""/);
      } else {
        assert.doesNotMatch(view, /Stencil|private detail|4255550177|HG998815|example\.invalid/);
      }
      if (step === 3) {
        const denial = Identity.words.denial[lang === "es" ? 1 : 0],
          reminder = Identity.words.reminder[lang === "es" ? 1 : 0];
        assert.ok(view.indexOf(denial) > 0 && view.indexOf(denial) < view.indexOf(reminder));
        assert.doesNotMatch(
          view,
          /\b(approved|verified|trustworthy|safe to pay|aprobada|es segura)\b/i,
        );
      }
    }
  }
  for (const key of ["plan", "movers", "truck", "money"]) {
    assert.doesNotMatch(
      U.content(P.paper(before, key)),
      /Stencil|4255550177|HG998815|example\.invalid/,
    );
  }
  assert.equal(E.serialize(before), saved);
});
test("the comparison, regulator links, callback and language switch follow the same party until restart", () => {
  const d = simulate("us", { role: "broker", authority: "brokerActive" }, []);
  const v = Verify.sheet(d);
  const agency = U.content(v.body);
  assert.match(agency, /www\.fmcsa\.dot\.gov/);
  assert.doesNotMatch(agency, /utc\.wa\.gov/);
  let view = Verify.advance(v.verify, "next");
  assert.equal(view.verify.step, 1);
  const markup = U.content(view.body);
  assert.match(markup, /USDOT number/);
  assert.doesNotMatch(markup, /Optional UTC permit row/);
  view = Verify.advance(view.verify, "verifyLanguage");
  assert.equal(view.verify.d, d);
  assert.equal(view.verify.lang, "es");
  assert.match(U.content(view.body), /En la oferta · Número USDOT/);
  assert.match(U.content(view.body), /Río Example/);
  view = Verify.advance(view.verify, "next");
  assert.match(U.content(view.body), /¿Quién recogerá y entregará/);
  assert.match(U.content(view.body), /name="source" type="checkbox" checked/);
  view = Verify.advance(view.verify, "next");
  assert.match(U.content(view.body), /Verifícalo por separado/);
  assert.equal(Verify.advance(view.verify, "next"), null);
  const restarted = Verify.advance(view.verify, "verifyRestart");
  assert.equal(restarted.verify.lang, "es");
  assert.equal(restarted.verify.step, 0);
  assert.deepEqual(restarted.verify.d, Identity.blank());
  assert.doesNotMatch(U.content(restarted.body), /Río Example/);
});
test("all final views preserve every prompt in both languages and avoid silent authority checks", () => {
  for (const { title, base, input, edits, alerts, tasks } of cases) {
    const d = simulate(base, input, edits);
    for (const language of ["en", "es"]) {
      const j = language === "es" ? 1 : 0;
      const review = U.content(Verify.sheet(d, language, 3).body);
      for (const key of [...alerts, ...tasks, "script", "reminder"]) {
        assert.ok(review.includes(Identity.words[key][j]), title);
      }
      const call = U.content(Verify.sheet(d, language, 2).body);
      assert.equal(call.includes('name="source" type="checkbox" checked'), d.source);
    }
  }
});

test("B2496–2498 · read warning signs offline even when every office detail agrees", () => {
  const base = simulate("us", {}, []);
  assert.deepEqual(Identity.report(base).alerts, []);
  const before = JSON.stringify(base);
  for (const [i, lang] of ["en", "es"].entries()) {
    for (const step of [0, 3]) {
      const html = U.content(Verify.sheet(base, lang, step).body);
      const panel = html.match(/<details[^>]*><summary>([^<]+)<\/summary>([\s\S]+?)<\/details>/);
      assert.ok(panel, "Find help with no extra form, selection or network");
      assert.equal(
        panel[1],
        ["Warning signs before you pay", "Señales de alerta antes de pagar"][i],
      );
      assert.equal(panel[2].match(/<li>/g)?.length, 4);
      for (const word of i
        ? ["oficina", "presupuesto", "anticipo", "límites", "en blanco", "por escrito"]
        : ["office", "estimate", "deposit", "limits", "blank", "in writing"]) {
        assert.ok(panel[2].toLowerCase().includes(word), word);
      }
      assert.doesNotMatch(panel[2], /<a\b|<button|<input|<textarea|<form|\$|<img|<script|tel:/);
      assert.ok(html.includes(Identity.words[step ? "reminder" : "independent"][i]));
      if (step) assert.ok(html.includes(Identity.words.script[i]));
    }
    for (const route of ["us", "unknown", "wa", "other"]) {
      const edited = Identity.change(base, "route", route);
      const html = U.content(Verify.sheet(edited, lang, 0).body);
      assert.equal(
        html.includes('href="https://www.fmcsa.dot.gov/protect-your-move/red-flags"'),
        ["us", "unknown"].includes(route),
      );
    }
  }
  assert.equal(JSON.stringify(base), before);
});
