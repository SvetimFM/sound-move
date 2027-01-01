import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { build } from "../build.mjs";
import { destination, source } from "../make-assistance.mjs";
import * as A from "../src/assistance.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import { content } from "../src/ui.mjs";
import * as U from "../src/urgent.mjs";
import { aidAdapter } from "./aid-adapter.mjs";
import { guide, show } from "./helpers.mjs";

const languages = ["en", "es"];
function publicOnly(markup, lang) {
  const index = lang === "es" ? 1 : 0;
  const required = [
    "danger",
    "carrier",
    "emergency",
    "language",
    "limits",
    "route",
    "waName",
    "federalName",
    "waHours",
    "waClock",
    "federalHours",
    "federalClock",
    "waClosed",
    "posted",
    "issue",
    "call",
    "interpret",
    "keep",
    "missing",
    "privacy",
    ...A.evidence,
    ...A.topics,
  ];
  for (const topic of A.topics) required.push(`${topic}Action`, `${topic}Request`);
  for (const key of required) assert.ok(markup.includes(A.words[key][index]), key);
  assert.match(markup, new RegExp(`lang="${lang}"`));
  const phoneLinks = [...markup.matchAll(/href="tel:([^"]+)"/g)].map((m) => m[1]);
  assert.deepEqual(phoneLinks, ["1-888-333-9882", "1-888-368-7238"]);
  const first = markup.indexOf("tel:1-888-333-9882");
  const second = markup.indexOf("tel:1-888-368-7238");
  assert.ok(markup.indexOf(A.words.danger[index]) < first && first < second);
  assert.ok(second < markup.indexOf(A.words.held[index]));
  for (const number of phoneLinks) assert.equal(markup.split(number).length, 3);
  const expected = Object.entries(A.sites)
    .filter(([key]) => key !== (lang === "es" ? "recover" : "recoverES"))
    .map(([, url]) => url);
  const outgoing = [...markup.matchAll(/href="(https:[^"]+)"/g)].map((m) => m[1]);
  assert.deepEqual([...outgoing].sort(), expected.sort());
  for (const url of expected) {
    assert.ok(
      markup.includes(
        `href="${url}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer"`,
      ),
    );
  }
  assert.doesNotMatch(
    markup,
    /<(?:input|textarea|form|select|img|iframe|object|embed|script|style)\b|on(?:load|click)=|mailto:|sms:|javascript:|data-act=/i,
  );
  if (lang === "es")
    for (const key of [...A.topics.map((t) => `${t}Request`), "call"]) {
      assert.ok(markup.includes(`<p lang="en">“${A.words[key][0]}”</p>`), key);
    }
}

test("generated Swift, route directory and published agencies cannot drift", () => {
  assert.equal(readFileSync(destination, "utf8"), source());
  assert.deepEqual(A.topics, ["held", "higher", "crew", "pressure", "sent", "pickup"]);
  assert.deepEqual(A.phones, { washington: "1-888-333-9882", interstate: "1-888-368-7238" });
  assert.deepEqual(A.words.waClock, ["9 am–12:30 pm and 1:30–4 pm", "9:00–12:30 y 13:30–16:00"]);
  assert.deepEqual(A.words.federalClock, ["8 am–8 pm", "8:00–20:00"]);
  assert.match(A.words.waClosed[0], /Tuesdays and Thursdays/);
  assert.match(A.words.waHours[0], /Mon, Wed, Fri · Pacific time/);
  assert.match(A.words.federalHours[0], /Mon–Fri · Eastern time/);
  for (const key of ["waHelp", "federalHelp", "federalFAQ", "federalRefusal"])
    assert.equal(A.sites[key], E.LINKS[key]);
  for (const [route, region] of [
    ["washington", "WA"],
    ["interstate", "OR"],
  ]) {
    const result = E.route({ fromState: "WA", toState: region });
    assert.equal(result.phone, A.phones[route]);
    assert.equal(
      E.LINKS[result.complaint],
      A.sites[route === "washington" ? "waHelp" : "federalHelp"],
    );
  }
  assert.equal(A.words.higherRequest[0].endsWith("information only."), true);
  assert.ok(A.words.higherRequest[1].endsWith("Solo solicito información."));
  assert.ok(A.words.payment[1].includes("hecho u ofrecido"));
  assert.ok(A.words.language[1].includes("Police. Spanish."));
  assert.ok(A.words.interpret[1].includes("Spanish interpreter"));
});

test("home, each active tab and draft editors expose public help without changing the move", () => {
  const b = guide(),
    before = E.serialize(b);
  for (const page of [
    show(null),
    ...[
      "plan",
      "movers",
      "items",
      "truck",
      "money",
      "issues",
      "transport",
      "companies",
      "costs",
    ].map((tab) => show(b, tab)),
  ]) {
    assert.match(page, /data-act="contacts".+data-id=""/);
    assert.match(
      page,
      /data-act="contacts" data-id="es".*<span lang="es">Ayuda en español<\/span>/,
    );
  }
  for (const descriptor of [
    F.record("offer", b),
    F.record("entry", b, "extra_requested"),
    F.contacts(b),
  ]) {
    const html = content(F.sheet(descriptor));
    assert.ok(html.indexOf('data-act="contacts"') > 0);
    assert.ok(html.indexOf('data-act="contacts"') < html.indexOf("<form"));
    assert.ok(html.includes('data-act="close"'));
  }
  assert.equal(E.serialize(b), before);
});

for (const lang of languages) {
  test(`${lang} · no-script copy contains all six situations, phones and the blank worksheet`, () => {
    const compiled = build();
    assert.match(
      compiled,
      /#truck-help::backdrop\s*\{[^}]*background: var\(--paper\);[^}]*opacity: 1;/,
    );
    assert.match(compiled, /body > #app:has\(\.aid-fallback\)/);
    const initial = compiled.split("<script>")[0].split('<div id="app">')[1];
    assert.ok(initial.includes(`href="#truck-${lang}"`));
    const article = initial
      .split(`<article lang="${lang}" id="truck-${lang}" tabindex="-1">`)[1]
      .split("</article>")[0];
    const [href, base64] = article.match(/href="data:application\/pdf;base64,([a-z0-9+/=]+)"/i);
    const file = `Homer Seattle - ${lang.toUpperCase()}.pdf`;
    assert.ok(article.includes(`download="${file}"`));
    assert.deepEqual(
      Buffer.from(base64, "base64"),
      readFileSync(new URL(`../../ios/Homer/Paper/${file}`, import.meta.url)),
    );
    assert.doesNotMatch(article, /<(?:details|summary|button)\b/);
    const withoutForm = article.replace(href, "");
    const [phone] = withoutForm.match(/href="data:application\/pdf;base64,[a-z0-9+/=]+"/i);
    assert.ok(withoutForm.includes('download="Moving day - Seattle.pdf"'));
    publicOnly(withoutForm.replace(phone, ""), lang);
  });
  test(`${lang} · print and editor detours contain only the public text and never open a new record`, () => {
    const print = content(U.paper(lang));
    publicOnly(print, lang);
    assert.doesNotMatch(print, /<(?:details|summary|button)\b|data:application/);
    for (const editing of [true, false]) {
      const markup = content(U.sheet(lang, editing, ["held", "higher"]));
      publicOnly(markup, lang);
      assert.equal(markup.includes('data-aid="truck"'), !editing);
      assert.equal(markup.includes('data-aid="weight"'), !editing);
      assert.ok(
        markup.includes(lang === "es" ? "precio de esta mudanza" : "How is this move priced?"),
      );
      assert.equal(markup.includes('data-aid="more"'), !editing);
      assert.equal(markup.includes(A.words.returnToWork[lang === "es" ? 1 : 0]), editing);
      assert.equal(markup.match(/<details[^>]* open>/g)?.length, 2);
      assert.equal(markup.match(/<details /g)?.length, 10);
      assert.ok(markup.includes('data-aid="paper"'));
      for (const btn of markup.matchAll(/<button [^>]*>/g))
        assert.ok(btn[0].includes('type="button"'));
    }
  });
}

test("only explicit taps print, download a blank packet or switch to other tools. Escape forgets the selection", () => {
  const actions = [],
    events = {};
  const dialog = {
    open: false,
    innerHTML: "",
    lang: "",
    addEventListener(key, fn) {
      events[key] = fn;
    },
    showModal() {
      this.open = true;
    },
    close() {
      this.open = false;
    },
    replaceChildren() {
      this.innerHTML = "";
    },
    setAttribute(key, value) {
      assert.equal(key, "aria-labelledby");
      assert.equal(value, "truck-title");
    },
    removeAttribute(key) {
      if (key === "lang") this.lang = "";
    },
  };
  const track = aidAdapter(dialog);
  const controller = U.controller(dialog, {
    truck: (lang) => actions.push(["truck", lang]),
    weight: (lang) => actions.push(["weight", lang]),
    more: () => actions.push("more"),
    print: (page) => actions.push(content(page)),
    packet: (lang) => actions.push(lang),
  });
  const tap = (aid) =>
    events.click({
      preventDefault() {},
      stopPropagation() {},
      target: track.target(aid),
    });
  controller.open("es", true);
  assert.equal(dialog.lang, "es");
  track.topic("sent").open = true;
  tap("switch");
  assert.equal(dialog.lang, "en");
  assert.ok(dialog.innerHTML.includes('data-aid-topic="sent" open'));
  tap("truck");
  tap("weight");
  tap("more");
  assert.equal(dialog.open, true);
  assert.deepEqual(actions, []);
  tap("print");
  tap("paper");
  assert.deepEqual(actions, [content(U.paper("en")), "EN"]);
  assert.equal(content(controller.forPrint()), actions[0]);
  events.cancel({ preventDefault() {} });
  assert.equal(controller.forPrint(), null);
  assert.equal(dialog.innerHTML, "");
  controller.open('"><script>', false);
  assert.equal(dialog.innerHTML, content(U.sheet("en")));
  tap("switch");
  tap("paper");
  tap("more");
  assert.equal(dialog.open, false);
  assert.deepEqual(actions.slice(2), ["ES", "more"]);
  controller.open("es", false);
  tap("truck");
  assert.equal(dialog.open, false);
  assert.deepEqual(actions.at(-1), ["truck", "es"]);
  controller.open("es", false);
  tap("weight");
  assert.equal(dialog.open, false);
  assert.deepEqual(actions.at(-1), ["weight", "es"]);
});
