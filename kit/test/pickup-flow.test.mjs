import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { words as aid, phones } from "../src/assistance.mjs";
import * as Locked from "../src/locked.mjs";
import { links, words } from "../src/pickupwords.mjs";
import { content } from "../src/ui.mjs";
import { fallback, paper } from "../src/urgent.mjs";
import { aidAdapter } from "./aid-adapter.mjs";
import { guide, surface } from "./guide-runtime.mjs";
import { helpAdapter } from "./help-adapter.mjs";
import { largeGuide } from "./piece-adapter.mjs";
import { inventory } from "./piece-lists.mjs";

const cases = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/pickup.json", import.meta.url)),
);
const harness = () => {
  const h = helpAdapter(guide(), surface);
  const dialog = h.urgent;
  const controls = aidAdapter(dialog);
  const item = (key) => controls.fields.get(`#pickup-${key}`);
  const change = async (key, value) => {
    const field = item(key);
    field.value = value;
    await dialog.send("input", field);
  };
  const plan = async (lang = "en", question = "My movers are late") => {
    await h.open(lang);
    await h.type(`${question} PracticeWatermelon`);
    assert.equal(h.controlsByKey()[0], "urgent");
    const field = h.field();
    await h.tap("topic", "urgent");
    assert.equal(field.value, "");
    assert.ok(dialog.open && !h.layer.open);
    assert.equal(controls.topic("pickup").open, true);
    assert.ok(
      dialog.innerHTML.indexOf('data-aid-topic="pickup"') <
        dialog.innerHTML.indexOf("tel:1-888-333-9882"),
    );
    assert.ok(dialog.innerHTML.includes(aid.pickupRequest[lang === "es" ? 1 : 0]));
    await controls.tap("pickup");
    assert.equal(controls.focus, "#pickup-question");
  };
  const choose = (key) => controls.tap("pickup-choose", key);
  const schedule = async (reply = "substitute") => {
    await choose("keepCare");
    await choose(reply);
    await choose("timing");
  };
  const press = async (node, attrs) => dialog.send("click", node, attrs);
  const enter = async (left = "90", wait = "40", need = "60") => {
    await change("left", left);
    await change("wait", wait);
    await change("need", need);
  };
  const calculate = () => controls.tap("pickup-calculate");
  return { h, dialog, controls, item, change, enter, plan, choose, schedule, press, calculate };
};

test("B2197–2205, B2207–2219, B2230–2245 • twelve reachable pages in both languages in the actual guide script", async () => {
  for (const lang of ["en", "es"]) {
    const { h, dialog, controls, plan, choose } = harness();
    const before = h.root.innerHTML;
    const index = lang === "es" ? 1 : 0;
    for (const page of cases.paths) {
      await plan(lang, index ? "No vinieron a recoger mis cosas" : "Missed pickup");
      for (const key of page.path) await choose(key);
      const markup = dialog.innerHTML;
      const previous = controls.button("pickup-return");
      assert.equal(controls.focus, "#pickup-question");
      assert.ok(markup.includes(words[page.title][index]));
      assert.ok(markup.includes(words[page.note][index]));
      assert.ok(markup.includes(aid.danger[index]));
      assert.ok(markup.includes(phones.washington));
      assert.ok(markup.includes(phones.interstate));
      assert.equal((markup.match(/data-aid="pickup-choose"/g) ?? []).length, page.options.length);
      assert.equal((markup.match(/<textarea/g) ?? []).length, page.sheet ? 3 : 0);
      assert.doesNotMatch(
        markup,
        /PracticeWatermelon|data-act=|mailto:|sms:|type="submit"|<input|<form|<select|maxlength=|<script/i,
      );
      if (page.script) {
        assert.ok(markup.includes(words[page.script][index]));
        if (index) assert.ok(markup.includes(`lang="en">“${words[page.script][0]}”`));
        assert.ok(markup.includes(words.keep[index]));
        assert.equal(markup.includes(words.accessAsk[index]), !!page.access);
        assert.equal(markup.includes(words.curb[index]), !!page.access);
        assert.equal(!!controls.button("pickup-choose", "timing"), !!page.access);
        assert.deepEqual(
          [...markup.matchAll(/href="(https:[^"]+)"/g)].map((m) => m[1]),
          Object.values(links),
        );
        for (const url of Object.values(links))
          assert.ok(
            markup.includes(
              `href="${url}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer"`,
            ),
          );
      }
      await controls.tap("switch");
      assert.ok(dialog.innerHTML.includes(words[page.title][1 - index]));
      if (page.script) assert.ok(dialog.innerHTML.includes(words[page.script][1 - index]));
      await dialog.send("click", previous);
      assert.equal(controls.focus, "#pickup-question");
      await controls.tap("pickup-return");
      assert.equal(controls.focus, "pickup");
      assert.equal(controls.topic("pickup").open, true);
      await controls.tap("close");
      assert.equal(dialog.open, false);
      assert.equal(h.root.innerHTML, before);
      assert.deepEqual(h.files, []);
    }
  }
});

test("B2218–2219, B2231–2235 • only the offered risk can resume, in the same language, with focus", async () => {
  for (const { path, issues } of cases.paths.filter((s) => s.issues)) {
    const { h, dialog, controls, plan, choose, press } = harness();
    for (const destination of issues) {
      await plan("es", "Me dejaron plantada");
      for (const key of path) await choose(key);
      const older = controls.button("pickup-issue", destination);
      const current = dialog.innerHTML;
      const old = controls.button("pickup-return");
      older.dataset.pickup = "higher";
      await press(older);
      assert.equal(dialog.innerHTML, current);
      older.dataset.pickup = destination;
      await press(older);
      assert.equal(dialog.lang, "es");
      assert.equal(controls.topic(destination).open, true);
      assert.equal(controls.topic("pickup").open, true);
      assert.equal(controls.focus, `[data-aid-topic="${destination}"] summary`);
      const resumed = dialog.innerHTML;
      await press(old);
      await press(older);
      assert.equal(dialog.innerHTML, resumed);
      await controls.tap("close");
      assert.equal(await h.window.send("beforeunload"), false);
    }
  }
});

test("B2221–2238 • blank, zero and a pasted line break survive language changes and expire on hide or a previous answer", async () => {
  const { h, dialog, controls, plan, schedule, item, enter, calculate, change, press, choose } =
    harness();
  await plan();
  await schedule();
  const initial = controls.button("pickup-calculate");
  await enter("90", "40\n", "60");
  await press(initial);
  assert.equal(controls.focus, "#pickup-question");
  await calculate();
  assert.equal(item("wait").invalid, true);
  assert.equal(controls.focus, "#pickup-wait");
  assert.equal(item("wait").value, "40\n");
  await controls.tap("switch");
  assert.equal(item("wait").value, "40\n");
  assert.ok(dialog.innerHTML.includes(words.badWait[1]));
  await change("wait", "");
  assert.equal(item("wait").invalid, false);
  assert.ok(!dialog.innerHTML.includes(words.badWait[1]));
  await calculate();
  assert.match(dialog.innerHTML, /30 minutos como máximo/);
  await change("wait", "0");
  assert.ok(!dialog.innerHTML.includes("pickup-result"));
  await calculate();
  assert.match(dialog.innerHTML, /Tiempo de margen · 30 minutos/);
  await change("wait", "40");
  await calculate();
  assert.equal(controls.focus, "#pickup-result");
  assert.match(dialog.innerHTML, /Falta tiempo · 10 minutos/);
  assert.match(dialog.innerHTML, /50 minutos/);
  await controls.tap("switch");
  assert.match(dialog.innerHTML, /Short by 10 minutes/);
  assert.match(dialog.innerHTML, /50 minutes/);
  const late = item("left"),
    expired = controls.button("pickup-calculate");
  h.document.hidden = true;
  await h.document.send("visibilitychange");
  assert.equal(late.value, "");
  assert.equal(item("left").value, "");
  assert.doesNotMatch(dialog.innerHTML, /Short by|pickup-result/);
  h.document.hidden = false;
  await h.document.send("visibilitychange");
  await enter("90", "40", "50");
  await press(expired);
  assert.equal(controls.focus, "#pickup-question");
  await calculate();
  assert.match(dialog.innerHTML, /Exactly enough/);
  const field = item("need");
  await controls.tap("pickup-back");
  assert.equal(field.value, "");
  await choose("timing");
  assert.equal(item("need").value, "");
  await controls.tap("pickup-back");
  await controls.tap("pickup-back");
  await controls.tap("pickup-back");
  await choose("tookSome");
  assert.equal(controls.button("pickup-choose", "timing"), undefined);
  assert.ok(dialog.innerHTML.includes(words.findAsk[0]));
  await controls.tap("pickup-restart");
  await choose("unclear");
  assert.ok(dialog.innerHTML.includes(words.checkAsk[0]));
  await dialog.send("cancel");
  assert.equal(controls.focus, "pickup");
  await dialog.send("cancel");
  assert.equal(dialog.open, false);
});

test("B2232–2235 • reject concealed, covered, disabled, detached, retargeted and no-longer-issued actions", async () => {
  const { dialog, controls, plan, press, choose, enter, item, calculate } = harness();
  await plan();
  const doc = { hidden: false, activeElement: null };
  dialog.ownerDocument = doc;
  const choice = controls.button("pickup-choose", "keepCare");
  const begin = dialog.innerHTML;
  await press(choice.cloneNode(true));
  assert.equal(dialog.innerHTML, begin);
  for (const [attribute, value] of [
    ["hidden", true],
    ["disabled", true],
    ["inert", true],
    ["isConnected", false],
    ["checkVisibility", () => false],
    ["getAttribute", () => "true"],
    ["parentElement", {}],
  ]) {
    const old = choice[attribute];
    choice[attribute] = value;
    await press(choice);
    assert.equal(dialog.innerHTML, begin, attribute);
    choice[attribute] = old;
  }
  doc.hidden = true;
  await press(choice);
  assert.equal(dialog.innerHTML, begin);
  doc.hidden = false;
  doc.activeElement = { closest: () => ({}) };
  await press(choice);
  assert.equal(dialog.innerHTML, begin);
  doc.activeElement = null;
  doc.elementFromPoint = () => ({});
  await press(choice, { clientX: 12, clientY: 17, detail: 1 });
  assert.equal(dialog.innerHTML, begin);
  dialog.inert = true;
  await press(choice);
  assert.equal(dialog.innerHTML, begin);
  dialog.inert = false;
  choice.dataset.pickup = "unclear";
  await press(choice);
  assert.equal(dialog.innerHTML, begin);
  choice.dataset.pickup = "keepCare";
  choice.dataset.aid = "close";
  await press(choice);
  assert.equal(dialog.innerHTML, begin);
  choice.dataset.aid = "pickup-choose";
  doc.elementFromPoint = () => choice;
  await press(choice, { clientX: 12, clientY: 17, detail: 1 });
  const office = dialog.innerHTML;
  await press(choice);
  assert.equal(dialog.innerHTML, office);
  await controls.tap("pickup-back");
  await press(choice);
  assert.equal(dialog.innerHTML, begin);
  await choose("keepCare");
  await choose("waiting");
  await choose("timing");
  await enter();
  const fields = controls.fields;
  const left = item("left");
  for (const [attribute, value] of [
    ["inert", true],
    ["hidden", true],
    ["disabled", true],
    ["readOnly", true],
    ["checkVisibility", () => false],
    ["parentElement", {}],
    ["isConnected", false],
  ]) {
    const old = left[attribute];
    left[attribute] = value;
    await calculate();
    assert.doesNotMatch(dialog.innerHTML, /pickup-result/);
    left[attribute] = old;
  }
  fields.set("#pickup-left", { ...left, value: "113" });
  await calculate();
  assert.doesNotMatch(dialog.innerHTML, /pickup-result/);
  fields.set("#pickup-left", left);
  left.dataset.minutes = "wait";
  await calculate();
  assert.doesNotMatch(dialog.innerHTML, /pickup-result/);
  left.dataset.minutes = "left";
  const compute = controls.button("pickup-calculate");
  await calculate();
  const result = dialog.innerHTML;
  assert.match(result, /Short by 10 minutes/);
  await press(compute);
  assert.equal(dialog.innerHTML, result);
  await controls.tap("close");
  assert.equal(dialog.open, false);
});

test("B2236–2239 • print and pagehide can’t expose the plan or the search", async () => {
  const { h, dialog, controls, plan, press, schedule, enter, item, calculate } = harness();
  await plan("es", "no llegó el camión");
  await schedule("newWindow");
  await enter("1387", "788", "643");
  await calculate();
  const first = item("left");
  const before = controls.button("pickup-back");
  assert.match(dialog.innerHTML, /Falta tiempo · 44 minutos/);
  await h.window.send("beforeprint");
  assert.equal(first.value, "");
  assert.equal(h.printer.innerHTML, content(paper("es")));
  assert.doesNotMatch(
    h.printer.innerHTML,
    /1387|788|643|pickup-choose|pickup-result|PracticeWatermelon|44 minutos/,
  );
  assert.equal(item("left").value, "");
  await h.window.send("afterprint");
  await press(before);
  assert.equal(controls.focus, "#pickup-question");
  await enter("91", "12", "77");
  const prior = item("left"),
    old = controls.button("pickup-calculate");
  await h.window.send("pagehide");
  assert.equal(prior.value, "");
  assert.equal(dialog.innerHTML, "");
  assert.equal(dialog.open, false);
  await press(old);
  assert.equal(dialog.open, false);
  await plan();
  assert.ok(dialog.innerHTML.includes(words.custody[0]));
  await schedule("canceled");
  assert.equal(item("left").value, "");
  assert.ok(!dialog.innerHTML.includes("pickup-result"));
  await controls.tap("close");
  assert.deepEqual(h.files, []);
});

test("B2198, B2232–2239 • the exact same unfinished estimate or delivery observation survives print, escape and background events", async () => {
  for (const mode of ["estimate", "delivery"]) {
    const data = inventory(1);
    const h = mode === "estimate" ? guide() : await largeGuide(data, "truck");
    const { root, window, document, dialog, printer, files, crewForm: form } = h;
    const overlay = document.querySelector("#truck-help");
    const a = aidAdapter(overlay);
    if (mode === "estimate") {
      h.setup.values = { fromCity: "Private Larch" };
      await h.click("quickQuote");
      form.values = {
        vendor: "Example Wildflower",
        total: "1729",
        deposit: "534",
        terms: "Private note 88421",
      };
    } else {
      await h.click("mode", "delivery");
      await h.tap("observe", data.items[0].id, "delivery");
      form.values = { status: "damaged", time: "2026-08-12T14:35", detail: "Private note 88421" };
    }
    assert.ok(dialog.open);
    assert.match(dialog.innerHTML, /data-act="contacts"/);
    const query = dialog.querySelector,
      contains = dialog.contains;
    dialog.querySelector = (s) => (s === "#modal" ? form : query(s));
    dialog.contains = (el) => el === form || contains(el);
    const html = dialog.innerHTML,
      values = structuredClone(form.values),
      screen = root.innerHTML;
    const before = await window.send("beforeunload");
    const assertIntact = () => {
      assert.equal(dialog.open, true);
      assert.deepEqual(form.values, values);
      assert.equal(dialog.querySelector("#modal"), form);
      assert.equal(dialog.innerHTML, html);
      assert.equal(root.innerHTML, screen);
      assert.deepEqual(files, []);
    };
    printer.innerHTML = "Stale note 88421";
    await h.click("contacts", "es", "pickup");
    assert.equal(printer.innerHTML, "");
    assert.equal(a.topic("pickup").open, false);
    const original = a.button("pickup");
    await a.tap("pickup");
    assert.equal(a.focus, "#truck-title");
    a.topic("talk").open = true;
    a.topic("pickup").open = true;
    await a.tap("pickup");
    for (const key of ["keepCare", "canceled", "timing"]) await a.tap("pickup-choose", key);
    for (const [key, val] of [
      ["left", "94"],
      ["wait", "40"],
      ["need", "60"],
    ]) {
      const el = a.fields.get(`#pickup-${key}`);
      el.value = val;
      await overlay.send("input", el);
    }
    await a.tap("pickup-calculate");
    const seen = overlay.innerHTML;
    assert.match(seen, /Falta tiempo · 6 minutos/);
    for (const action of [
      "close",
      "save",
      "quickQuote",
      "tryMove",
      "quickCharge",
      "contacts",
      "packet",
    ])
      await h.click(action);
    await document.send("submit", form);
    await dialog.send("change", form);
    await dialog.send("input", form);
    await dialog.send("cancel");
    await overlay.send("click", original);
    assert.equal(overlay.innerHTML, seen);
    assertIntact();
    await window.send("beforeprint");
    assert.equal(printer.innerHTML, content(paper("es")));
    assert.doesNotMatch(
      printer.innerHTML,
      /Larch|88421|Wildflower|1729|Falta tiempo|pickup-result/,
    );
    await window.send("afterprint");
    await overlay.send("cancel");
    assert.equal(a.focus, "pickup");
    assert.equal(a.topic("talk").open, true);
    assert.equal(a.topic("pickup").open, true);
    await a.tap("pickup");
    await a.tap("pickup-choose", "unclear");
    await a.tap("pickup-issue", "sent");
    assert.equal(a.topic("sent").open, true);
    assert.equal(a.button("more"), undefined);
    assert.doesNotMatch(overlay.innerHTML, /Larch|88421|Wildflower|1729|aid-phrase/);
    await a.tap("close");
    assertIntact();
    assert.equal(await window.send("beforeunload"), before);
    if (mode === "delivery") {
      await document.send("submit", form);
      assert.equal(dialog.open, false, h.error.textContent);
      const book = await h.copy();
      assert.equal(book.conditions.length, 1);
      assert.equal(book.conditions[0].detail, values.detail);
      assert.equal(book.conditions[0].status, "damaged");
    }
  }
});

test("B2197, B2205–2209, B2215–2216 • both paper and the no-script fallback include the pickup script and custody pause", () => {
  const both = content(fallback({ EN: "", ES: "" }));
  for (const [i, lang] of ["en", "es"].entries()) {
    const blank = content(paper(lang));
    for (const display of [both, blank]) {
      assert.ok(display.includes(aid.pickup[i]));
      assert.ok(display.includes(aid.pickupAction[i]));
      assert.ok(display.includes(aid.pickupRequest[i]));
      assert.ok(display.includes(aid.pickupRequest[0]));
      assert.ok(display.includes(words.paperHelp[i]));
      assert.doesNotMatch(
        display,
        /data-pickup=|data-minutes=|pickup-choose|pickup-result|pickup-output|<textarea/,
      );
    }
    assert.ok(!blank.includes(words.entry[i]));
  }
});

test("B2217, B2236–2239 • the same protected household survives all four office answers and an emergency detour", async () => {
  const file = new File(
    [
      readFileSync(
        new URL("../../schemas/fixtures/SeattleProtectedCopy/known.json", import.meta.url),
      ),
    ],
    "protected.json",
  );
  const secret = "Practice only 🌲 · Mudanza del café";
  const { h, dialog, controls, plan, schedule, enter, calculate } = harness();
  await h.select(file);
  await h.submit(secret);
  await h.submit();
  const original = h.root.innerHTML,
    name = h.document.title;
  const unload = await h.window.send("beforeunload");
  for (const option of ["waiting", "newWindow", "canceled", "substitute"]) {
    await plan("en", "I paid a deposit and no one showed up");
    await schedule(option);
    await enter("19", "19", "20");
    await calculate();
    assert.match(dialog.innerHTML, /No loading time at that start/);
    assert.doesNotMatch(dialog.innerHTML, /PracticeWatermelon|🌲|Tacoma|7,250|Courtney/);
    await controls.tap("pickup-back");
    await controls.tap("pickup-issue", option === "substitute" ? "crew" : "pressure");
    await controls.tap("close");
    assert.equal(await h.window.send("beforeunload"), unload);
    assert.equal(h.document.title, name);
    assert.equal(h.root.innerHTML, original);
    assert.deepEqual(h.files, []);
  }
  await h.open("es");
  await h.type("me amenazan y no llegó el camión");
  await h.tap("topic", "urgent");
  assert.equal(controls.topic("pickup").open, false);
  assert.ok(dialog.innerHTML.includes(aid.danger[1]));
  await controls.tap("close");
  await h.click("save");
  await h.submit(secret, secret);
  await h.submit();
  assert.equal(h.files.length, 1);
  const read = async (f) =>
    Locked.unlock(Locked.inspect(new Uint8Array(await f.arrayBuffer())), secret);
  assert.deepEqual(await read(h.files[0]), await read(file));
});
