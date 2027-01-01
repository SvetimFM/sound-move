import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import test from "node:test";
import { createContext, Script } from "node:vm";
import { buildCleanout } from "../build-cleanout.mjs";
import { destination, examples, source, vectors } from "../make-cleanout.mjs";
import * as Check from "../src/cleanout.mjs";
import {
  checked,
  phones,
  products,
  reviewBy,
  sites,
  sources,
  words,
} from "../src/cleanoutdata.mjs";
import * as View from "../src/cleanview.mjs";
import { content, html } from "../src/markup.mjs";

const routes = {
  ask: ["vehicle", "unclear"],
  county: ["oil", "spray", "cells", "gas", "fuel", "cleaner", "pesticide", "bulb"],
  other: ["latex", "meds", "needles"],
};
const all = Object.values(routes).flat();
const review = (lang, selected, day = checked) =>
  Check.change({ ...Check.start(lang, day), selected }, "review", "", checked);
const has = (markup, text) => assert.ok(markup.includes(content(html`${text}`)), text);

test("every combination of household choices has exactly its own destinations", () => {
  assert.equal(products.length, 13);
  assert.deepEqual(products.map((p) => p.id).sort(), [...all].sort());
  assert.deepEqual(Check.answers(null), { ask: [], other: [], county: [] });
  for (let i = 0; i < 2 ** all.length; i++) {
    const ids = all.filter((_, j) => (i & (1 << j)) !== 0);
    const output = Check.answers(["bogus", "<script>", "__proto__", ...ids, ...ids]);
    for (const [key, list] of Object.entries(routes)) {
      assert.deepEqual(
        output[key].map((p) => p.id),
        list.filter((id) => ids.includes(id)),
        `${i}: ${key}`,
      );
    }
  }
});

test("help is always available, but the site calendar only follows a county category", () => {
  for (const [i, lang] of ["en", "es"].entries()) {
    const t = Check.words(lang);
    const initial = Check.start(lang, checked);
    for (const s of [
      View.page(initial, checked),
      View.sheet(initial, checked).body,
      View.fallback(lang),
      View.paper(initial, checked),
    ]) {
      const body = content(s);
      for (const line of [
        "urgent",
        "emergency",
        "household",
        "hours",
        "help",
        "home",
        "access",
        "excludes",
      ])
        has(body, t(line));
      has(body, phones.county);
      assert.ok(!body.includes('id="co-calendar"'));
    }
    for (const item of products) {
      const d = review(lang, [item.id]);
      const interactive = content(View.page(d, checked));
      assert.equal(interactive.includes('id="co-calendar"'), item.path === "county");
      for (const body of [
        interactive,
        content(View.sheet(d, checked).body),
        content(View.paper(d, checked)),
      ]) {
        has(body, item.label[i]);
        has(body, item.guidance[i]);
        has(body, t("script"));
        if (item.path !== "county" && item.path !== "ask") has(body, phones[item.path]);
        assert.equal(body.includes("35101 W Valley Hwy S"), item.path === "county");
        assert.ok(!body.includes("1101 Outlet") && !body.includes("35105"));
        assert.ok(!body.includes(item.guidance[1 - i]));
        for (const other of products.filter((p) => p !== item))
          assert.ok(!body.includes(other.guidance[i]));
      }
    }
    const sheet = content(View.paper(review(lang, all), checked));
    has(sheet, t("alt"));
    has(sheet, t("instructions"));
    has(sheet, t("checked"));
    assert.ok(sheet.indexOf(t("ask")) < sheet.indexOf(t("other")));
    assert.ok(sheet.indexOf(t("other")) < sheet.indexOf(t("county")));
    assert.doesNotMatch(sheet, /<input|<details|<button|data-id=/);
    for (const contact of Object.values(phones)) has(sheet, contact);
    for (const site of sites) has(sheet, site.address);
  }
});

test("every label and route has two languages, a local phone or public service, and a fixed source", () => {
  assert.deepEqual(phones, {
    county: "206-296-4692",
    paint: "855-724-6809",
    medicine: "844-482-5322",
    sharps: "206-263-9566",
  });
  for (const pair of [...Object.values(words), ...products.flatMap((p) => [p.label, p.guidance])]) {
    assert.equal(pair.length, 2);
    assert.ok(pair.every((s) => typeof s === "string" && s.trim() && s === s.trim()));
    assert.notEqual(pair[0], pair[1]);
  }
  for (const link of [...Object.values(sources), ...products.map((p) => p.source)]) {
    const u = new URL(link);
    assert.equal(u.protocol, "https:");
    assert.equal(u.username + u.password + u.search + u.hash + u.port, "");
    assert.ok(
      [
        "kingcounty.gov",
        "seattle.gov",
        "alert.seattle.gov",
        "www.paintcare.org",
        "doh.wa.gov",
        "www.fmcsa.dot.gov",
      ].includes(u.hostname),
    );
  }
  for (const lang of ["en", "es"]) {
    const markup = content(View.page(review(lang, all), checked));
    for (const link of [...Object.values(sources), ...products.map((p) => p.source)])
      has(markup, link);
    const links = [...markup.matchAll(/<a [^>]+>/g)].map((r) => r[0]);
    assert.ok(links.length > products.length);
    for (const a of links)
      if (!a.includes("tel:")) {
        assert.match(a, /rel="noopener noreferrer" referrerpolicy="no-referrer" target="_blank"/);
      }
  }
});

test("Seattle dates ignore the traveler's time zone and follow the change of clocks", () => {
  for (const [iso, local] of [
    ["2026-12-28T07:59:59Z", "2026-12-27"],
    ["2026-12-28T08:00:00Z", checked],
    ["2027-03-14T07:59:59Z", "2027-03-13"],
    ["2027-03-14T08:00:00Z", "2027-03-14"],
    ["2027-03-15T06:59:59Z", "2027-03-14"],
    ["2027-03-15T07:00:00Z", "2027-03-15"],
    ["2027-11-07T07:59:59Z", "2027-11-07"],
    ["2027-11-08T07:59:59Z", "2027-11-07"],
    ["2027-11-08T08:00:00Z", "2027-11-08"],
  ])
    assert.equal(Check.seattleDay(new Date(iso)), local);
  assert.equal(Check.seattleDay(new Date(Number.NaN)), "");
  assert.equal(Check.shift("2028-02-28", 1), "2028-02-29");
  assert.equal(Check.shift("2028-03-01", -1), "2028-02-29");
  assert.equal(Check.shift("2027-02-28", 1), "2027-03-01");
  assert.equal(Check.shift(checked, 8), "");
  assert.equal(Check.shift(checked, -1.5), "");
  for (const key of [
    "2026-12-28\n",
    "2027-02-29",
    "26-12-28",
    "2027-02-30",
    "2027-1-01",
    "",
    null,
    1,
    {},
    ["2027-02-25"],
  ]) {
    assert.equal(Check.validDay(key), false);
    assert.deepEqual(Check.dates(key, checked), { reason: "invalid", sites: [] });
  }
});

test("the 91 checked days and each next day match independently transcribed weekly and holiday hours", () => {
  // Starts on a Monday. Sunday is the last column here. New Year's Day is the only holiday inside this window.
  const patterns = { north: "99----9", south: "---999-", factoria: "-888899", algona: "88-8899" };
  const calendar = Array.from({ length: 91 }, (_, i) =>
    new Date(Date.UTC(2026, 11, 28 + i)).toISOString().slice(0, 10),
  );
  assert.equal(calendar.at(0), checked);
  assert.equal(calendar.at(-1), reviewBy);
  const hours = (pattern, i) => {
    if (calendar[i] === "2027-01-01") return "holiday";
    const slot = pattern[i % 7];
    return slot === "-" ? "closed" : `normal${slot}`;
  };
  calendar.forEach((day, index) => {
    const expected = Object.entries(patterns).map(([id, pattern]) => {
      const value = hours(pattern, index);
      let next = null;
      if (!value.startsWith("normal")) {
        const later = calendar.findIndex(
          (_, j) => j > index && hours(pattern, j).startsWith("normal"),
        );
        if (later >= 0) next = { day: calendar[later], hours: hours(pattern, later) };
      }
      return { id, hours: value, next };
    });
    assert.deepEqual(Check.dates(day, checked), { reason: null, sites: expected }, day);
    assert.deepEqual(Check.dates(day, day), { reason: null, sites: expected }, day);
  });
  for (const site of sites) {
    for (const day of [
      "2026-11-26",
      "2027-11-25",
      "2028-11-23",
      "2029-11-22",
      "2030-11-28",
      "2026-12-25",
      "2027-12-25",
      "2028-01-01",
    ])
      assert.equal(Check.posted(site, day), "holiday", day);
    for (const day of ["2026-11-19", "2027-11-24", "2027-11-26", "2026-12-24"])
      assert.notEqual(Check.posted(site, day), "holiday");
    assert.equal(
      Check.posted(site, "2027-07-04") === "holiday",
      ["north", "south"].includes(site.id),
    );
  }
});

test("an invalid clock or date with no confirmed hours leaves only the question and directory", () => {
  for (const [day, today, reason] of [
    [reviewBy, "", "expired"],
    [checked, "2026-12-27", "expired"],
    [reviewBy, "2027-03-29", "expired"],
    ["2027-03-29", checked, "expired"],
    [checked, "2026-12-29", "past"],
    ["2027-02-29", checked, "invalid"],
  ]) {
    assert.deepEqual(Check.dates(day, today), { reason, sites: [] });
    for (const lang of ["en", "es"]) {
      const d = review(lang, ["gas"], day);
      for (const markup of [
        View.paper(d, today),
        View.page(d, today),
        View.sheet(d, today).body,
      ].map(content)) {
        has(markup, Check.text(reason, lang));
        has(markup, sources.locations);
        has(markup, phones.county);
        has(markup, Check.text("checked", lang));
        assert.doesNotMatch(markup, /35101|12550|13800|8100 2nd/);
      }
    }
  }
});

test("one check survives editing and language changes and disappears on reset", () => {
  let d = Check.start("unexpected", checked);
  const op = (key, id) => {
    d = Check.change(d, key, id, checked);
  };
  op("review");
  assert.equal(d.show, false);
  op("toggle", "unknownID");
  op("toggle", "oil");
  op("toggle", "cells");
  op("toggle", "oil");
  op("review");
  op("toggle", "meds");
  op("language");
  assert.deepEqual(d, { selected: ["cells"], lang: "es", day: checked, show: true });
  op("earlier");
  assert.equal(d.day, checked);
  op("later");
  assert.equal(d.day, "2026-12-29");
  op("earlier");
  assert.equal(d.day, checked);
  op("date", reviewBy);
  op("later");
  assert.equal(d.day, reviewBy);
  op("date", "2027-01-00");
  assert.equal(d.day, "");
  op("today");
  op("edit");
  op("language");
  op("toggle", "latex");
  op("review");
  assert.deepEqual(d, { selected: ["cells", "latex"], lang: "en", day: checked, show: true });
  op("clear");
  assert.deepEqual(d, Check.start("en", checked));
});

test("both offline files are small, restrict scripts and leave both help lines available without JavaScript", () => {
  const digest = (body) => createHash("sha256").update(body).digest("base64");
  assert.throws(() => buildCleanout("unknown"));
  for (const lang of ["en", "es"]) {
    const body = buildCleanout(lang);
    assert.ok(Buffer.byteLength(body) < 72 * 1024);
    assert.ok(body.startsWith(`<!doctype html>\n<html lang="${lang}">`));
    const script = body.match(/<script>([\s\S]+?)<\/script>/)[1];
    const style = body.match(/<style>([\s\S]+?)<\/style>/)[1];
    assert.equal(body.match(/<script/g).length, 1);
    assert.match(
      body,
      /default-src 'none';.*connect-src 'none'; base-uri 'none'; object-src 'none'; form-action 'none'/,
    );
    for (const [kind, source] of [
      ["style", style],
      ["script", script],
    ])
      assert.ok(body.includes(`${kind}-src 'sha256-${digest(source)}'`));
    assert.doesNotMatch(
      body,
      /localStorage|sessionStorage|indexedDB|navigator\.|fetch\(|sendBeacon|WebSocket|XMLHttpRequest|document\.cookie|\.geolocation|\.postMessage|<iframe|<img|<form|<script src=|<link /,
    );
    const backup = body.split('<div id="cleanout">')[1].split('<div id="clean-paper">')[0];
    for (const code of [lang, lang === "es" ? "en" : "es"]) {
      const segment = backup.split(`<section class="co co-basic" lang="${code}">`)[1];
      for (const name of ["urgent", "fallback", "correction", "hours", "home", "checked"])
        has(segment, Check.text(name, code));
      for (const number of Object.values(phones)) has(segment, number);
    }
  }
});

function target() {
  const handlers = {};
  return {
    addEventListener(key, fn) {
      handlers[key] = fn;
    },
    send(key, which) {
      handlers[key]({ target: which });
    },
    setAttribute() {},
    focus() {},
    scrollIntoView() {},
    querySelector() {
      return null;
    },
    innerHTML: "",
    replaceChildren() {
      this.innerHTML = "";
    },
  };
}

test("the exact small page handles changed dates, print dismissal, expiry in a reopened tab, and page teardown", () => {
  let instant = "2026-12-28T13:00:00Z";
  class TestDate extends Date {
    constructor(...args) {
      super(...(args.length ? args : [instant]));
    }
  }
  for (const lang of ["en", "es"]) {
    instant = "2026-12-28T13:00:00Z";
    const document = target(),
      window = target(),
      app = target(),
      paper = target(),
      count = target(),
      reviewButton = target(),
      field = { id: "co-calendar", focus() {} },
      results = target(),
      preview = target();
    let focused = false;
    preview.hidden = true;
    preview.querySelector = () => ({
      focus() {
        focused = true;
      },
    });
    document.documentElement = { lang };
    document.getElementById = (id) => ({ cleanout: app, "clean-paper": paper })[id];
    window.scrollTo = () => {};
    let refresh;
    window.setInterval = (f, ms) => {
      assert.equal(ms, 60000);
      refresh = f;
    };
    let printed = "";
    window.print = () => {
      window.send("beforeprint");
      printed = paper.innerHTML;
    };
    app.querySelector = (name) =>
      ({
        ".co-count": count,
        '[data-id="review"][data-act="clean"]': reviewButton,
        "#co-calendar": field,
        "#co-times": results,
        ".co-preview": preview,
      })[name] ?? target();
    app.contains = (el) => Boolean(el?.dataset) || el === field;
    const body = buildCleanout(lang).match(/<script>([\s\S]+?)<\/script>/)[1];
    new Script(body).runInContext(
      createContext(
        { window, document, Date: TestDate },
        { codeGeneration: { strings: false, wasm: false } },
      ),
    );
    const press = (id, extra = "") => {
      const control = {
        dataset: { id, extra },
        setAttribute(key, value) {
          this[key] = value;
        },
      };
      app.send("click", { closest: () => control });
      return control;
    };
    assert.equal(press("toggle", "oil")["aria-pressed"], "true");
    assert.equal(press("toggle", "oil")["aria-pressed"], "false");
    assert.ok(reviewButton.disabled);
    assert.equal(press("toggle", "gas")["aria-pressed"], "true");
    assert.ok(!reviewButton.disabled);
    assert.ok(count.textContent.endsWith(" · 1"));
    press("language");
    assert.notEqual(document.documentElement.lang, lang);
    press("language");
    press("review");
    has(app.innerHTML, "35101");
    field.value = "2027-01-01";
    app.send("input", field);
    assert.equal(results.innerHTML.split(Check.text("holiday", lang)).length - 1, 4);
    app.send("change", { id: "co-calendar", value: checked });
    has(results.innerHTML, Check.text("holiday", lang));
    field.value = "";
    app.send("input", field);
    has(results.innerHTML, Check.text("invalid", lang));
    assert.doesNotMatch(results.innerHTML, /35101/);
    press("today");
    assert.equal(field.value, checked);
    press("later");
    assert.equal(field.value, "2026-12-29");
    press("preview");
    assert.ok(focused && !preview.hidden);
    assert.equal(printed, "");
    press("print");
    has(printed, "35101");
    has(printed, Check.displayDay(field.value, lang));
    assert.equal(paper.innerHTML, "");
    window.send("beforeprint");
    has(paper.innerHTML, "35101");
    window.send("afterprint");
    assert.equal(paper.innerHTML, "");
    document.hidden = true;
    instant = "2027-03-29T20:10:00Z";
    refresh();
    document.hidden = false;
    document.send("visibilitychange");
    assert.equal(field.disabled, true);
    has(results.innerHTML, Check.text("expired", lang));
    assert.doesNotMatch(results.innerHTML, /35101/);
    window.send("beforeprint");
    has(paper.innerHTML, Check.text("expired", lang));
    window.send("pagehide");
    window.send("pageshow");
    assert.equal(paper.innerHTML, "");
    assert.doesNotMatch(app.innerHTML, /aria-pressed="true"|data-route/);
    has(app.innerHTML, Check.text("prompt", lang));
  }
});

test("regenerate the checked-in iPhone words and shared calendar together", () => {
  assert.equal(readFileSync(destination, "utf8"), source(), "Run node kit/make-cleanout.mjs");
  assert.equal(readFileSync(examples, "utf8"), vectors(), "Run node kit/make-cleanout.mjs");
});
