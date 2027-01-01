import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Words from "../src/depositwords.mjs";
import { depositAdapter } from "./deposit-adapter.mjs";
import { guide, surface } from "./guide-runtime.mjs";
import * as Demo from "./helpers.mjs";

test("B1993 • a leading offer and its revision heading have independent levels from the other offers", () => {
  const b = Demo.guide();
  assert.equal(b.offers.length, 2);
  let leadRevision = false,
    otherRevision = false;
  for (const id of [null, ...b.offers.map((x) => x.id)]) {
    const markup = Demo.show({ ...b, selected: id }, "movers");
    const cards = [...markup.matchAll(/<article id="offer-[^>]*>[\s\S]*?<\/article>/g)].map(
      (m) => m[0],
    );
    assert.equal(cards.length, 2);
    for (const [i, row] of cards.entries()) {
      assert.match(row, i === 0 ? /class="line title-line"><h2>/ : /class="line title-line"><h3>/);
      if (!row.includes('class="changes"')) continue;
      if (i === 0) leadRevision = true;
      else otherRevision = true;
      assert.match(row, i === 0 ? /class="changes"><h3>/ : /class="changes"><h4>/);
    }
  }
  assert.ok(leadRevision && otherRevision);
});
test("B1998–2004 • 20 live deductions survive location and checklist changes without losing focus or keeping an old confirmation", async () => {
  const d = depositAdapter(guide(), surface);
  await d.click("walkHome", "es");
  await d.launch();
  await d.answer("kind-refundable");
  await d.answer("statement-breakdown");
  for (let i = 0; i < 20; i++) {
    if (i) await d.press("add");
    await d.answer(`kind-${i}`, "staff");
    await d.answer(`value-${i}`, String(i + 1));
  }
  const rows = Array.from({ length: 20 }, (_, i) => [d.field(`kind-${i}`), d.field(`value-${i}`)]);
  const complete = d.field("complete");
  const actions = d.pick("review");
  for (const id of [
    "place-seattle",
    "checklist-checkYes",
    "place-county",
    "checklist-checkNever",
  ]) {
    await d.answer("complete", true);
    assert.equal(complete.checked, true);
    d.field(id).focus();
    await d.answer(id);
    assert.equal(d.active(), `deposit-${id}`);
    assert.equal(d.pick("review"), actions);
    assert.equal(complete.checked, false);
    for (const [i, pair] of rows.entries()) {
      assert.equal(d.field(`kind-${i}`), pair[0]);
      assert.equal(d.field(`value-${i}`), pair[1]);
      assert.equal(pair[0].value, "staff");
      assert.equal(pair[1].value, String(i + 1));
      assert.equal(d.field(`selection-text-kind-${i}`).textContent, Words.words.staff[1]);
    }
  }
  await d.answer("complete", true);
  await d.press("review");
  assert.match(d.dialog.innerHTML, /\$210\.00/);
  assert.match(d.dialog.innerHTML, /206-443-9603/);
  assert.doesNotMatch(d.dialog.innerHTML, /206-684-5700/);
  assert.ok(d.dialog.innerHTML.includes(Words.words.waSigned[1]));
  await d.press("edit");
  await d.answer("statement-mixed");
  assert.equal(d.field("value-19"), undefined);
  await d.submit(actions);
  assert.ok(d.field("statement-mixed").checked);
  await d.answer("statement-breakdown");
  assert.notEqual(d.field("value-19"), rows[19][1]);
  assert.equal(d.field("value-19").value, "20");
  assert.equal(d.field("complete").checked, false);
});
test("B1995–1997, B2001–2003 • currency input, selected reason and outline use the checked theme rules", async () => {
  const source = (name) => readFileSync(new URL(`../src/${name}.css`, import.meta.url), "utf8");
  assert.match(
    source("style"),
    /input:not\([^)]+\),\s*select,\s*textarea\s*\{[^}]*border:\s*1px solid var\(--edge\)/,
  );
  assert.match(source("cleanout"), /\.co-date input\s*\{[^}]*border:\s*1px solid var\(--edge\)/);
  const css = source("deposit");
  assert.match(css, /\.field \+ textarea\s*\{[^}]*min-height:\s*3\.12rem;[^}]*resize:\s*vertical;/);
  assert.match(
    css,
    /\.deposit-selection\s*\{\s*display:\s*none;\s*}\s*@media \(forced-colors: none\)/,
  );
  assert.match(
    css,
    /\.deposit-picker select:focus \+ \.deposit-selection\s*\{[^}]*outline:\s*3px solid var\(--ring\)/,
  );
  assert.match(
    css,
    /\.deposit-picker \.deposit-selection\s*\{[^}]*border:\s*1px solid var\(--edge\)[^}]*overflow-wrap:\s*anywhere/,
  );
  const d = depositAdapter(guide(), surface);
  await d.click("walkHome", "en");
  await d.launch();
  await d.answer("kind-refundable");
  await d.answer("statement-breakdown");
  assert.match(
    d.dialog.innerHTML,
    /<label class="field deposit-reason">[\s\S]*?<select id="deposit-kind-0"[\s\S]*?aria-hidden="true"><span id="deposit-selection-text-kind-0"/,
  );
  assert.equal(d.field("kind-0").type, "select-one");
  for (const key of Words.lists.charges) {
    await d.answer("kind-0", key);
    assert.equal(d.field("selection-text-kind-0").textContent, Words.words[key][0]);
  }
});
