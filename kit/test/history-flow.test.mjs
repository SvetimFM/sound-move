import assert from "node:assert/strict";
import test from "node:test";
import { deskApp } from "./history-adapter.mjs";
import { copies } from "./long-offers.mjs";

test("B2010, B2015–2018, B2025 • a disputed version, the original carrier, pair, search and comparison table", async () => {
  const data = copies("bids"),
    a = await deskApp(data);
  const original = data.offers[1].id,
    revised = data.offers.at(-1).id;
  const evidence = a.root.innerHTML.match(
    new RegExp(`data-act="concern" data-id="${revised}" data-extra="([^"]+)"`),
  )[1];
  await a.hit(a.control("concern", revised, evidence));
  assert.match(a.dialog.innerHTML, /Review carrier check · Offer #2/);
  assert.match(a.dialog.innerHTML, /The office you called disputed/);
  await a.click("close");
  assert.ok(!a.dialog.open);
  for (const [query, n] of [
    ["#2", 2],
    ["MC0000001", 12],
    ["juniper", 40],
  ]) {
    assert.ok(!a.panel(n).open);
    const id = data.offers[n - 1].id;
    await a.search(query, id, n);
    assert.deepEqual(a.focus.at(-1), [`offer-${id}`, true, true]);
    const current = a.part(n, "check", id, "carrier");
    await a.toggle(n);
    assert.equal(current, a.part(n, "check", id, "carrier"));
    await a.toggle(n, false);
    assert.equal(a.panel(n).body.innerHTML, "");
  }
  await a.hit(a.control("bidPair"));
  await a.click("bidTable");
  assert.deepEqual(a.focus.at(-1), ["compare", true, true]);
  assert.equal(a.panel("table").body.innerHTML.match(/<td>/g).length, 1000);
  await a.toggle("table", false);
  assert.equal(a.panel("table").body.innerHTML, "");
  await a.hit(a.control("compare"));
  assert.deepEqual(a.focus.at(-1), ["compare", true, true]);
  await a.hit(a.control("bidPair"));
  await a.click("bidSource", original);
  assert.deepEqual(a.focus.at(-1), [`offer-${original}`, true, true]);
  assert.ok(!a.panel(12).open);
  assert.ok(a.panel("table").open);
  await a.click("nav", "companies");
  await a.click("seeOffer", revised);
  assert.deepEqual(a.focus.at(-1), [`offer-${revised}`, true, true]);
  assert.ok(!a.panel(2).open);
  assert.ok(!a.panel("table").open);
  assert.equal(a.files.length, 0);
});

test("B2017–2019 • the controls are complete, individually labeled and leave the choice open", async () => {
  const data = copies("delivery", 12),
    a = await deskApp(data);
  const id = data.offers[0].id;
  const panel = await a.toggle(1);
  const before = a.root.innerHTML;
  panel.history.open = true;
  for (const [key, extra, title] of [
    ["choose", "", "Use this reference?"],
    ["bidPair", "", "Compare offers"],
    ["questions", "", "Questions for the mover"],
    ["readOffer", "", "Check the fine print"],
    ["check", "company", "Check the company"],
    ["offer", "", "Add a revision"],
    ["remove", "offers", "Remove this offer?"],
    ["scope", "", "Check the written list"],
    ["paymentHelp", "", "Before you pay"],
  ]) {
    await a.hit(a.part(1, key, id, extra));
    assert.ok(a.dialog.open, key);
    assert.ok(a.dialog.innerHTML.includes(`>${title}</h2>`), key);
    if (key === "offer") assert.match(a.dialog.innerHTML, /Starts from #1 · Fictional Ferry/);
    if (key !== "paymentHelp") {
      await a.click("close");
      assert.ok(!a.dialog.open, key);
    }
    assert.equal(a.root.innerHTML, before);
    assert.equal(panel, a.panel(1));
    assert.ok(panel.history.open);
  }
});

test("B2018, B2020 • an edit restores the outer and inner disclosures before focus moves to #13", async () => {
  const data = copies("delivery", 12),
    a = await deskApp(data),
    id = data.offers[0].id;
  const original = await a.toggle(1);
  original.history.open = true;
  await a.toggle(9);
  await a.toggle("table");
  const old = a.part(1, "offer", id);
  await a.hit(old);
  a.crewForm.values = {
    vendor: "Fictional New Terms",
    kind: "proposed",
    role: "carrier",
    quoteType: "binding",
    valuation: "unknown",
    total: "6200",
    written: "on",
  };
  await a.document.send("submit", a.crewForm);
  assert.ok(a.dialog.open);
  a.crewForm.values.checkedTerms = "on";
  await a.dialog.send("input", { name: "checkedTerms", checked: true });
  await a.document.send("submit", a.crewForm);
  assert.equal(a.dialog.open, false, a.error.textContent);
  assert.ok(a.panel(1).open && a.panel(1).history.open && a.panel(9).open);
  assert.notEqual(a.panel(1), original);
  assert.ok(a.panel("table").open);
  assert.equal(a.panel("table").body.innerHTML.match(/<td>/g).length, 286);
  assert.ok(a.panel("table").body.innerHTML.includes("Fictional New Terms"));
  assert.deepEqual(a.focus.at(-1), [a.panel(13).id.replace("open-", "offer-"), true, true]);
  assert.ok(a.root.innerHTML.includes("In your plan · #2 · Agreed terms"));
  const next = a.panel(13).id.slice("open-".length);
  await a.hit(a.part(13, "clarify", next));
  assert.match(a.dialog.innerHTML, /Clarify the terms/);
  assert.match(a.dialog.innerHTML, /4,850\.00/);
  assert.match(a.dialog.innerHTML, /6,200\.00/);
  await a.click("close");
  await a.hit(old);
  assert.ok(!a.dialog.open);
  await a.hit(a.part(1, "offer", id));
  assert.ok(a.dialog.open);
});

test("B2021–2025 • closed and reopened controls, changed IDs and stale events cannot edit the current or next move", async () => {
  const data = copies("delivery"),
    a = await deskApp(data);
  const id = data.offers[0].id;
  const numbers = [1, ...Array.from({ length: 38 }, (_, i) => i + 3), "table"];
  for (const n of numbers) await a.toggle(n);
  const n1 = a.panel(1);
  n1.history.open = true;
  const controls = [
    a.part(1, "check", id, "company"),
    a.part(1, "remove", id, "offers"),
    a.part(1, "choose", id),
  ];
  const never = async (targets) => {
    for (const el of targets) {
      await a.hit(el);
      assert.equal(a.dialog.open, false);
    }
  };
  n1.open = false;
  await never(controls);
  for (const n of numbers) {
    await a.toggle(n, false);
    assert.equal(a.panel(n).body.innerHTML, "");
    assert.equal(a.panel(n).body.buttons.length, 0);
  }
  await a.toggle(1);
  await never(controls);
  const change = a.part(1, "choose", id);
  change.dataset.id = data.offers[10].id;
  await never([change]);
  change.dataset.id = id;
  n1.dataset.version = "12";
  await never([change]);
  n1.dataset.version = "1";
  await a.hit(change);
  assert.match(a.dialog.innerHTML, /Use this reference/);
  await a.click("close");
  const oldFind = a.control("findOffer");
  await a.click("nav", "plan");
  await never([change, oldFind]);
  const next = copies("delivery");
  next.offers[0].terms.vendor = "Fictional Other Move";
  await a.load(next);
  assert.ok(!a.panel(1).open);
  assert.equal(n1.id, a.panel(1).id);
  n1.body.innerHTML = "";
  await a.root.send("toggle", n1);
  assert.equal(n1.body.innerHTML, "");
  assert.equal(a.panel(1).body.innerHTML, "");
  await never([change, oldFind]);
  await a.toggle(1);
  await never([change, oldFind]);
  await a.hit(a.part(1, "choose", id));
  assert.match(a.dialog.innerHTML, /Fictional Other Move/);
  assert.equal(a.files.length, 0);
});

test("B2026, B2029, B2031 • a rendered quote history never becomes an implicit print job", async () => {
  const data = copies("delivery", 12),
    a = await deskApp(data);
  await a.toggle("table");
  await a.toggle(1);
  a.panel(1).history.open = true;
  const blank = async () => {
    await a.window.send("beforeprint");
    assert.ok(a.printer.innerHTML.includes("Moving day · pocket checklist"));
    assert.doesNotMatch(a.printer.innerHTML, /Fictional Ferry|4,850/);
    await a.window.send("afterprint");
  };
  await blank();
  await a.hit(a.control("print", "movers"));
  assert.match(a.dialog.innerHTML, /Offer comparison/);
  await blank();
  const printed = [];
  a.window.print = () => printed.push(a.printer.innerHTML);
  const form = a.ink.form;
  form.values = {};
  await a.document.send("submit", form);
  assert.equal(printed.length, 1);
  assert.match(printed[0], /Fictional Ferry/);
  await a.window.send("afterprint");
  await blank();
  assert.ok(a.panel(1).history.open);
  assert.equal(a.files.length, 0);
});
