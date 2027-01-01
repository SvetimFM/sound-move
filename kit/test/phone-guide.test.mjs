import assert from "node:assert/strict";
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import test from "node:test";
import { pathToFileURL } from "node:url";
import { build } from "../build.mjs";
import { fileName, phonePDF } from "../phone-pdf.mjs";
import { content } from "../src/ui.mjs";
import { paper, phoneFile, sheet } from "../src/urgent.mjs";
import { aidAdapter } from "./aid-adapter.mjs";
import { guide } from "./guide-runtime.mjs";
import { largeGuide } from "./piece-adapter.mjs";
import { inventory } from "./piece-lists.mjs";

const read = (path) => readFileSync(new URL(`../../${path}`, import.meta.url));
const bundled = `ios/Homer/Paper/${fileName}`;
const pdf = read(bundled);

test("B2288–2296 · both languages ship the public phone file with no script, plus a separate worksheet", () => {
  assert.equal(phoneFile, "Moving day - Seattle.pdf");
  assert.equal(fileName, phoneFile);
  assert.ok(pdf.length < 100 * 1024);
  assert.ok(Buffer.from(phonePDF(), "base64").equals(pdf));
  const html = build().split("<script>")[0];
  for (const lang of ["en", "es"]) {
    const text =
      lang === "es"
        ? "Guía para el teléfono · PDF bilingüe"
        : "Phone guide · English + Spanish PDF";
    const article = html.split(`id="truck-${lang}"`)[1].split("</article>")[0];
    assert.ok(article.indexOf("911") < article.indexOf(text));
    const links = [
      ...article.matchAll(
        /href="data:application\/pdf;base64,([a-z0-9+/=]+)" download="([^"]+)">([\s\S]*?)<\/a>/gi,
      ),
    ];
    assert.equal(links.length, 2);
    const form = `Homer Seattle - ${lang.toUpperCase()}.pdf`;
    assert.equal(links[0][2], form);
    assert.ok(Buffer.from(links[0][1], "base64").equals(read(`ios/Homer/Paper/${form}`)));
    assert.equal(links[1][2], fileName);
    assert.ok(links[1][3].includes(text));
    assert.ok(Buffer.from(links[1][1], "base64").equals(pdf));
    for (const editing of [false, true]) {
      const markup = content(sheet(lang, editing));
      assert.ok(markup.includes(text));
      assert.ok(markup.includes('role="status" id="aid-download"'));
      assert.ok(markup.lastIndexOf("data-aid-topic") < markup.indexOf('data-aid="phone"'));
      assert.equal(markup.match(/data-aid="phone"/g)?.length, 1);
    }
    assert.doesNotMatch(
      content(paper(lang)),
      /aid-download|data-aid=|data:application|PDF bilingüe|Spanish PDF/,
    );
  }
});

test("B2294 · reject a swapped file or edits to a shared line, translation, destination or layout", async () => {
  const dir = mkdtempSync(join(tmpdir(), "homer-blank-"));
  const files = [
    "kit/phone-pdf.mjs",
    "kit/src/assistance.mjs",
    "kit/src/identity.mjs",
    "kit/src/listing.mjs",
    "kit/src/daychange.mjs",
    "kit/paper/phone-review.json",
    "kit/paper/pocket.py",
    bundled,
  ];
  try {
    for (const [i, [target, before, after]] of [
      [null],
      [bundled, "%PDF-", "%PDF+"],
      [bundled],
      ["kit/src/assistance.mjs", "1-888-333-9882", "1-888-555-0100"],
      ["kit/src/assistance.mjs", "12:30 y", "12:40 y"],
      ["kit/src/identity.mjs", "industry=568", "industry=123"],
      ["kit/paper/pocket.py", "320, 568", "320, 580"],
    ].entries()) {
      const folder = join(dir, String(i));
      for (const path of files) {
        const dst = join(folder, path);
        mkdirSync(dirname(dst), { recursive: true });
        if (path !== target) copyFileSync(new URL(`../../${path}`, import.meta.url), dst);
        else if (!before) writeFileSync(dst, read("ios/Homer/Paper/Homer Seattle - EN.pdf"));
        else {
          const src = read(path).toString("latin1");
          assert.ok(src.includes(before), before);
          writeFileSync(dst, src.replace(before, after), "latin1");
        }
      }
      const m = await import(pathToFileURL(join(folder, "kit/phone-pdf.mjs")).href);
      if (!target) assert.ok(Buffer.from(m.phonePDF(), "base64").equals(pdf));
      else assert.throws(() => m.phonePDF(), /Review every phone page/);
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

for (const lang of ["en", "es"]) {
  for (const edit of [false, true]) {
    test(`B2290–2291 · ${lang} · retry and save the blank phone copy ${edit ? "over a delivery draft" : "before setup"}`, async () => {
      const data = inventory(1);
      const app = edit ? await largeGuide(data, "truck") : guide();
      const { root, dialog, window, document, files, crewForm: form, printer } = app;
      const help = document.querySelector("#truck-help");
      const aid = aidAdapter(help);
      const entry = {
        status: "damaged",
        time: "2026-08-12T14:35",
        detail: "Private reading 13905",
      };
      if (edit) {
        await app.click("mode", "delivery");
        await app.tap("observe", data.items[0].id, "delivery");
        const query = dialog.querySelector,
          contains = dialog.contains;
        dialog.querySelector = (s) => (s === "#modal" ? form : query(s));
        dialog.contains = (el) => el === form || contains(el);
        form.values = structuredClone(entry);
      }
      const prior = [root.innerHTML, dialog.innerHTML, await window.send("beforeunload")];
      await app.click("contacts", lang);
      assert.ok(help.open);
      assert.equal(help.lang, lang);
      assert.equal(files.length, 0);
      aid.topic("held").open = true;
      aid.topic("crew").open = true;
      const before = aid.button("phone");
      const status = aid.fields.get("#aid-download");
      const create = document.createElement;
      let removed = false;
      document.createElement = (tag) =>
        tag !== "a"
          ? create(tag)
          : {
              ...create(tag),
              click() {
                throw Error("Private reading 13905");
              },
              remove() {
                removed = true;
              },
            };
      await aid.tap("phone");
      assert.ok(removed);
      assert.equal(files.length, 0);
      assert.match(status.textContent, lang === "es" ? /Inténtelo/ : /Try again/);
      assert.doesNotMatch(status.textContent, /13905/);
      assert.ok(help.open && aid.topic("held").open && aid.topic("crew").open);
      document.createElement = create;
      await aid.tap("phone");
      assert.equal(files.length, 1);
      assert.equal(aid.button("phone"), before);
      assert.match(status.textContent, lang === "es" ? /Revise/ : /Check your/);
      assert.ok(help.open && aid.topic("held").open && aid.topic("crew").open);
      await aid.tap("switch");
      assert.notEqual(help.lang, lang);
      assert.equal(aid.fields.get("#aid-download").textContent, "");
      await help.send("click", before);
      assert.equal(files.length, 1);
      aid.topic("sent").open = true;
      await aid.tap("phone");
      assert.equal(files.length, 2);
      assert.ok(
        help.open && aid.topic("held").open && aid.topic("crew").open && aid.topic("sent").open,
      );
      for (const file of files) {
        assert.equal(file.name, fileName);
        assert.ok(Buffer.from(await file.arrayBuffer()).equals(pdf));
      }
      await aid.tap("paper");
      assert.equal(files.length, 3);
      const formName = `Homer Seattle - ${lang === "es" ? "EN" : "ES"}.pdf`;
      assert.equal(files.at(-1).name, formName);
      assert.ok(
        Buffer.from(await files.at(-1).arrayBuffer()).equals(read(`ios/Homer/Paper/${formName}`)),
      );
      await window.send("beforeprint");
      assert.equal(printer.innerHTML, content(paper(help.lang)));
      await window.send("afterprint");
      await aid.tap("close");
      assert.ok(!help.open);
      assert.deepEqual(
        [root.innerHTML, dialog.innerHTML, await window.send("beforeunload")],
        prior,
      );
      assert.equal(dialog.open, edit);
      if (edit) {
        assert.equal(dialog.querySelector("#modal"), form);
        assert.deepEqual(form.values, entry);
        await document.send("submit", form);
        const book = await app.copy();
        assert.equal(book.conditions.length, 1);
        assert.equal(book.conditions[0].detail, entry.detail);
      }
    });
  }
}

test("B2290–2291 · start page and Files never mistake a public handout for a household download", async () => {
  const initial = guide();
  assert.match(initial.root.innerHTML, /data-act="packet" data-id="phone"/);
  assert.match(initial.root.innerHTML, /Phone guide/);
  await initial.click("packet", "phone");
  assert.equal(initial.files.length, 1);
  assert.ok(Buffer.from(await initial.files[0].arrayBuffer()).equals(pdf));
  await initial.click("packet", "unknown");
  assert.equal(initial.files.length, 1);

  const h = await largeGuide(inventory(1), "truck");
  const { dialog, document, click, window, files, fileUI, reminder } = h;
  const status = { textContent: "" };
  const query = dialog.querySelector;
  dialog.querySelector = (s) => (s === "#copy-status" ? status : query(s));
  await click("save");
  await click("plainCopy");
  await h.submit();
  assert.equal(files.length, 1);
  const household = files[0];
  await click("close");
  await click("files");
  const old = fileUI.find("packet", "phone");
  assert.ok(old);
  await click("fileLanguage");
  assert.match(dialog.innerHTML, /Guía para el teléfono/);
  const spanish = fileUI.find("packet", "phone");
  await document.send("click", { closest: () => old });
  assert.equal(files.length, 1);
  const create = h.ctx.URL.createObjectURL;
  h.ctx.URL.createObjectURL = () => {
    throw Error("Practice 54856");
  };
  await click("packet", "phone");
  assert.equal(files.length, 1);
  assert.match(status.textContent, /No se pudo descargar/);
  assert.doesNotMatch(status.textContent, /54856/);
  h.ctx.URL.createObjectURL = create;
  await click("fileLanguage");
  assert.match(status.textContent, /Couldn’t download/);
  await document.send("click", { closest: () => spanish });
  assert.equal(files.length, 1);
  await click("packet", "phone");
  assert.equal(files.length, 2);
  assert.ok(Buffer.from(await files.at(-1).arrayBuffer()).equals(pdf));
  assert.match(status.textContent, /Public PDF requested/);
  await click("fileLanguage");
  assert.equal(files.length, 2);
  assert.match(status.textContent, /PDF público/);
  assert.equal(reminder.hidden, false);
  assert.equal(await window.send("beforeunload"), true);
  await click("checkCopy");
  await h.verify(files.at(-1));
  assert.doesNotMatch(dialog.innerHTML, /La descarga coincide/);
  assert.equal(reminder.hidden, false);
  await h.verify(household);
  assert.match(dialog.innerHTML, /La descarga coincide/);
  assert.equal(reminder.hidden, true);
  assert.equal(await window.send("beforeunload"), false);
});

test("B31 · test a saved worksheet and switch to paper if a word or mark disappears", async () => {
  const html = build().split("<script>")[0];
  const handout = read("kit/start.txt").toString().replace(/\s+/g, " ");
  const phone = read("ios/Homer/Features/PaperGuide.swift").toString();
  const guideOnComputer = guide();
  const app = await largeGuide(inventory(1), "truck");
  await app.click("files");
  for (const lang of ["en", "es"]) {
    const phrases =
      lang === "en"
        ? [
            /type a word/i,
            /an X in a square/,
            /in the reader/,
            /save a copy/i,
            /reopen/i,
            /use paper/i,
            /private/i,
          ]
        : [
            /escrib[ae] una palabra/i,
            /una X en una casilla/,
            /en el lector/,
            /guard[ae] una copia/i,
            /vuelv[ea] a abrir/i,
            /us[ae] papel/i,
            /privad/i,
          ];
    const article = html.split(`id="truck-${lang}"`)[1].split("</article>")[0];
    const help = content(sheet(lang));
    if (lang === "es") await app.click("fileLanguage");
    for (const phrase of phrases) {
      for (const [kind, markup] of [
        ["start sheet", handout],
        ["iPhone", phone],
        ["no scripts", article],
        ["emergency help", help],
        ["files", app.dialog.innerHTML],
      ]) {
        assert.ok(phrase.test(markup), `${kind} / ${lang} / ${phrase}`);
      }
      if (lang === "en") assert.ok(phrase.test(guideOnComputer.root.innerHTML), String(phrase));
    }
  }
  assert.equal(guideOnComputer.files.length, 0);
  assert.equal(app.files.length, 0);
});
