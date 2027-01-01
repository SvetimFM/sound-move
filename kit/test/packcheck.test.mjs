import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-packing.mjs";
import { content } from "../src/markup.mjs";
import { reasons, text, tokens } from "../src/packcheck.mjs";
import { copy, groups, links, phrases } from "../src/packingwords.mjs";
import * as View from "../src/packview.mjs";

const examples = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/packing-attention.json", import.meta.url), "utf8"),
).cases;
test("local name checks agree with the hand-checked English and Spanish cases", () => {
  assert.ok(examples.length >= 300);
  for (const [label, note, expected] of examples) {
    assert.deepEqual(reasons(label, note), expected, `${label} · ${note}`);
    assert.deepEqual(reasons(label.toUpperCase(), note.toUpperCase()), expected);
    assert.deepEqual(reasons(label.normalize("NFD"), note.normalize("NFD")), expected);
  }
});
test("a phrase for an accessory does not mask a second item on the same line", () => {
  for (const [group, list] of Object.entries(phrases)) {
    for (const entry of list) {
      if (group === "ignore") {
        assert.deepEqual(reasons(entry), [], entry);
        assert.deepEqual(reasons(`${entry} · gasolina`), ["chemical"], entry);
        assert.deepEqual(reasons(`gasoline + ${entry}`), ["chemical"], entry);
        assert.deepEqual(reasons(entry, "keys and medications"), ["health", "essential"], entry);
      } else {
        assert.ok(reasons(entry).includes(group), entry);
        assert.ok(reasons("lamp", entry).includes(group), entry);
        assert.ok(reasons(`xx, ${tokens(entry).join(" - ")} / yy`).includes(group), entry);
      }
    }
  }
});
test("fixed links and bilingual terms match the checked-in phone rules", () => {
  assert.equal(readFileSync(destination, "utf8"), source(), "Run node kit/make-packing.mjs");
  for (const [k, url] of Object.entries(links)) {
    const parsed = new URL(url);
    assert.equal(parsed.protocol, "https:");
    assert.equal(parsed.search + parsed.hash + parsed.username + parsed.password, "");
    assert.ok(
      [
        "www.fmcsa.dot.gov",
        "www.utc.wa.gov",
        "www.aphis.usda.gov",
        "kingcounty.gov",
        "seattle.gov",
        "alert.seattle.gov",
        "doh.wa.gov",
      ].includes(parsed.hostname),
    );
    assert.ok(copy[k]);
  }
  for (const [key, group] of Object.entries(groups)) {
    assert.ok(group.links.length > 0 && group.links.every((k) => links[k]));
    assert.ok(text("en").title(key) !== text("es").title(key));
    assert.ok(text("en").advice(key) !== text("es").advice(key));
  }
  for (const pair of Object.values(copy)) assert.ok(pair[0] && pair[1] && pair[0] !== pair[1]);
});
test("length and repetition do not turn an unknown word into an approval or amplify a warning", () => {
  const token = "x".repeat(90000);
  assert.deepEqual(reasons(token), []);
  assert.deepEqual(reasons(`meds ${token} PROPANO`), ["chemical", "health"]);
  const many = "pesticidas, pilas, botellas y cajas ".repeat(2000);
  assert.deepEqual(reasons(`${many}HISSING BATTERY`), ["urgent", "chemical", "power"]);
  for (const value of [null, [], {}, 0, false, undefined]) assert.deepEqual(reasons(value), []);
  assert.ok(text("en").t("limitations").includes("no match"));
});

test("a thousand-row moving list has bounded tag summaries, with urgent directions before other reminders", () => {
  const items = Array.from({ length: 1000 }, (_, i) => ({
    id: `synthetic-only-2197 reference ${i}`,
    number: i + 1,
    type: i % 2 ? "item" : "box",
    disposition: "move",
    label:
      i === 999
        ? "synthetic-only-2197 hissing battery"
        : `synthetic-only-2197 ${i % 2 === 0 ? "Paint" : "dog bed"} ${i}${"!".repeat(80)}`,
  }));
  const index = View.check(items);
  assert.equal(index.size, 501);
  const body = content(View.sheet({ items }, "en").body);
  assert.match(body, /Lines to review · 501/);
  assert.match(body, /Lines to review · 500/);
  assert.ok(body.indexOf("911") < body.indexOf("Item 1000"));
  assert.ok(body.indexOf("Item 1000") < body.indexOf("Box 01"));
  assert.doesNotMatch(body, /synthetic-only-2197|<input/);
  assert.ok(body.length < 22000);
  assert.doesNotMatch(content(View.paper("es")), /Artículo 1000|Caja 01/);
  assert.doesNotMatch(
    content(View.sheet({ items }, "es", items[999].id).body),
    /synthetic-only-2197|Caja 01/,
  );
});

test("back and translation restore open topics and position without copying private markup", () => {
  const cards = ["health", "plant", "cold"].map((key) => ({
    dataset: { pack: `group-${key}` },
    open: key !== "cold",
    innerHTML: "private name",
  }));
  const log = [],
    scroller = { scrollTop: 451 };
  const dialog = {
    querySelector: (selector) =>
      selector === ".pack-check"
        ? scroller
        : { focus: () => log.push(selector), scrollIntoView: (o) => log.push(o.block) },
    querySelectorAll: (selector) =>
      selector.endsWith("[open]") ? cards.filter((x) => x.open) : cards,
  };
  const before = View.position(dialog, { lang: "es", id: "" });
  assert.deepEqual(before, {
    lang: "es",
    id: "",
    offset: 451,
    topics: ["group-health", "group-plant"],
  });
  for (const returning of [false, true]) {
    for (const card of cards) card.open = !card.open;
    scroller.scrollTop = 0;
    View.restore(dialog, before, returning);
    assert.deepEqual(
      cards.map((x) => x.open),
      [true, true, false],
    );
    assert.equal(scroller.scrollTop, 451);
  }
  assert.deepEqual(log, [
    'button[data-act="packLanguage"]',
    'button[data-act="cleanStart"]',
    "nearest",
  ]);
});
test("printable check covers all reminders and carries the public contacts, even without a connection", () => {
  for (const lang of ["en", "es"]) {
    const w = text(lang),
      page = content(View.paper(lang));
    for (const key of Object.keys(groups)) assert.ok(page.includes(w.title(key)));
    for (const value of ["1-888-333-9882", "1-888-368-7238", "206-296-4692"])
      assert.ok(page.includes(value));
    const sheet = content(View.sheet(null, lang).body);
    assert.match(sheet, /aria-describedby="pack-privacy" data-act="packPrint"/);
    assert.match(sheet, /headers and footers|encabezados y pies/);
  }
});
