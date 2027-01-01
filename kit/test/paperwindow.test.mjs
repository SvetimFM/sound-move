import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as PaperWindow from "../src/paperwindow.mjs";
import * as Roster from "../src/roster.mjs";
import * as U from "../src/ui.mjs";
import { dataFor, reopen } from "./helpers.mjs";

test("B2749 B2750 B2766 an optional bilingual reference directly precedes the one editor", () => {
  const markup = U.content(Roster.entry(E.blank(), { lines: "4 × Chair\nTea set" }).body);
  const photo = U.content(PaperWindow.entry());
  assert.ok(markup.includes(photo));
  assert.ok(markup.indexOf(photo) < markup.indexOf('id="f-lines"'));
  assert.ok(markup.includes("4 × Chair\nTea set</textarea>"));
  assert.match(photo, /Use a photo for reference.*lang="es">Consultar una foto/);
  for (const language of ["en", "es"]) {
    const html = U.content(PaperWindow.content(language));
    for (const word of ["20 MB", "24 mega", "JPEG", "PNG", 'type="range"', 'role="status"'])
      assert.ok(html.includes(word), word);
    assert.match(html, language === "es" ? /no lee la foto/ : /doesn’t read the photo/);
    assert.match(
      html,
      language === "es" ? /cambiar de pestaña o imprimir/ : /switch tabs or print/,
    );
    assert.doesNotMatch(html, /\s(?:multiple|capture|name|value="[^0]|src|href|data-act)\b/);
    assert.doesNotMatch(html, /<button(?! type="button")/);
    assert.equal(html.match(/type="file"/g).length, 1);
  }
  const css = readFileSync(new URL("../src/paperwindow.css", import.meta.url), "utf8");
  assert.match(css, /@media print\s*\{\s*#paper-reference\s*\{\s*display: none;/);
  for (const width of [200, 300]) assert.ok(css.includes(`width: ${width}%`));
});

test("B2754 B2755 B2758 every five-point path covers every row even at extreme ratios", () => {
  for (const width of [1, 6, 31, 32, 47, 253, 475, 1099, 1600]) {
    for (let height = 1; height <= 1600; height++) {
      let next = 0;
      for (let p = 0; p <= 100; p += 5) {
        const strip = PaperWindow.frame({ width, height }, 0, p, false);
        assert.equal(strip.width, width);
        assert.ok(strip.top >= 0 && strip.top <= next);
        assert.ok(strip.height >= 1 && strip.height <= Math.ceil(height / 5));
        next = strip.top + strip.height;
        assert.ok(next <= height);
      }
      assert.equal(next, height);
    }
  }
});

test("B2756 all four turns map pixel centers to their expected corners and strip origin", () => {
  const page = { width: 57, height: 89 };
  const TL = [0, 0],
    TR = [56, 0],
    BL = [0, 88],
    BR = [56, 88];
  for (const [turns, expected] of [
    [0, [TL, TR, BL, BR]],
    [1, [BL, TL, BR, TR]],
    [2, [BR, BL, TR, TL]],
    [3, [TR, BR, TL, BL]],
  ]) {
    const frame = PaperWindow.frame(page, turns, 76, true);
    const {
      width,
      height,
      transform: [a, b, c, d, e, f],
    } = frame;
    assert.equal(width, turns % 2 ? 89 : 57);
    assert.equal(height, turns % 2 ? 57 : 89);
    assert.equal(frame.top, 0);
    const points = expected.map(([x, y]) => [
      a * (x + 0.5) + c * (y + 0.5) + e - 0.5,
      b * (x + 0.5) + d * (y + 0.5) + f - 0.5,
    ]);
    assert.deepEqual(points, [
      [0, 0],
      [width - 1, 0],
      [0, height - 1],
      [width - 1, height - 1],
    ]);
    const end = PaperWindow.frame(page, turns, 100, false);
    assert.equal(end.top + end.height, height);
    assert.deepEqual(end.transform, [a, b, c, d, e, f - end.top]);
  }
});

test("B2754 invalid geometry cannot be used for a canvas allocation", () => {
  const page = { width: 37, height: 89 };
  for (const value of [-1, 1.5, 1601, Number.NaN, Infinity, "2", undefined]) {
    for (const name of ["width", "height"])
      assert.throws(() => PaperWindow.frame({ ...page, [name]: value }, 0, 0, true));
    assert.throws(() => PaperWindow.frame(page, value, 0, true));
    assert.throws(() => PaperWindow.frame(page, 0, value, true));
  }
  assert.throws(() => PaperWindow.frame(page, 4, 0, true));
  assert.throws(() => PaperWindow.frame(page, 0, 101, true));
  assert.throws(() => PaperWindow.frame(page, 0, 0, 1));
});

test("B2767 review typed quantities and a repeat before saving only the chosen rows", () => {
  const b = E.blank();
  b.profile.toCity = "Tacoma";
  b.profile.toState = "WA";
  const source = "Kitchen:\n2 × Chair\nHall:\n4 × Lamp\n4 × Lamp";
  const draft = Roster.start(b, dataFor({ lines: source }));
  const first = Roster.page(b, draft);
  const checked = dataFor({ checkedList: true });
  assert.equal(b.items.length, 0);
  assert.equal(Roster.approval(first, checked), false);
  const corrected = Roster.start(b, dataFor({ lines: source.slice(0, source.lastIndexOf("\n")) }));
  const review = Roster.page(b, corrected);
  assert.equal(Roster.approval(review, checked), true);
  assert.equal(b.items.length, 0);
  const saved = reopen(E.update(b, (n) => review.apply(n, checked)));
  assert.deepEqual(
    saved.items.map((r) => [r.room, r.label]),
    [
      ["Kitchen", "Chair"],
      ["Hall", "Lamp"],
    ],
  );
  assert.doesNotMatch(E.serialize(saved), /paper-view|paper-reference|image\/|\.png|\.jpeg/);
  assert.match(U.content(review.body), /6 loose pieces/);
});
