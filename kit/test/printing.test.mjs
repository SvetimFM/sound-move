import assert from "node:assert/strict";
import { test } from "node:test";
import { build } from "../build.mjs";
import * as P from "../src/pages.mjs";
import { Controls, Output } from "../src/printing.mjs";
import * as U from "../src/ui.mjs";
import { guide } from "./helpers.mjs";

function area() {
  return {
    innerHTML: "last job",
    replaceChildren() {
      this.innerHTML = "";
    },
  };
}

test("B1887, B1897 · only the active call for the same household and screen can reissue its content", () => {
  const old = guide(),
    next = guide(),
    screen = {};
  const paper = U.html`<p>Private original</p>`;
  const node = area();
  let show,
    count = 0;
  const print = new Output(node, () => {
    count++;
    show();
  });
  assert.equal(print.before(old, screen), null);
  assert.equal(node.innerHTML, "");
  show = () => {
    assert.match(node.innerHTML, /Private original/);
    print.send(U.html`<p>Another document</p>`, old, screen);
    assert.equal(count, 1);
    node.innerHTML = "earlier job";
    assert.equal(print.before(old, screen), paper);
    assert.equal(node.innerHTML, "");
    assert.equal(print.before(next, screen), null);
    assert.equal(print.before(old, screen), null);
  };
  print.send(paper, old, screen);
  assert.equal(node.innerHTML, "");
  assert.equal(print.before(old, screen), null);
  show = () => {
    assert.equal(print.before(old, {}), null);
    assert.equal(print.before(old, screen), null);
  };
  print.send(paper, old, screen);
  assert.equal(count, 2);
  show = () => print.reset();
  print.send(paper, old, screen);
  assert.equal(count, 3);
  assert.equal(node.innerHTML, "");
  show = () => {
    throw Error("Print blocked");
  };
  assert.throws(() => print.send(paper, old, screen), /Print blocked/);
  assert.equal(node.innerHTML, "");
  assert.equal(print.before(old, screen), null);
  node.innerHTML = "Still private";
  assert.throws(() => print.send("Not markup", old, screen), /Expected a view/);
  assert.equal(node.innerHTML, "");
  assert.equal(count, 4);
});

test("B1895–96 · a form or command has one owner, even if reinserted in a different sheet", () => {
  const buttons = new Controls();
  const first = guide(),
    next = guide(),
    sheet = { printReview: "money" };
  const original = { dataset: { act: "print", id: "plan", extra: "" } };
  const later = structuredClone(original);
  const form = {},
    newForm = {};
  const host = {
    contains: () => true,
    querySelectorAll: () => [original],
    querySelector: () => form,
  };
  buttons.attach(host, first, sheet);
  assert.ok(buttons.current(host, first, sheet, original));
  assert.ok(buttons.confirmed(host, first, sheet, form));
  assert.equal(buttons.confirmed(host, next, sheet, form), false);
  assert.equal(buttons.current(host, next, sheet, original), false);
  assert.equal(buttons.confirmed(host, first, { ...sheet }, form), false);
  original.dataset.extra = "wrong";
  assert.equal(buttons.current(host, first, sheet, original), false);
  original.dataset.extra = "";
  host.querySelector = () => newForm;
  host.querySelectorAll = () => [later];
  buttons.attach(host, first, sheet);
  assert.ok(buttons.current(host, first, sheet, later));
  assert.ok(buttons.confirmed(host, first, sheet, newForm));
  assert.ok(buttons.controls(original) && buttons.review(form));
  assert.equal(buttons.current(host, first, sheet, original), false);
  assert.equal(buttons.confirmed(host, first, sheet, form), false);
  host.querySelector = () => form;
  assert.equal(buttons.confirmed(host, first, sheet, form), false);
  assert.equal(buttons.confirmed(host, first, sheet, newForm), false);
});

test("B1896 · an obsolete, absent or mistyped key is never a plan", () => {
  const b = guide();
  for (const key of [
    null,
    undefined,
    "",
    "plan ",
    "unknown",
    "__proto__",
    "Plan",
    "charge",
    "offer",
    "payment",
    {},
  ]) {
    assert.throws(() => P.paper(b, key), /current print option/);
  }
  for (const key of ["labels", "plan", "costs", "movers", "money", "truck", "draft"]) {
    assert.throws(() => P.paper(null, key), /Open the move/);
  }
  assert.throws(() => P.paper(b, "draft", null), /Review the text/);
  assert.throws(() => P.paper(b, "draft", " "), /Review the text/);
  assert.match(U.content(P.paper(b, "plan")), /Bellevue/);
  assert.doesNotMatch(U.content(P.paper(b, "blank", { shortcut: true })), /Bellevue|Sample broker/);
});

test("B1889, B1898, B1900 · short paper cannot let screen layouts display live editors on the printed page", () => {
  const html = build();
  const css = html.match(/<style>([\s\S]+?)<\/style>/)[1].replace(/\/\*[\s\S]*?\*\//g, "");
  assert.match(
    css,
    /@media print[\s\S]*?body > \*:not\(#print\),\s*dialog,\s*dialog::backdrop,\s*#app \{\s*display:\s*none !important;/,
  );
  assert.match(
    css,
    /#print,\s*body > #app:has\(\.aid-fallback\) \{\s*display:\s*block !important;/,
  );
  assert.match(css, /@media screen and \(max-height: 29rem\) \{\s*#sheet\[open\]:has\(\.co-top\)/);
  assert.match(css, /@media screen \{\s*html:has\(dialog\[open\]\) \{\s*overflow: hidden;/);
  assert.equal((css.match(/display:\s*\w+\s*!important/g) ?? []).length, 2);
  const shell = html.split("<script>")[0];
  assert.match(shell, /<div id="app">[\s\S]*?class="frame aid-fallback"/);
  assert.match(shell, /<div id="print"><\/div>/);
});
