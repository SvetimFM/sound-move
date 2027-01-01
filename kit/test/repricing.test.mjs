import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-repricing.mjs";
import * as A from "../src/assistance.mjs";
import * as V from "../src/repriceview.mjs";
import * as R from "../src/repricing.mjs";
import { content } from "../src/ui.mjs";
import * as Urgent from "../src/urgent.mjs";
import { aidAdapter } from "./aid-adapter.mjs";

const vectors = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/estimate-changes.json", import.meta.url), "utf8"),
);

test("published keys, routing choices, controls and iPhone references match", () => {
  assert.equal(source(), readFileSync(destination, "utf8"));
  assert.deepEqual(R.start.options, ["wa", "us", "other"]);
  assert.deepEqual(R.timing.wa.options, ["waBefore", "waStarted", "waUnknown"]);
  assert.deepEqual(R.timing.us.options, ["usBefore", "usPart", "usAfter", "usUnknown"]);
  assert.deepEqual(R.links, {
    waRule: "https://app.leg.wa.gov/wac/default.aspx?cite=480-15-660",
    usGuide: "https://www.fmcsa.dot.gov/protect-your-move/how-to/subpartD",
    usForms: "https://www.fmcsa.dot.gov/protect-your-move/blank-document-warning",
    usRule:
      "https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-375/subpart-D/section-375.401",
    usBinding:
      "https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-375/subpart-D/section-375.403",
    usOpen:
      "https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-375/subpart-D/section-375.405",
  });
  const routes = [];
  function walk(picks) {
    assert.ok(picks.length <= 3);
    const page = R.review(picks);
    assert.deepEqual(page.path, picks);
    if (!page.options.length) {
      assert.equal(page.title, "result");
      routes.push(page.path);
      return;
    }
    assert.equal(page.sites, undefined);
    assert.equal(page.script, undefined);
    for (const k of page.options) walk([...picks, k]);
  }
  walk([]);
  assert.equal(vectors.length, 56);
  assert.deepEqual(
    routes,
    vectors.map((x) => x.path),
  );
  for (const row of vectors) {
    const result = R.review(row.path);
    assert.equal(result.note, row.lead);
    assert.deepEqual(result.script, row.ask);
    assert.deepEqual(result.notes, row.notes);
    assert.deepEqual(result.sites, row.links);
  }
});
test("nothing from an impossible choice can select a jurisdiction or create a link", () => {
  for (const path of [
    null,
    false,
    "wa",
    {},
    ["usPart"],
    ["us", "waBefore"],
    ["wa", "usUnknown", "required"],
    ["us", "items"],
    ["other", "usBefore"],
    ["other", "size", "bill"],
    ["wa", "waStarted", "items", "us"],
    ["other", "usRule"],
    [null],
    [["us"]],
    ["us", {}],
    ["toString"],
    ["__proto__"],
    ["other", "constructor"],
    ["wa", "waStarted", '"><img src=x>'],
    Array(1),
    ["unknown"],
  ])
    assert.equal(R.review(path), null);
  assert.equal(R.outcome("wa", "constructor"), null);
  assert.equal(R.outcome("__proto__", "items"), null);
  assert.equal(R.outcome("us", ""), null);
});
function live() {
  const listeners = {},
    outside = [];
  const dialog = {
    open: false,
    lang: "",
    addEventListener(k, f) {
      listeners[k] = f;
    },
    showModal() {
      this.open = true;
    },
    close() {
      this.open = false;
    },
    setAttribute(key, value) {
      assert.equal(key, "aria-labelledby");
      assert.equal(value, "truck-title");
    },
    removeAttribute(key) {
      if (key === "lang") this.lang = "";
    },
    replaceChildren() {
      this.innerHTML = "";
    },
    send(k, target) {
      const event = { target, preventDefault() {}, stopPropagation() {} };
      listeners[k](event);
    },
  };
  const ui = aidAdapter(dialog);
  const session = Urgent.controller(
    dialog,
    new Proxy({}, { get: (_, key) => () => outside.push(key) }),
  );
  return { ui, dialog, session, outside, fire: (node) => dialog.send("click", node) };
}
function safe(page, html, t, index) {
  assert.ok(html.includes(A.words.danger[index]));
  assert.ok(html.indexOf(A.words.danger[index]) < html.indexOf('id="price-question"'));
  assert.ok(html.includes(t(page.title)) && html.includes(t(page.note)));
  assert.doesNotMatch(
    html,
    /<(?:input|form|textarea|iframe|object|script|img|select|embed)\b|data-act=|download=|mailto:|sms:|javascript:|data-aid="(?:paper|weight|truck|more|print)"/i,
  );
  assert.equal(
    [...html.matchAll(/<button /g)].length,
    [...html.matchAll(/<button (?:[^>]* )?type="button"/g)].length,
  );
  assert.deepEqual(
    [...html.matchAll(/href="tel:([^"]+)"/g)].map((m) => m[1]),
    Object.values(A.phones),
  );
  assert.deepEqual(
    [
      ...html.matchAll(
        /href="(https:[^"]+)" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer"/g,
      ),
    ].map((m) => m[1]),
    (page.sites ?? []).map((k) => R.links[k]),
  );
  assert.equal(html.match(/href=/g).length, 2 + (page.sites?.length ?? 0));
  assert.ok(html.includes('data-aid="held"') && html.includes('data-aid="higher"'));
  assert.deepEqual(
    [...html.matchAll(/data-aid="option" data-price="(\w+)"/g)].map((m) => m[1]),
    page.options,
  );
  assert.equal(html.includes('data-aid="back"'), !!page.path.length);
  assert.equal(html.includes('data-aid="restart"'), !!page.path.length);
}
for (const [index, lang] of ["en", "es"].entries()) {
  const t = R.language(lang);
  test(`${lang} · all 56 answers give a usable question without a private file, even over an editor`, () => {
    for (const { path, ask, notes, links } of vectors) {
      const { dialog, session, ui, outside } = live();
      const editing = path[0] === "wa" || index === 1;
      session.open(lang, editing, "higher");
      if (!editing) assert.equal(ui.topic("higher").open, true);
      ui.topic("higher").open = true;
      ui.topic("sent").open = true;
      assert.ok(dialog.innerHTML.includes(t("entry")));
      ui.tap("price");
      const picks = [];
      safe(R.review(picks), dialog.innerHTML, t, index);
      for (const key of path) {
        const btn = ui.button("option", key);
        assert.ok(btn);
        ui.tap("option", key);
        picks.push(key);
        safe(R.review(picks), dialog.innerHTML, t, index);
        assert.equal(ui.focus, "#price-question");
      }
      const html = dialog.innerHTML;
      const request = ask.map(t).join(" ");
      assert.ok(html.includes(`<blockquote>“${request}”</blockquote>`));
      assert.ok(request.length < 300 && request.endsWith(t("only")));
      assert.doesNotMatch(
        request,
        /(?:my address|I (?:agree|accept|approve|authorize|will pay)|fraud|scam|estafa|fraude|mi dirección|acepto|autorizo|pagaré|\$|%|\d{3})/i,
      );
      if (index)
        assert.ok(html.includes(`<p lang="en">“${ask.map(R.language("en")).join(" ")}”</p>`));
      for (const phrase of [
        "record",
        "date",
        "why",
        "safety",
        "scopeNote",
        "personal",
        ...notes,
        ...links,
      ])
        assert.ok(html.includes(t(phrase)), phrase);
      if (!links.length)
        assert.doesNotMatch(html, /FMCSA · |WAC 480|49 CFR|mutual agreement|acuerdo mutuo/);
      const printed = content(session.forPrint());
      assert.equal(printed, content(Urgent.paper(lang)));
      for (const key of ["waStandard", "usStandard"]) assert.ok(printed.includes(t(key)));
      assert.doesNotMatch(printed, /price-question|data-price|data-aid=/);
      assert.ok(!printed.includes(request));
      ui.tap("switch");
      const alternate = R.language(index ? "en" : "es");
      assert.ok(
        dialog.innerHTML.includes(`<blockquote>“${ask.map(alternate).join(" ")}”</blockquote>`),
      );
      ui.tap("back");
      assert.equal(ui.focus, "#price-question");
      assert.ok(dialog.innerHTML.includes(alternate("reason")));
      assert.ok(!dialog.innerHTML.includes(request));
      ui.tap("higher");
      assert.equal(ui.topic("higher").open, true);
      assert.equal(ui.topic("sent").open, true);
      assert.equal(ui.focus, "price");
      assert.equal(ui.scroll, "price");
      ui.tap("price");
      assert.equal(ui.button("restart"), undefined);
      ui.tap("held");
      assert.equal(ui.topic("held").open, true);
      assert.equal(ui.topic("higher").open, true);
      assert.equal(ui.focus, '[data-aid-topic="held"] summary');
      ui.tap("close");
      assert.equal(session.forPrint(), null);
      assert.deepEqual(outside, []);
    }
  });
}
test("a button is valid only in its own panel and current expanded section", () => {
  const { dialog, session, ui, fire, outside } = live();
  session.open("es", false);
  const start = ui.button("price");
  const first = dialog.innerHTML;
  fire(start);
  assert.equal(dialog.innerHTML, first);
  start.parent = ui.topic("crew");
  start.parent.open = true;
  fire(start);
  assert.equal(dialog.innerHTML, first);
  start.parent = ui.topic("higher");
  start.parent.open = true;
  const truck = ui.button("truck");
  fire(start);
  const wa = ui.button("option", "wa");
  const us = ui.button("option", "us");
  const close = ui.button("close");
  const before = dialog.innerHTML;
  for (const option of [truck, start, ui.target("weight"), ui.target("option", "bill")]) {
    fire(option);
    assert.equal(dialog.innerHTML, before);
  }
  wa.dataset.price = "us";
  fire(wa);
  assert.equal(dialog.innerHTML, before);
  wa.dataset.price = "wa";
  wa.dataset.aid = "close";
  fire(wa);
  assert.equal(dialog.innerHTML, before);
  wa.dataset.aid = "option";
  wa.disabled = true;
  fire(wa);
  assert.equal(dialog.innerHTML, before);
  wa.disabled = false;
  ui.tap("switch");
  fire(wa);
  assert.ok(dialog.innerHTML.includes("Which trip is this?"));
  ui.tap("option", "wa");
  ui.tap("option", "waStarted");
  ui.tap("option", "items");
  assert.match(dialog.innerHTML, /WAC 480-15-660/);
  ui.tap("restart");
  fire(us);
  assert.ok(dialog.innerHTML.includes("Which trip is this?"));
  ui.tap("option", "us");
  ui.tap("option", "usPart");
  ui.tap("option", "size");
  assert.doesNotMatch(dialog.innerHTML, /WAC 480/);
  assert.match(dialog.innerHTML, /before loading|loading began/);
  const back = ui.button("back");
  fire(back);
  const intermediate = dialog.innerHTML;
  fire(back);
  assert.equal(dialog.innerHTML, intermediate);
  fire(close);
  fire(truck);
  assert.ok(dialog.open);
  dialog.send("cancel");
  assert.equal(ui.focus, "price");
  dialog.send("cancel");
  assert.equal(dialog.open, false);
  fire(truck);
  assert.deepEqual(outside, []);
  assert.equal(dialog.innerHTML, "");
  session.open("en", true);
  assert.equal(ui.topic("higher").open, false);
  assert.equal(ui.button("truck"), undefined);
});
test("the public invitation is short. Printing with scripting off retains both timing checks", () => {
  for (const [index, lang] of ["en", "es"].entries()) {
    const t = R.language(lang);
    const offline = content(V.invitation(lang, false));
    assert.ok(offline.includes(t("waStandard")) && offline.includes(t("usStandard")));
    const initial = content(Urgent.fallback({ ES: "", EN: "" }));
    for (const k of ["waStandard", "usStandard"]) assert.ok(initial.includes(t(k)));
    assert.ok(initial.includes(A.words.higherAction[index]));
    assert.doesNotMatch(offline, /button|data-aid=|href=/);
  }
});
