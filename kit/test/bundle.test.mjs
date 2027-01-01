import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import test from "node:test";
import { Script } from "node:vm";
import { build, modules } from "../build.mjs";
import { blank, make, parseBytes, serialize } from "../src/engine.mjs";
import * as Locked from "../src/locked.mjs";
import { aidAdapter } from "./aid-adapter.mjs";
import { calls } from "./call-adapter.mjs";
import { depositAdapter } from "./deposit-adapter.mjs";
import { guide, surface, useRandomBytesForIDs } from "./guide-runtime.mjs";
import { helpAdapter } from "./help-adapter.mjs";
import { apply, fixtureIDs } from "./helpers.mjs";
import { paymentAdapter } from "./pay-fields.mjs";
import { worksheetAdapter } from "./worksheet-adapter.mjs";

const password = "Practice only 🌲 · Mudanza del café";
const known = new File(
  [
    readFileSync(
      new URL("../../schemas/fixtures/SeattleProtectedCopy/known.json", import.meta.url),
    ),
  ],
  "known.json",
);

test("every named module export, including async functions, survives offline bundling", async () => {
  const { ctx } = guide();
  for (const [name, file] of Object.entries(modules)) {
    assert.match(name, /^\w+$/u);
    if (file === "app") {
      // The entry point starts the UI on load and only runs inside the fixture.
      assert.doesNotMatch(
        readFileSync(new URL("../src/app.mjs", import.meta.url), "utf8"),
        /^\s*export\s/mu,
      );
      assert.deepEqual(Object.keys(new Script(name).runInContext(ctx)), []);
      continue;
    }
    const source = await import(`../src/${file}.mjs`);
    const bundled = new Script(name).runInContext(ctx);
    assert.deepEqual(Object.keys(bundled).sort(), Object.keys(source).sort(), file);
    for (const prop of Object.keys(source))
      assert.equal(typeof bundled[prop], typeof source[prop], prop);
  }
});

test("the exact distributed script protects a copy, checks the download and opens it again", async () => {
  const app = guide();
  const { root, window, printer, dialog, select, click, files, submit, verify, reminder, error } =
    app;
  const start = root.innerHTML;
  await select(known);
  assert.match(dialog.innerHTML, /Unlock a saved copy/);
  await submit(`${password}!`);
  assert.match(error.textContent, /Couldn’t unlock/);
  assert.doesNotMatch(dialog.innerHTML, /Tacoma/);
  await submit(password.normalize("NFD"));
  assert.match(dialog.innerHTML, /Open this move/);
  assert.match(dialog.innerHTML, /Tacoma/);
  assert.equal(root.innerHTML, start);
  await submit();
  assert.ok(!dialog.open);
  assert.match(root.innerHTML, /Tacoma/);
  assert.equal(await window.send("beforeunload"), false);
  await click("save");
  assert.match(dialog.innerHTML, /Prepare protected copy/);
  await submit(password, `${password} `);
  assert.match(error.textContent, /don’t match/);
  assert.equal(files.length, 0);
  await submit(password, password);
  assert.match(dialog.innerHTML, /Download protected copy/);
  assert.equal(files.length, 0);
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /Tacoma|password|Seattle|Practice only/);
  await window.send("afterprint");
  await submit();
  assert.equal(files.length, 1);
  assert.equal(files[0].name, "Homer-protected.json");
  assert.equal(await window.send("beforeunload"), true);
  assert.ok(!reminder.hidden);
  assert.match(dialog.innerHTML, /Check your download/);
  await verify(known);
  assert.match(error.textContent, /doesn’t match/);
  assert.equal(await window.send("beforeunload"), true);
  await click("close");
  assert.match(reminder.innerHTML, /Check last download/);
  await click("checkCopy");
  await verify(files[0]);
  assert.match(dialog.innerHTML, /Download matches/);
  assert.equal(await window.send("beforeunload"), false);
  assert.ok(reminder.hidden);
  const other = await calls();
  await other.select(files[0]);
  await other.submit(password);
  assert.match(other.dialog.innerHTML, /7,250\.01/);
  await other.submit();
  // A partial delivery came after the original refusal. Verify what the
  // resident sees next and what was actually preserved in the report.
  assert.match(other.root.innerHTML, /Review a reported delivery/);
  assert.doesNotMatch(
    other.root.innerHTML,
    /declined to give the location|Private dispatch detail/,
  );
  await other.tap("incidentOpen", "a059af15-e80d-41f0-ab85-000000000001");
  assert.match(other.root.innerHTML, /declined to give the location/);
  assert.match(other.root.innerHTML, /7,250\.01/);
  assert.match(other.root.innerHTML, /A carton is here/);
  assert.match(other.root.innerHTML, /Confirm delivery of the rest/);
});

test("the offline script handles a browser without subtle crypto and still checks an explicitly plain file", async () => {
  const app = guide({ crypto: { randomUUID: () => globalThis.crypto.randomUUID() } });
  await app.select(known);
  assert.ok(!app.dialog.open);
  await app.click("tryMove", "family");
  await app.click("save");
  assert.match(app.dialog.innerHTML, /Web Crypto/);
  assert.doesNotMatch(app.dialog.innerHTML, /type="password"|type="submit"/);
  assert.equal(app.files.length, 0);
  await app.click("plainCopy");
  assert.match(app.dialog.innerHTML, /Anyone with this file/);
  await app.submit();
  assert.equal(app.files.length, 1);
  assert.ok(JSON.parse(await app.files[0].text()).move.demo);
  await app.verify(app.files[0]);
  assert.match(app.dialog.innerHTML, /Download matches/);
  assert.match(app.dialog.innerHTML, /readable without a password/);
});

test("a file password is independent of login forms. Return honors composition, skips repeats and moves focus", async () => {
  const { dialog, click, fields, files, document, select } = guide();
  await click("tryMove", "family");
  await click("save");
  assert.doesNotMatch(dialog.innerHTML, /<form|type="submit"|name="copyPass"/);
  const enter = (id, values = {}) =>
    dialog.send("keydown", fields[id], { key: "Enter", ...values });
  fields.copyPass.value = password;
  let focused = 0;
  fields.copyAgain.focus = () => focused++;
  assert.equal(await enter("copyPass", { isComposing: true }), false);
  assert.equal(focused, 0);
  assert.equal(await enter("copyPass"), true);
  assert.equal(focused, 1);
  fields.copyAgain.value = password;
  assert.equal(await enter("copyAgain", { repeat: true }), true);
  assert.equal(fields.copyAgain.value, password);
  document.hidden = true;
  await document.send("visibilitychange");
  assert.deepEqual([fields.copyPass.value, fields.copyAgain.value], ["", ""]);
  document.hidden = false;
  fields.copyPass.value = fields.copyAgain.value = password;
  assert.equal(await enter("copyAgain"), true);
  assert.match(dialog.innerHTML, /Download protected copy/);
  assert.equal(files.length, 0);
  await click("close");
  await select(known);
  fields.copyPass.value = password;
  assert.equal(await enter("copyPass"), true);
  assert.match(dialog.innerHTML, /Open this move/);
  assert.equal(fields.copyPass.value, "");
  await click("close");
  assert.equal(files.length, 0);
});

test("the distributed rate calculator uses the chosen method and carries the reviewed worksheet", () => {
  const { ctx } = guide();
  const { Y, U, E, W, Z } = new Script("({Y,U,E,W,Z})").runInContext(ctx);
  const data = new FormData();
  for (const [name, value] of Object.entries({
    basis: "crew_time",
    rateLow: "180",
    low: "61",
    minimum: "60",
    travelLow: "0",
  }))
    data.set(name, value);
  assert.throws(() => Y.priceResult(data), /records time/);
  for (const [method, cost] of [
    ["nearest", "$180.00"],
    ["minute", "$183.00"],
    ["up", "$225.00"],
  ]) {
    data.set("recording", method);
    if (method === "up") data.set("increment", "15");
    const html = U.content(Y.priceResult(data));
    assert.ok(html.includes(cost), method);
  }
  const book = E.parseBytes(
    readFileSync(new URL("../../schemas/vectors/seattle-hourly.json", import.meta.url)),
  );
  const option = Z.costs(book)[1];
  assert.deepEqual(Array.from(W.total(option.sheet.lines)), [63736, 98535]);
  assert.equal(Z.review(book, option).comparable, null);
});

test("in the shipped HTML, save, correct, compare, print only this shift and return to the live move", async () => {
  const { window, root, document, dialog, printer, crewForm, click, error } = guide();
  const run = (action, extra = "") => click("crew", action, extra, crewForm);
  const submit = async (values) => {
    crewForm.values = values;
    await document.send("submit", crewForm);
  };
  const enter = (time, activity) => submit({ day: "2025-01-28", zone: "seattle", activity, time });
  assert.match(root.innerHTML, /Time the crew/);
  await click("crew", "start");
  assert.match(dialog.innerHTML, /Start work now/);
  crewForm.values = { part: "whole_move" };
  await run("earlier");
  assert.match(dialog.innerHTML, /Earlier start/);
  await submit({
    day: "2025-01-28",
    zone: "seattle",
    activity: "work",
    time: "09:05",
  });
  assert.match(root.innerHTML, /Continue crew log/);
  for (const [time, kind] of [
    ["10:22", "pause"],
    ["11:07", "drive"],
    ["10:37", "work"],
    ["11:32", "wait"],
    ["11:44", "work"],
    ["12:28", "end"],
  ]) {
    await run("missed");
    await enter(time, kind);
  }
  assert.match(dialog.innerHTML, /203 min recorded/);
  await run("correct", "6");
  await enter("12:30", "end");
  assert.match(dialog.innerHTML, /205 min recorded/);
  assert.doesNotMatch(root.innerHTML, /Continue crew log/);
  await run("terms");
  await submit({
    part: "whole_move",
    recording: "nearest",
    minimum: "1h",
    outside: "0",
    drive: "include",
    wait: "unknown",
    basis: "crew",
    rate: "180",
    chargedMinutes: "3:30",
    chargedAmount: "630",
  });
  assert.match(dialog.innerHTML, /\$45.00–\$90.00 above/);
  assert.match(dialog.innerHTML, /15–30 min above/);
  await run("request");
  assert.match(dialog.innerHTML, /itemized copy/);
  assert.doesNotMatch(dialog.innerHTML, /\$630|205 min|12:28|09:05/);
  await click("close");
  await run("paper");
  assert.match(dialog.innerHTML, /Earlier 1/);
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /12:28|\$630/);
  await window.send("afterprint");
  let printed = "";
  window.print = () => {
    printed = printer.innerHTML;
  };
  await run("print");
  assert.equal(printer.innerHTML, "");
  assert.ok(printed);
  assert.match(printed, /12:28/);
  assert.match(printed, /12:30/);
  assert.match(printed, /\$630.00/);
  assert.doesNotMatch(printed, /payment ledger|data-act=|Moving day · pocket/);
  await window.send("afterprint");
  await click("close");
  await run("omit", "6");
  await submit({});
  assert.match(dialog.innerHTML, /159 min recorded/);
  assert.doesNotMatch(dialog.innerHTML, /\$45.00–\$90.00/);
  assert.match(root.innerHTML, /Continue crew log/);
  await run("erase");
  await submit({});
  assert.ok(!dialog.open);
  assert.doesNotMatch(root.innerHTML, /Continue crew log/);
  assert.ok(!error.textContent, error.textContent);
});

test("the shipped script checks the original hourly estimate, then accepts a different actual headcount", async () => {
  const app = guide();
  const { root, document, dialog, crewForm, click, error } = app;
  const run = (act, extra = "") => click("crew", act, extra, crewForm);
  const submit = async (values) => {
    crewForm.values = values;
    await document.send("submit", crewForm);
  };
  const bytes = readFileSync(new URL("../../schemas/vectors/seattle-hourly.json", import.meta.url));
  const option = JSON.parse(bytes).planning.costs[1];
  await app.select(new File([bytes], "hourly.json"));
  assert.match(dialog.innerHTML, /Open this move/);
  await app.submit();
  assert.ok(!dialog.open);
  assert.match(root.innerHTML, /Tacoma/);
  await click("costOption", option.id);
  assert.match(dialog.innerHTML, /Recheck this imported option/);
  await submit({ title: "Rental with help", method: "rental", again: true });
  assert.ok(!dialog.open, error.textContent);
  await run("start");
  crewForm.values = { part: "pickup" };
  await run("earlier");
  const stamp = { day: "2025-01-28", zone: "seattle", activity: "work", time: "09:00" };
  await submit(stamp);
  await run("missed");
  await submit({ ...stamp, activity: "end", time: "10:01" });
  const text = dialog.innerHTML;
  assert.match(text, /61 min working/);
  assert.match(text, /Rental with help · line 4/);
  assert.doesNotMatch(text, /undefined|line 5/);
  const match = text.match(/data-id="rate" data-extra="([^"]+)"/);
  assert.ok(match);
  await run("rate", match[1]);
  assert.match(dialog.innerHTML, /Each worker per hour · \$55.37/);
  assert.doesNotMatch(dialog.innerHTML, /name="rate"|name="workers"[^>]*value="2"/);
  const data = { outside: "0", drive: "unknown", wait: "unknown", workers: "3" };
  await submit(data);
  assert.match(error.textContent, /written terms/);
  await submit({ ...data, checkedRate: "on" });
  assert.match(dialog.innerHTML, /\$179.95–\$179.96/);
  assert.doesNotMatch(dialog.innerHTML, /Rental with help|Use an hourly rate from planning/);
});

test("the offline example keeps selection independent of comparison, opens the right draft and returns without saving", async () => {
  const { click, dialog, root, files, printer } = guide();
  await click("tryMove", "bids");
  assert.match(root.innerHTML, /In your plan · #1 · Estimate/);
  assert.ok(dialog.open);
  assert.ok(
    dialog.innerHTML.indexOf("disputed the offer") < dialog.innerHTML.indexOf("$570.00 lower"),
  );
  assert.match(dialog.innerHTML, /\$80\.00–\$530\.00 higher/);
  const versions = [
    ...root.innerHTML.matchAll(/<article id="offer-([a-f0-9-]+)"[^>]*aria-label="Offer #(\d+)/g),
  ];
  assert.deepEqual(
    versions.map((x) => Number(x[2])),
    [1, 4, 3, 2],
  );
  const keys = versions.sort((a, b) => Number(a[2]) - Number(b[2])).map(([, id]) => id);
  assert.equal(keys.length, 4);
  const [first, broker, related, substitute] = keys;
  await click("bidSwap");
  assert.match(dialog.innerHTML, /\$80\.00–\$530\.00 lower/);
  assert.match(dialog.innerHTML, /A · #2/);
  await click("bidQuestions", broker);
  assert.match(dialog.innerHTML, /Questions · A · #2/);
  assert.match(dialog.innerHTML, /\$4,280\.00/);
  assert.doesNotMatch(dialog.innerHTML, /Fictional|\$4,850|Pine room|disputed|Sample note/);
  await click("close");
  assert.match(dialog.innerHTML, /Swap A and B/);
  await dialog.send("change", { name: "bidA", value: related });
  assert.match(dialog.innerHTML, /Possibly related · #2/);
  await dialog.send("change", { name: "bidA", value: substitute });
  assert.match(dialog.innerHTML, /Earlier · #2/);
  await click("bidSource", broker);
  assert.equal(dialog.open, false);
  await click("bidPair");
  assert.match(dialog.innerHTML, /Earlier · #2/);
  await click("bidFull", first);
  assert.match(dialog.innerHTML, /Questions · B · #1/);
  assert.match(dialog.innerHTML, /confirm the following in writing/);
  await click("close");
  await click("bidTable");
  assert.equal(dialog.open, false);
  assert.match(root.innerHTML, /In your plan · #1 · Estimate/);
  assert.equal(files.length, 0);
  assert.ok(!printer.innerHTML);
});

// Mimic only the boundaries used by the itemized worksheet. The offers,
// review gate, save and encryption all run in the same bundled script.
function priceCheck() {
  const app = guide();
  const { math, dialog, priceForm, document, window, crewForm: form } = app;
  const review = surface(),
    choice = surface(),
    warning = surface(),
    message = surface(),
    save = surface();
  const events = [];
  const elements = {};
  for (const name of ["total", "deposit"]) {
    const input = {
      ...surface(),
      name,
      form,
      closest() {
        return null;
      },
      get value() {
        return form.values[name] ?? "";
      },
      set value(s) {
        form.values[name] = s;
      },
      dispatchEvent(e) {
        assert.equal(e.type, "input");
        assert.equal(e.bubbles, true);
        events.push(dialog.send("input", input));
      },
    };
    elements[name] = input;
  }
  form.elements = { namedItem: (key) => elements[key] };
  math.contains = () => true;
  dialog.contains = (el) => el === form || el === choice || Object.values(elements).includes(el);
  const other = dialog.querySelector;
  dialog.querySelector = (key) =>
    ({
      "#modal": form,
      "#term-review": review,
      "#quick-stops": choice,
      "#quick-stops-error": warning,
      'button[type="submit"]': save,
    })[key] ?? other(key);
  math.querySelector = (key) =>
    ({ "#math-form": priceForm, "#math-error": message })[key] ?? surface();
  window.confirm = () => true;
  async function act(key, values = {}, i = null) {
    priceForm.values = values;
    if (key === "submit") await math.send("submit", priceForm);
    else if (key === "escape") await math.send("cancel");
    else
      await math.send("click", {
        closest() {
          return { dataset: { math: key, index: i === null ? "" : String(i) } };
        },
      });
    await Promise.all(events);
  }
  const record = () => document.send("submit", form);
  return { ...app, act, form, record, choice, warning, review, message, save };
}
const fromKent = {
  fromCity: "Seattle, WA → Kent, WA",
  method: "professional",
  fromState: "",
  toCity: "",
  toState: "",
};
const firstTerms = {
  vendor: "Example South Sound",
  kind: "estimate",
  quoteType: "unknown",
  role: "unknown",
  valuation: "unknown",
  terms: "Carry piano upstairs.",
};
const estimate =
  "Transporte Volcánico: $5,000\nCrédito por embalaje: −$300\nCombustible: $150\nTotal: $4,850.01\nDepósito: $0\nTarifa: $180 por hora";

test("the distributed file preserves a two-city setup and terms while returning one reviewed price at a time", async () => {
  const app = priceCheck();
  const {
    root,
    setup,
    dialog,
    math,
    printer,
    window,
    form,
    act,
    click,
    record,
    review,
    warning,
    save,
    message,
  } = app;
  setup.values = { ...fromKent };
  await click("checkMath");
  assert.ok(math.open);
  await act("language", { prices: estimate });
  assert.match(math.innerHTML, /Volcánico/);
  await act("submit", { prices: estimate });
  assert.match(math.innerHTML, /Crédito por embalaje/);
  assert.doesNotMatch(root.innerHTML, /Volcánico/);
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /Kent|Volcánico|4,850.01/);
  await window.send("afterprint");
  await act("submit", {});
  assert.match(message.textContent, /marca la casilla/);
  await act("submit", { confirmed: "on" });
  assert.match(math.innerHTML, /mayor por \$0.01/);
  assert.doesNotMatch(math.innerHTML, /Volcánico/);
  await act("submit", { "apply-total": "on" });
  assert.equal(math.open, false, message.textContent);
  assert.equal(math.innerHTML, "");
  assert.ok(dialog.open);
  assert.deepEqual(form.values, { total: "4850.01" });
  assert.match(dialog.innerHTML, /Use both cities · Seattle, WA → Kent, WA/);
  Object.assign(form.values, firstTerms, { deposit: "235.19" });
  await record();
  assert.equal(warning.hidden, false);
  assert.equal(review.innerHTML, "");
  form.values.firstStops = "pair";
  await record();
  assert.match(review.innerHTML, /Example South Sound/, app.error.textContent);
  assert.equal(save.disabled, true);
  form.values.checkedTerms = "on";
  await dialog.send("input", { name: "checkedTerms", checked: true });
  assert.equal(save.disabled, false);
  await click("checkMath", "", "", form);
  await act("current");
  assert.match(math.innerHTML, /Open quote form/);
  await act("change", {}, 1);
  await act("submit", { "line-role": "deposit", "line-price": "0" });
  assert.match(math.innerHTML, /Original<\/span> Deposit requested · \$235.19/);
  await act("submit", { confirmed: "on" });
  assert.match(math.innerHTML, /Currently \$235.19/);
  await act("submit", { "apply-deposit": "on" });
  assert.equal(math.open, false, message.textContent);
  assert.equal(review.hidden, true);
  assert.equal(review.innerHTML, "");
  assert.equal(save.textContent, "Review terms");
  delete form.values.checkedTerms;
  assert.deepEqual(form.values, {
    ...firstTerms,
    firstStops: "pair",
    total: "4850.01",
    deposit: "0.00",
  });
  await record();
  assert.equal(review.hidden, false);
  assert.equal(save.disabled, true);
  assert.doesNotMatch(root.innerHTML, /Example South Sound/);
  form.values.checkedTerms = "on";
  await record();
  assert.equal(dialog.open, false, app.error.textContent);
  assert.match(root.innerHTML, /Check the Washington permit/);
  assert.match(root.innerHTML, /Deposit \$0.00/);
  await click("nav", "plan");
  assert.match(root.innerHTML, /Seattle, WA → Kent, WA/);
  await click("save");
  await app.submit(password, password);
  await app.submit();
  assert.equal(app.files.length, 1);
  const copy = Locked.inspect(new Uint8Array(await app.files[0].arrayBuffer()));
  const book = await Locked.unlock(copy, password);
  assert.equal(book.profile.toCity, "Kent");
  assert.equal(book.offers[0].terms.total.amountCents, 485001);
  assert.equal(book.offers[0].terms.deposit.amountCents, 0);
  assert.equal(book.offers[0].terms.terms, firstTerms.terms);
  assert.doesNotMatch(
    JSON.stringify(book),
    /Volcánico|firstStops|235\.19|23519|diferencia|tarifa|line-role/i,
  );
});
test("a stale offer cannot receive a worksheet, and pagehide drops both the text reading and the nested check", async () => {
  const { setup, math, window, dialog, form, record, act, click, message, priceForm } =
    priceCheck();
  setup.values = { ...fromKent };
  await click("quickQuote");
  await click("readOffer", "", "", form);
  form.values = { selection: `Company: Example Household\n${estimate}` };
  await record();
  assert.match(dialog.innerHTML, /Use both cities/);
  form.values = { ...firstTerms, total: "50", deposit: "10" };
  await click("checkMath", "", "", form);
  assert.match(math.innerHTML, /Volcánico/);
  await act("submit", { confirmed: "on" });
  form.values.total = "80";
  await act("submit", { "apply-deposit": "on" });
  assert.match(message.textContent, /form changed/);
  assert.equal(form.values.deposit, "10");
  assert.ok(math.open);
  priceForm.values = { question: "a temporary question" };
  await window.send("pagehide");
  assert.ok(!math.open && !dialog.open);
  assert.equal(math.innerHTML, "");
  assert.equal(dialog.innerHTML, "");
});
test("leaving a worksheet keeps unsubmitted text and an approved quote separate from the example", async () => {
  const { math, window, form, dialog, act, click, record, review } = priceCheck();
  await click("quickQuote");
  form.values = { ...firstTerms, total: "50", deposit: "10" };
  await record();
  const signed = review.innerHTML;
  assert.ok(signed);
  await click("checkMath", "", "", form);
  await act("example", { prices: estimate });
  await act("submit", { confirmed: "on" });
  assert.doesNotMatch(math.innerHTML, /apply-total|Volcánico/);
  await act("escape");
  assert.match(math.innerHTML, /Volcánico/);
  window.confirm = () => false;
  await act("escape", { prices: estimate });
  assert.ok(math.open);
  window.confirm = () => true;
  await act("escape", { prices: estimate });
  assert.equal(math.innerHTML, "");
  assert.equal(math.open, false);
  assert.equal(review.innerHTML, signed);
  assert.equal(form.values.total, "50");
  assert.ok(dialog.open);
});
test("the initial crew mark and price requests cannot accidentally discard a suggested route", async () => {
  for (const action of ["quickCharge", "quickRelease", "quickQuote", "crew"]) {
    const { dialog, root, form, click, setup, warning } = priceCheck();
    setup.values = { ...fromKent };
    await click(action, action === "crew" ? "start" : "");
    assert.match(dialog.innerHTML, /Use both cities/, action);
    assert.doesNotMatch(dialog.innerHTML, /name="firstStops" value="\w+" checked/);
    if (action !== "crew") continue;
    form.values = { part: "whole_move" };
    await click("crew", "work", "", form);
    assert.equal(warning.hidden, false);
    assert.match(root.innerHTML, /Make my plan/);
    form.values.firstStops = "pair";
    await click("crew", "work", "", form);
    assert.doesNotMatch(root.innerHTML, /Make my plan/);
    await click("nav", "plan");
    assert.match(root.innerHTML, /Seattle, WA → Kent, WA/);
  }
});

test("an unseen revision and a deposit waiver cannot enter a portable move through reading or correction", async () => {
  const app = priceCheck();
  const { setup, math, act, click, record, form, dialog, review, save, files } = app;
  setup.values = { ...fromKent };
  await click("quickQuote");
  await click("readOffer", "", "", form);
  form.values = {
    selection:
      "Company: Example South Sound\nTotal: $4,850\nDeposit: $200\nPickup: June 17, 2027\nEl precio cambió a $5,800\nSin depósito",
  };
  await record();
  assert.match(dialog.innerHTML, /Check the total on lines 2 and 5/);
  assert.match(dialog.innerHTML, /Check the deposit on lines 3 and 6/);
  assert.match(dialog.innerHTML, /Use both cities/);
  assert.doesNotMatch(dialog.innerHTML, /value="(?:4850|200|5800)(?:\.00)?"/);
  form.values = {
    ...firstTerms,
    firstStops: "pair",
    total: "",
    deposit: "",
    pickup1: "2027-06-17",
    pickup2: "2027-06-17",
  };
  await click("checkMath", "", "", form);
  assert.match(math.innerHTML, /Sin depósito/);
  assert.match(math.innerHTML, /Review flagged lines \(2\)/);
  await act("submit", { confirmed: "on" });
  assert.doesNotMatch(math.innerHTML, /apply-total|apply-deposit/);
  await act("escape");
  assert.ok(!math.open);
  assert.equal(form.values.total, "");
  assert.equal(form.values.deposit, "");
  Object.assign(form.values, { total: "5800.01", deposit: "0" });
  await record();
  assert.match(review.innerHTML, /5,800\.01/, app.error.textContent);
  form.values.checkedTerms = "on";
  await dialog.send("input", { name: "checkedTerms", checked: true });
  assert.equal(save.disabled, false);
  form.values.total = "5800";
  await record();
  assert.ok(dialog.open);
  assert.equal(review.innerHTML, "");
  delete form.values.checkedTerms;
  await record();
  assert.match(review.innerHTML, /5,800\.00/);
  assert.equal(save.disabled, true);
  form.values.checkedTerms = "on";
  await record();
  assert.equal(dialog.open, false, app.error.textContent);
  await click("save");
  await app.submit(password, password);
  await app.submit();
  assert.equal(files.length, 1);
  const book = await Locked.unlock(
    Locked.inspect(new Uint8Array(await files[0].arrayBuffer())),
    password,
  );
  assert.equal(book.offers.length, 1);
  assert.equal(book.offers[0].terms.total.amountCents, 580000);
  assert.equal(book.offers[0].terms.deposit.amountCents, 0);
  assert.equal(book.profile.toCity, "Kent");
  assert.equal(book.offers[0].terms.pickup.earliestOn, "2027-06-17");
  assert.doesNotMatch(
    JSON.stringify(book),
    /485000|580001|4,850|precio|Sin dep|priceIssues|questions|apply-total|selection|sourceLine/,
  );
  const again = guide();
  await again.select(files[0]);
  await again.submit(password);
  assert.match(again.dialog.innerHTML, /Seattle, WA → Kent, WA/);
  assert.doesNotMatch(again.dialog.innerHTML, /5,800\.00/);
  assert.doesNotMatch(again.dialog.innerHTML, /4,850|precio|Sin dep/);
  await again.submit();
  await again.click("nav", "movers");
  assert.match(again.root.innerHTML, /5,800\.00/);
  assert.match(again.root.innerHTML, /Deposit \$0\.00/);
  assert.doesNotMatch(again.root.innerHTML, /4,850|precio|Sin dep/);
});

// Feed the production form handlers with a minimal DOM. No mounted view
// should keep a stale selection, approval or shared message in its file.
test("the offline timeline checks both stops again after correcting a suggestion", async () => {
  const { select, click, submit, dialog, root, document, files, error, crewForm: form } = guide();
  const seed = new File(
    [readFileSync(new URL("../../schemas/fixtures/SeattleGuide/example.json", import.meta.url))],
    "example.json",
  );
  await select(seed);
  await submit();
  assert.match(root.innerHTML, /Review a date change/);
  const start = root.innerHTML;
  await click("profile", "dates");
  assert.match(dialog.innerHTML, /Paste just the lines/);
  assert.match(dialog.innerHTML, /type="submit" disabled/);
  const save = surface(),
    panel = surface(),
    options = surface(),
    accept = surface();
  const controls = {
    "#date-suggestions": options,
    "#date-review": panel,
    "#clear-history": surface(),
    ".error": error,
    'button[type="submit"]': save,
    "#accept-days": accept,
  };
  form.querySelector = (name) => controls[name] ?? null;
  form.elements = {
    namedItem(name) {
      return this[name];
    },
  };
  form.values = { pickup: "2027-01-08", delivery: "2027-01-09", proposedDates: "" };
  for (const name of ["pickup", "delivery", "proposedDates", "acceptDates", "confirmed"]) {
    form.elements[name] = {
      name,
      form,
      get value() {
        return form.values[name];
      },
      set value(val) {
        form.values[name] = val;
      },
      get checked() {
        return !!form.values[name];
      },
      set checked(val) {
        if (val) form.values[name] = "on";
        else delete form.values[name];
      },
      closest(selector) {
        return selector === ".field" ? { querySelector: surface } : null;
      },
    };
  }
  const send = async (name, value) => {
    const input = form.elements[name];
    if (typeof value === "boolean") input.checked = value;
    else input.value = value;
    await dialog.send("input", input);
  };
  const act = (kind, choice) => click(choice ? "suggestDate" : "undoDay", kind, choice, form);
  const raw = "We need to shift pickup from Friday to Sunday.";
  await send("proposedDates", raw);
  assert.match(options.innerHTML, /Which Sunday/);
  assert.match(options.innerHTML, /Delivery comes before pickup/);
  assert.match(options.innerHTML, /Please leave the current booking unchanged/);
  await act("pickup", "2027-01-10");
  assert.ok(save.disabled && accept.hidden);
  assert.match(panel.innerHTML, /before pickup/);
  await send("proposedDates", `${raw}\nEntrega el 12 de enero de 2027`);
  assert.equal(form.values.pickup, "2027-01-08");
  assert.match(options.innerHTML, /Use delivery/);
  await act("delivery", "2027-01-12");
  await act("pickup", "2027-01-10");
  assert.ok(!accept.hidden && save.disabled);
  assert.match(panel.innerHTML, /Line 1 · You chose the week/);
  assert.match(panel.innerHTML, /Line 2 · Date from your message/);
  await send("acceptDates", true);
  assert.ok(!save.disabled);
  await send("delivery", "2027-01-13");
  assert.ok(save.disabled && !form.elements.acceptDates.checked);
  await act("delivery", "2027-01-12");
  await act("delivery");
  assert.equal(form.values.delivery, "2027-01-13");
  assert.doesNotMatch(panel.innerHTML, /Line 2/);
  assert.match(panel.innerHTML, /Delivery · Entered by hand/);
  await document.send("submit", form);
  assert.ok(dialog.open);
  assert.equal(root.innerHTML, start);
  await send("acceptDates", true);
  await document.send("submit", form);
  assert.ok(!dialog.open, error.textContent);
  assert.match(root.innerHTML, /Pickup Jan 10, 2027 · Delivery Jan 13, 2027/);
  assert.match(root.innerHTML, /Earlier dates/);
  assert.equal(files.length, 0);
  await click("save");
  await submit(password, password);
  await submit();
  const restored = await Locked.unlock(
    Locked.inspect(new Uint8Array(await files[0].arrayBuffer())),
    password,
  );
  assert.equal(restored.profile.deliveryOn, "2027-01-13");
  assert.equal(restored.profile.pickupOn, "2027-01-10");
  assert.doesNotMatch(
    JSON.stringify(restored),
    /We need|Which Sunday|Entrega el|proposedDates|acceptDates|Earlier than|Line 2 ·/,
  );
});

test("a revoked pickup stays blank through the offer review and a protected download", async () => {
  const app = priceCheck();
  const { setup, dialog, form, click, record, review, save, files, submit } = app;
  setup.values = { ...fromKent };
  await click("quickQuote");
  await click("readOffer", "", "", form);
  form.values = {
    selection:
      "Company: Example South Sound\nTotal: $800\nPickup: 2028-02-29\nDelivery: 2028-03-07\nRecogida cancelada. Gate code 479055",
  };
  await record();
  assert.match(dialog.innerHTML, /Compare lines 3 and 5/);
  assert.match(dialog.innerHTML, /name="pickup1" value=""/);
  assert.match(dialog.innerHTML, /name="delivery1" value="2028-03-07"/);
  assert.doesNotMatch(dialog.innerHTML, /479055|Recogida cancelada/);
  form.values = {
    ...firstTerms,
    firstStops: "pair",
    total: "800",
    pickup1: "",
    pickup2: "",
    delivery1: "2028-03-07",
    delivery2: "2028-03-07",
  };
  await record();
  assert.match(review.innerHTML, /Example South Sound/, app.error.textContent);
  assert.equal(save.disabled, true);
  form.values.checkedTerms = "on";
  await dialog.send("input", { name: "checkedTerms", checked: true });
  await record();
  assert.ok(!dialog.open, app.error.textContent);
  await click("save");
  await submit(password, password);
  await submit();
  const book = await Locked.unlock(
    Locked.inspect(new Uint8Array(await files[0].arrayBuffer())),
    password,
  );
  assert.equal(book.offers.length, 1);
  const item = book.offers[0].terms;
  assert.equal(item.total.amountCents, 80000);
  assert.equal(item.pickup, null);
  assert.equal(item.delivery.latestOn, "2028-03-07");
  assert.doesNotMatch(JSON.stringify(book), /479055|Recogida|2028-02-29|dateIssues|Compare lines/);
});

test("the shipped timeline keeps focus on open tasks, follows undo and resets order for a new move", async () => {
  const { root, document, window, setup, click } = guide();
  const date = new Date();
  date.setDate(date.getDate() + 4);
  const day = [
    date.getFullYear(),
    String(date.getMonth() + 1).padStart(2, "0"),
    String(date.getDate()).padStart(2, "0"),
  ].join("-");
  setup.id = "setup";
  setup.values = {
    method: "rental",
    fromCity: "Seattle",
    toCity: "Seattle",
    fromState: "WA",
    toState: "WA",
    pickup: day,
    sameDay: day,
  };
  let focus = null;
  const at = (key) => ({
    ...surface(),
    dataset: { task: key },
    getBoundingClientRect() {
      return { top: 170 };
    },
    focus() {
      focus = key;
    },
  });
  const old = root.querySelector;
  const all = () =>
    Array.from(root.innerHTML.matchAll(/data-task="([^"]+)"([^>]*)>/g), (m) => ({
      ...at(m[1]),
      checked: m[2].includes("checked"),
    }));
  root.querySelectorAll = (selector) => {
    if (selector === "#timeline [data-task]") return all();
    if (selector === "#timeline [data-task]:not(:checked)") return all().filter((t) => !t.checked);
    return [];
  };
  root.querySelector = (name) => {
    if (name === "#done summary") return at("summary");
    if (name === '[data-act="order"]') return at("switch");
    const key = name.match(/^\[data-task="([^"]+)"\]$/)?.[1];
    if (key) return all().find((t) => t.dataset.task === key);
    return old(name);
  };
  window.innerHeight = 600;
  window.scrollBy = () => {};
  await document.send("submit", setup);
  assert.match(root.innerHTML, /Pickup in 4 days/);
  assert.equal(all()[0].dataset.task, "transport");
  const tap = async (key) => {
    const before = all();
    const index = before.findIndex((t) => t.dataset.task === key);
    assert.ok(index >= 0);
    const el = before[index];
    el.checked = !el.checked;
    const q = before.map((t) => (t === el ? el : t));
    const query = root.querySelectorAll;
    root.querySelectorAll = (name) => (name === "#timeline [data-task]" ? q : query(name));
    focus = null;
    try {
      await root.send("change", el);
    } finally {
      root.querySelectorAll = query;
    }
    assert.equal(all().find((t) => t.dataset.task === key)?.checked, el.checked);
    return focus;
  };
  assert.equal(await tap("transport"), "access");
  assert.match(root.innerHTML, /1 of 16 done/);
  assert.equal(await tap("transport"), "transport");
  assert.match(root.innerHTML, /0 of 16 done/);
  await click("order");
  assert.equal(focus, "switch");
  assert.match(root.innerHTML, /Show priorities first/);
  assert.equal(all()[0].dataset.task, "supplies");
  await click("nav", "transport");
  await click("nav", "plan");
  assert.equal(all()[0].dataset.task, "supplies");
  await click("order");
  assert.equal(all()[0].dataset.task, "transport");
  for (let left = all().length; left > 0; left--) {
    const f = await tap(all()[0].dataset.task);
    assert.equal(f, left === 1 ? "summary" : all()[0].dataset.task);
  }
  assert.equal(all().length, 16);
  assert.match(root.innerHTML, /Checklist complete/);
  assert.equal(await tap("access"), "access");
  await click("order");
  assert.match(root.innerHTML, /Show priorities first/);
  // A deferred setup event from before this move cannot start a new one.
  const before = root.innerHTML;
  await document.send("submit", setup);
  assert.equal(root.innerHTML, before);
  // Confirm a reset, then submit the same plan from the actual setup screen.
  await click("reset");
  await click("copyNext");
  assert.match(root.innerHTML, /Your Seattle move/);
  await document.send("submit", setup);
  assert.match(root.innerHTML, /Show in date order/);
  assert.equal(all()[0].dataset.task, "transport");
});

function openingGuide(app = guide()) {
  const { setup, root, document, crewForm: form, click } = app;
  setup.id = "setup";
  const ui = Object.fromEntries(
    ["#stops-summary", "#route-result", ".error", "#opening-delivery", "#places"].map((id) => [
      id,
      surface(),
    ]),
  );
  const delivery = ui["#opening-delivery"];
  delivery.dataset = { day: "" };
  let html = "",
    renders = 0;
  Object.defineProperty(delivery, "innerHTML", {
    get() {
      return html;
    },
    set(value) {
      html = value;
      delete setup.values.sameDay;
      renders++;
    },
  });
  const inspect = root.querySelector;
  setup.querySelector = (s) => ui[s] ?? null;
  root.querySelector = (s) => ui[s] ?? inspect(s);
  ui[".error"].closest = () => setup;
  const validity = { badInput: false };
  setup.elements.namedItem = (name) => ({
    validity,
    get value() {
      return setup.values[name];
    },
    set value(value) {
      setup.values[name] = value;
    },
  });
  const input = async (name, value) => {
    if (value === null) delete setup.values[name];
    else setup.values[name] = value;
    await root.send("input", { name, form: setup });
  };
  const save = async (values = {}) => {
    form.values = values;
    await document.send("submit", form);
  };
  const copy = async () => {
    await click("save");
    await click("plainCopy");
    await app.submit();
    assert.equal(app.files.length, 1);
    const bytes = new Uint8Array(await app.files[0].arrayBuffer());
    const second = guide();
    await second.select(app.files[0]);
    assert.match(second.dialog.innerHTML, /Open this move/);
    await second.submit();
    assert.equal(second.dialog.open, false, second.error.textContent);
    assert.doesNotMatch(second.root.innerHTML, /Your Seattle move\./);
    return parseBytes(bytes);
  };
  setup.values = {
    method: "rental",
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Seattle",
    toState: "WA",
    pickup: "",
  };
  return {
    ...app,
    day: "2028-02-29",
    ui,
    delivery,
    validity,
    input,
    save,
    copy,
    renders: () => renders,
  };
}

test("B147 · one tab rehearses all five moves and returns to the unfinished setup every time", async () => {
  const {
    root,
    input,
    dialog,
    click,
    window,
    files,
    printer,
    submit,
    document,
    setup,
    save,
    error,
  } = openingGuide();
  await input("fromCity", "Practice Hill");
  await input("pickup", "2148-02-29");
  await input("sameDay", "2148-02-29");
  const cases = [
    ["bids", "Spot a disputed offer", "movers", /In your plan · #1 · Estimate/],
    ["counts", "Find gaps in a quote", "movers", /Offer A · Fictional mover/],
    ["family", "Find missing chairs", "truck", /4 of 7 received/],
    ["delivery", "Check a delivery bill", "money", /Net paid after refunds/],
    ["quotes", "Compare quotes", "plan", /Reserve the freight elevator/],
  ];
  for (const [id, label, tab, expected] of cases) {
    assert.match(root.innerHTML, /data-act="example"/);
    await click("example");
    const menu = dialog.innerHTML;
    assert.equal((menu.match(/data-act="tryMove"/g) ?? []).length, 5);
    assert.match(menu, /Find a mover sticker.*B-003.*B-03/);
    const action = [
      ...menu.matchAll(
        /<button [^>]*data-act="tryMove"[^>]*data-id="([a-z]+)"[^>]*>([\s\S]*?)<\/button>/g,
      ),
    ].find(([, key]) => key === id);
    assert.ok(action?.[2].includes(label), label);
    await click("tryMove", id);
    assert.match(root.innerHTML, /Fictional example/);
    assert.match(root.innerHTML, new RegExp(`data-id="${tab}" aria-current="page"`));
    assert.match(root.innerHTML, expected);
    assert.doesNotMatch(root.innerHTML + dialog.innerHTML, /Practice Hill|2148-02-29|Feb 29, 2148/);
    assert.equal(await window.send("beforeunload"), true, "the original setup still needs saving");
    if (id === "bids") {
      assert.ok(dialog.open);
      assert.match(dialog.innerHTML, /disputed the offer or payee/);
      assert.match(dialog.innerHTML, /\$570\.00 lower/);
      assert.match(dialog.innerHTML, /\$80\.00–\$530\.00 higher/);
      const office = dialog.innerHTML.match(
        /data-act="bidSource" data-id="([^"]+)"[^>]*>(?:(?!<\/button>)[\s\S])*?Review offer #2/,
      );
      assert.ok(office);
      await click("bidSource", office[1]);
      assert.equal(dialog.open, false);
      assert.ok(root.innerHTML.includes(`id="offer-${office[1]}"`));
      assert.match(root.innerHTML, /Compare two offers/);
      await click("bidPair");
      assert.match(dialog.innerHTML, /Questions for B/);
      await click("bidQuestions", office[1]);
      assert.match(dialog.innerHTML, /Questions · B · #2/);
      assert.match(dialog.innerHTML, /\$4,280\.00/);
      assert.doesNotMatch(dialog.innerHTML, /Practice Hill|4,850\.00|disputed the offer/);
      await click("close");
      assert.match(dialog.innerHTML, /data-act="close"/);
      await click("close");
    }
    if (id === "counts") {
      assert.ok(dialog.open);
      assert.match(dialog.innerHTML, /What does \$850 cover/);
      for (const field of ["tryChairs", "tryBoxes", "tryLamp"])
        assert.ok(dialog.innerHTML.includes(`name="${field}"`));
      const start = root.innerHTML;
      const answers = { tryChairs: "4", tryBoxes: "18", tryLamp: "ask" };
      for (const [wrong, message] of [
        [{ tryChairs: "77" }, /Quantity column/],
        [{ tryBoxes: "78" }, /Quantity column/],
        [{ tryLamp: "none" }, /lamp count unclear/],
        [{ tryLamp: "one" }, /lamp count unclear/],
      ]) {
        await save({ ...answers, ...wrong });
        assert.ok(dialog.open);
        assert.match(error.textContent, message);
        assert.equal(root.innerHTML, start);
      }
      await save(answers);
      assert.equal(dialog.open, false, error.textContent);
      assert.match(root.innerHTML, /2 fewer on bid/);
      assert.match(root.innerHTML, /16 fewer on bid/);
      assert.match(root.innerHTML, /Still unchecked · 1 loose line/);
      assert.match(root.innerHTML, /\$850\.00/);
      const action = root.innerHTML.match(/data-act="correction" data-id="([^"]+)"/);
      assert.ok(action);
      await click("correction", action[1]);
      assert.match(dialog.innerHTML, /18 boxes[.] I expect 34/);
      assert.doesNotMatch(dialog.innerHTML, /Dining chairs|Practice Hill|Lamp/);
      await click("includeNames", action[1]);
      assert.match(dialog.innerHTML, /Dining chairs · 4 on your list, 6 expected/);
      assert.doesNotMatch(dialog.innerHTML, /Lamp|Rug|Practice Hill/);
      await click("close");
    }
    if (id === "family") assert.match(root.innerHTML, /1 unchecked, 2 missing, 1 damaged/);
    if (id === "delivery") {
      for (const figure of ["$200.00", "$2,400.00", "$34.50"])
        assert.ok(root.innerHTML.includes(figure));
      assert.match(root.innerHTML, /data-act="bill"/);
      await click("bill");
      assert.match(dialog.innerHTML, /Check a bill/);
      for (const key of ["bill", "credit", "requested"])
        assert.ok(dialog.innerHTML.includes(`name="${key}"`));
      await click("close");
    }
    if (id === "quotes") {
      assert.match(root.innerHTML, /Review dates/);
      assert.match(root.innerHTML, /id="dates"/);
    }
    assert.match(root.innerHTML, /data-act="reset"/);
    await click("reset");
    assert.match(dialog.innerHTML, /Exit example\?/);
    assert.match(dialog.innerHTML, /data-act="close"/);
    await click("close");
    assert.equal(dialog.open, false);
    assert.match(root.innerHTML, expected);
    await click("reset");
    await submit();
    assert.match(root.innerHTML, /Practice Hill/);
    assert.match(root.innerHTML, /name="sameDay"[^>]*checked/);
    assert.doesNotMatch(
      root.innerHTML,
      /Fictional example|Fictional Ferry|Example North Moving|freight elevator/,
    );
    assert.equal(dialog.innerHTML, "");
    assert.equal(files.length, 0);
    assert.equal(printer.innerHTML, "");
  }
  await document.send("submit", setup);
  assert.match(root.innerHTML, /Practice Hill/);
  assert.match(root.innerHTML, /Delivery Feb 29, 2148/);
  assert.doesNotMatch(
    root.innerHTML,
    /Fictional example|Fictional Ferry|Example North Moving|freight elevator/,
  );
});

test("shipped same-day control stays on its own day through city changes, shortcuts, trial and clear", async (t) => {
  fixtureIDs(t);
  const {
    root,
    click,
    document,
    dialog,
    setup,
    ui,
    input,
    delivery,
    day,
    renders,
    validity,
    crewForm,
  } = openingGuide();
  assert.match(root.innerHTML, /Pickup day/);
  assert.doesNotMatch(root.innerHTML, /name="sameDay"/);
  await input("pickup", day);
  const shown = delivery.innerHTML.match(/name="sameDay"[^>]*value="([^"]+)"/)?.[1];
  assert.equal(shown, day);
  assert.match(ui["#stops-summary"].textContent, /Delivery open/);
  await input("sameDay", shown);
  await input("toCity", "Tacoma");
  assert.equal(renders(), 1, "Keep the same focused checkbox");
  assert.match(ui["#stops-summary"].textContent, /Tacoma, WA · Feb 29, 2028 · Pickup and delivery/);
  await input("pickup", "2028-03-01");
  assert.equal(setup.values.sameDay, undefined);
  await input("pickup", day);
  assert.match(ui["#stops-summary"].textContent, /Delivery open/);
  await input("sameDay", day);
  validity.badInput = true;
  await input("pickup", "");
  assert.equal(delivery.innerHTML, "");
  await document.send("submit", setup);
  assert.match(ui[".error"].textContent, /calendar date/);
  await click("quickCharge");
  assert.match(dialog.innerHTML, /without the unfinished details/);
  assert.doesNotMatch(dialog.innerHTML, /Feb 29, 2028/);
  await click("close");
  validity.badInput = false;
  await input("pickup", day);
  await input("sameDay", day);
  for (const key of [
    "quickCharge",
    "quickRelease",
    "quickQuote",
    "quickPicks",
    "quickList",
    "crew",
  ]) {
    if (key === "crew") await click("crew", "start", "", crewForm);
    else await click(key);
    assert.ok(dialog.open, key);
    assert.match(dialog.innerHTML, /Feb 29, 2028 · Pickup and delivery/, key);
    await click("close");
    assert.equal(dialog.open, false);
    assert.equal(setup.values.sameDay, day);
  }
  await input("fromCity", "Ravenna");
  // The fictional family also uses leap day 2028.
  await input("pickup", "2148-02-29");
  await input("sameDay", "2148-02-29");
  await click("example");
  await click("tryMove", "family");
  assert.doesNotMatch(root.innerHTML, /Ravenna|2148/);
  await click("reset");
  await click("copyNext");
  assert.match(root.innerHTML, /Ravenna/);
  assert.match(root.innerHTML, /name="sameDay"[^>]*checked/);
  await document.send("submit", setup);
  assert.match(root.innerHTML, /Delivery Feb 29, 2148/);
  await click("reset");
  await click("copyNext");
  assert.match(root.innerHTML, /Your Seattle move/);
  assert.doesNotMatch(root.innerHTML, /Ravenna|sameDay|2148/);
});

test("shipped room starts resolve a pasted pair before inventory review and keep only the chosen dates", async () => {
  for (const firstStops of ["pair", "open"]) {
    const { setup, click, dialog, save, day, copy, error, crewForm } = openingGuide();
    setup.values = {
      ...setup.values,
      fromCity: "Seattle, WA to Portland, OR",
      toCity: "",
      toState: "",
      pickup: day,
      sameDay: day,
    };
    for (const flow of ["quickPicks", "quickList"]) {
      await click(flow);
      assert.match(dialog.innerHTML, /Portland, OR · Feb 29, 2028 · Pickup and delivery/);
      assert.doesNotMatch(dialog.innerHTML, /name="lines"|name="qty-/);
      await save({});
      assert.match(dialog.innerHTML, /name="firstStops"/);
      await save({ firstStops });
      assert.doesNotMatch(dialog.innerHTML, /name="firstStops"/);
      if (firstStops === "pair") assert.match(dialog.innerHTML, /Pickup and delivery/);
      else assert.doesNotMatch(dialog.innerHTML, /Pickup and delivery|Portland/);
      if (flow === "quickPicks") {
        assert.match(dialog.innerHTML, /name="qty-/);
        await click("close");
      }
    }
    await save({ lines: "Study:\nDesk lamp" });
    assert.match(dialog.innerHTML, /name="checkedList"/);
    assert.doesNotMatch(dialog.innerHTML, /name="firstStops"/);
    crewForm.values = { checkedList: "on" };
    await dialog.send("input", { form: crewForm, name: "checkedList", checked: true });
    await save(crewForm.values);
    assert.equal(dialog.open, false, error.textContent);
    const b = await copy();
    assert.equal(b.items[0].label, "Desk lamp");
    assert.equal(b.profile.toCity, firstStops === "pair" ? "Portland" : "");
    for (const key of ["pickupOn", "deliveryOn"])
      assert.equal(b.profile[key], firstStops === "pair" ? day : null);
  }
});

test("an incomplete date never blocks a truck report or turns a request into a payment in the shipped file", async () => {
  const { validity, click, save, dialog, copy, error, setup, day } = openingGuide();
  setup.values.pickup = day;
  setup.values.sameDay = day;
  validity.badInput = true;
  await click("quickCharge");
  const request = {
    kind: "extra_requested",
    amount: "591.27",
    reason: "Extra flight",
    time: "2028-02-29T10:11",
  };
  await save(request);
  assert.ok(dialog.open);
  await save({ ...request, firstStops: "open" });
  assert.equal(dialog.open, false, error.textContent);
  const b = await copy();
  assert.equal(b.profile.deliveryOn, null);
  assert.equal(b.profile.pickupOn, null);
  assert.deepEqual(
    b.entries.map((row) => [row.kind, row.amount.amountCents]),
    [["extra_requested", 59127]],
  );
});

function calendarGuide() {
  const app = openingGuide(),
    { crewForm: form, dialog } = app;
  const count = surface(),
    rows = surface(),
    submit = surface();
  const lookup = dialog.querySelector;
  dialog.querySelector = (s) =>
    ({ "#calendar-count": count, "#calendar-rows": rows, 'button[type="submit"]': submit })[s] ??
    lookup(s);
  const choose = async (checked) => {
    form.values = checked ? { earlier: "on" } : {};
    await dialog.send("input", { name: "earlier", form, checked });
  };
  return { ...app, count, rows, submitButton: submit, choose };
}
test("the shipped calendar modal has no download for open dates, or until a past-only plan is deliberately included", async () => {
  const empty = calendarGuide();
  await empty.document.send("submit", empty.setup);
  await empty.click("calendar");
  assert.match(empty.dialog.innerHTML, /No unfinished checks with dates/);
  assert.doesNotMatch(empty.dialog.innerHTML, /Download calendar/);
  await empty.save();
  assert.equal(empty.files.length, 0);
  await empty.click("close");
  const {
    root,
    setup,
    input,
    dialog,
    files,
    error,
    save,
    click,
    document,
    count,
    rows,
    submitButton,
    choose,
    window,
  } = calendarGuide();
  await input("pickup", "2001-02-03");
  await input("sameDay", "2001-02-03");
  await document.send("submit", setup);
  const original = root.innerHTML;
  const dirty = await window.send("beforeunload");
  await click("calendar");
  assert.match(dialog.innerHTML, /0 reminders in this file/);
  assert.match(dialog.innerHTML, /type="submit" disabled>Download calendar/);
  assert.match(dialog.innerHTML, /Include earlier dates/);
  assert.doesNotMatch(dialog.innerHTML, /Earlier dates<\/h3>/);
  await save({ earlier: "on" });
  assert.ok(dialog.open);
  assert.equal(files.length, 0);
  assert.match(error.textContent, /earlier dates/);
  await choose(true);
  assert.equal(submitButton.disabled, false);
  assert.match(rows.innerHTML, /Earlier dates/);
  assert.match(rows.innerHTML, /Check load at pickup/);
  for (const where of ["pickup", "delivery"]) {
    assert.ok(rows.innerHTML.includes(`Check curb space at ${where}`));
    assert.ok(rows.innerHTML.includes(`Check sign timing at ${where}`));
  }
  const reviewed = rows.innerHTML.match(/<li>/g).length;
  assert.ok(reviewed > 9);
  assert.ok(count.textContent.startsWith(`${reviewed} reminders in this file`));
  await choose(false);
  assert.equal(submitButton.disabled, true);
  assert.match(rows.innerHTML, /No upcoming dates/);
  await choose(true);
  await click("close");
  assert.equal(dialog.open, false);
  assert.equal(files.length, 0);
  await click("calendar");
  assert.match(dialog.innerHTML, /0 reminders in this file/);
  await choose(true);
  await save({ earlier: "on" });
  assert.equal(dialog.open, false, error.textContent);
  assert.equal(files.length, 1);
  assert.equal(files[0].name, "Homer-calendar.ics");
  const bytes = await files[0].text();
  assert.equal(bytes.match(/BEGIN:VEVENT/g).length, reviewed);
  assert.match(
    bytes,
    /DTSTART;VALUE=DATE:20010203\r\nDTEND;VALUE=DATE:20010204\r\nSUMMARY:Check delivery/,
  );
  assert.ok(!/Seattle, WA|LOCATION:|ATTENDEE:|VALARM/.test(bytes));
  assert.equal(root.innerHTML, original);
  assert.equal(await window.send("beforeunload"), dirty);
});
test("the inline script emits the dates of both future windows from a reopened copy", async () => {
  const { select, submit, files, click, dialog, save } = calendarGuide();
  const saved = JSON.parse(
    readFileSync(
      new URL("../../schemas/fixtures/SeattleGuide/example.json", import.meta.url),
      "utf8",
    ),
  );
  const b = saved.move;
  // This trip uses only the selected windows and has no independent date history.
  saved.worksheets.earlierDates = [];
  b.profile.pickupOn = null;
  b.profile.deliveryOn = null;
  b.done = [];
  const t = b.offers.find((o) => o.id === b.selected).terms;
  t.pickup = { earliestOn: "2148-02-27", latestOn: "2148-02-29", flexibility: "unknown" };
  t.delivery = { earliestOn: "2148-03-01", latestOn: "2148-03-03", flexibility: "unknown" };
  await select(new File([JSON.stringify(saved)], "practice.json"));
  await submit();
  await click("calendar");
  const html = dialog.innerHTML;
  assert.match(html, /Today and ahead/);
  assert.match(html, /Feb 27 – Feb 29, 2148/);
  assert.match(html, /Mar 1 – Mar 3, 2148/);
  assert.ok(!html.includes(t.vendor));
  await save();
  assert.equal(files.length, 1);
  const bytes = await files[0].text();
  assert.equal(bytes.match(/BEGIN:VEVENT/g).length, html.match(/<li>/g).length);
  assert.match(
    bytes,
    /DTSTART;VALUE=DATE:21480227\r\nDTEND;VALUE=DATE:21480301\r\nSUMMARY:Check load at pickup/,
  );
  assert.match(
    bytes,
    /DTSTART;VALUE=DATE:21480301\r\nDTEND;VALUE=DATE:21480304\r\nSUMMARY:Check delivery/,
  );
  assert.ok(!bytes.includes(t.vendor));
});

function arrivalGuide() {
  const app = openingGuide();
  const { crewForm: form, document, window, dialog, click } = app;
  const ui = {};
  for (const key of [
    "#arrival-truck",
    "#arrival-own",
    "#arrival-next",
    "#arrival-later",
    "#arrival-reply",
    "#arrival-nothing",
    '[data-act="arrivalReview"]',
  ])
    ui[key] = surface();
  const radio = { value: "pending" };
  form.querySelector = (s) => ui[s] ?? null;
  form.elements = { namedItem: (k) => (k === "office" ? radio : null) };
  const urgent = document.querySelector("#truck-help");
  const track = aidAdapter(urgent);
  const aid = (aid) => track.tap(aid);
  const answer = async (name, value) => {
    if (name === "office") radio.value = value;
    await dialog.send("input", { name, form, value, checked: name === "office" || value === true });
  };
  const details = {
    route: "interstate",
    vehicle: "rented",
    paperName: "Practice Pine",
    truckName: "Fictional Fir",
    paperUnit: "VX-97",
    truckUnit: "VX-9",
    paperRegistration: "USDOT 490013",
    truckRegistration: "HG-69532",
    newPayee: "on",
    pressure: "on",
    noCopy: "on",
  };
  return {
    ...app,
    form,
    aid,
    answer,
    ui,
    urgent,
    details,
    radio,
    turn: (action) => click(action, "", "", form),
    forget: (value) => {
      window.confirm = () => value;
    },
  };
}

test("shipped public arrival check in Spanish covers an unsaved draft and forgets all answers on exit", async () => {
  const {
    window,
    printer,
    dialog,
    setup,
    root,
    click,
    urgent,
    aid,
    form,
    turn,
    save,
    details,
    answer,
    ui,
    radio,
    files,
  } = arrivalGuide();
  setup.values.fromCity = "Practice city";
  const home = root.innerHTML;
  await click("contacts", "es");
  assert.match(urgent.innerHTML, /data-aid="truck"/);
  await aid("truck");
  assert.ok(!urgent.open && dialog.open);
  assert.equal(dialog.lang, "es");
  assert.match(dialog.innerHTML, /Verificar quién llegó/);
  assert.doesNotMatch(dialog.innerHTML, /Practice city|arrivalSave|arrivalReview/);
  form.values = { ...details, truckName: "</textarea><img src=x>" };
  await turn("arrivalLanguage");
  assert.equal(dialog.lang, "en");
  assert.match(dialog.innerHTML, /&lt;img src=x&gt;/);
  assert.doesNotMatch(dialog.innerHTML, /<img src=x>/);
  assert.match(dialog.innerHTML, /VX-97/);
  await turn("arrivalLanguage");
  await save(details);
  assert.match(dialog.innerHTML, /¿Enviaron a este equipo/);
  assert.match(dialog.innerHTML, /Did you send this crew/);
  assert.doesNotMatch(dialog.innerHTML, /VX-97|69532|Practice Pine|arrivalSave|arrivalReview/);
  await answer("office", "confirmed");
  assert.ok(ui["#arrival-reply"].innerHTML);
  await answer("independent", true);
  assert.equal(radio.value, "pending");
  await answer("office", "denied");
  await answer("office", "confirmed");
  await turn("arrivalLanguage");
  assert.match(dialog.innerHTML, /reported a denial earlier/);
  assert.match(dialog.innerHTML, /You reported an independent call/);
  await window.send("beforeprint");
  assert.doesNotMatch(
    printer.innerHTML,
    /VX-97|Practice city|Practice Pine|reported a denial|490013/,
  );
  await window.send("afterprint");
  const previous = dialog.innerHTML;
  await click("contacts", "en");
  assert.ok(urgent.open);
  assert.doesNotMatch(urgent.innerHTML, /data-aid="truck"|Practice Pine|arrivalReview/);
  await aid("truck");
  assert.ok(urgent.open);
  await aid("close");
  assert.equal(dialog.innerHTML, previous);
  await turn("arrivalReview");
  assert.equal(dialog.innerHTML, previous);
  await turn("arrivalBack");
  assert.match(dialog.innerHTML, /VX-97/);
  await window.send("pagehide");
  assert.equal(dialog.innerHTML, "");
  assert.equal(root.innerHTML, home);
  assert.equal(setup.values.fromCity, "Practice city");
  assert.equal(files.length, 0);
  await click("contacts");
  await aid("truck");
  assert.doesNotMatch(dialog.innerHTML, /VX-|490013|Practice Pine|denial earlier/);
});

test("shipped private comparison can keep exactly one optional note and reopen it in a locked copy", async () => {
  const a = arrivalGuide();
  const { root, dialog, click, files, answer, aid, save, turn, details, window, printer, error } =
    a;
  const specimen = new File(
    [readFileSync(new URL("../../schemas/fixtures/SeattleGuide/example.json", import.meta.url))],
    "practice.json",
  );
  await a.select(specimen);
  await a.submit();
  await click("nav", "truck");
  assert.match(root.innerHTML, /data-act="checkTruck"/);
  const before = root.innerHTML;
  await click("contacts");
  await aid("truck");
  assert.doesNotMatch(dialog.innerHTML, /Sample carrier|selected offer/);
  await save(details);
  assert.doesNotMatch(dialog.innerHTML, /arrivalReview/);
  await click("close");
  assert.equal(root.innerHTML, before);
  await click("checkTruck");
  assert.match(dialog.innerHTML, /Sample carrier/);
  assert.match(dialog.innerHTML, /Broker · arranges transport/);
  await save(details);
  assert.match(dialog.innerHTML, /selected offer/);
  await answer("independent", true);
  await answer("office", "denied");
  await turn("arrivalReview");
  assert.match(dialog.innerHTML, /Office denied details/);
  await turn("arrivalBack");
  await answer("office", "confirmed");
  await turn("arrivalReview");
  assert.match(dialog.innerHTML, /Office denied details/);
  assert.match(dialog.innerHTML, /called independently/);
  await click("close");
  assert.equal(root.innerHTML, before);
  await click("checkTruck");
  await save(details);
  await answer("independent", true);
  await answer("office", "confirmed");
  await turn("arrivalBack");
  await save({ ...details, truckName: details.paperName });
  assert.match(dialog.innerHTML, /A detail changed/);
  await turn("arrivalReview");
  assert.match(dialog.innerHTML, /Earlier concern remains/);
  assert.match(dialog.innerHTML, /I reported these earlier\. Carrier name differs\./);
  assert.match(dialog.innerHTML, /No independent confirmation/);
  assert.doesNotMatch(dialog.innerHTML, /Sample carrier|VX-|490013|Practice Pine|Fictional Fir/);
  await window.send("beforeprint");
  assert.doesNotMatch(
    printer.innerHTML,
    /Sample carrier|VX-|490013|Practice Pine|Truck check|Tacoma/,
  );
  await window.send("afterprint");
  await turn("arrivalLanguage");
  assert.match(dialog.innerHTML, /Informe personal/);
  await turn("arrivalLanguage");
  await turn("arrivalSave");
  assert.equal(dialog.open, false, error.textContent);
  await turn("arrivalSave");
  assert.match(root.innerHTML, /Payment or code pressure/);
  assert.equal(root.innerHTML.match(/Truck check\. My report only\./g)?.length, 1);
  assert.doesNotMatch(root.innerHTML, /VX-|490013|Practice Pine|Fictional Fir/);
  await click("save");
  await a.submit(password, password);
  assert.match(dialog.innerHTML, /Download protected copy/);
  await a.submit();
  assert.equal(files.length, 1);
  const second = guide();
  await second.select(files[0]);
  await second.submit(password);
  await second.submit();
  await second.click("nav", "truck");
  assert.match(second.root.innerHTML, /Truck check\. My report only\./);
  assert.doesNotMatch(second.root.innerHTML, /VX-|490013|Practice Pine|Fictional Fir/);
});

test("shipped check works without selected terms and keeps a household rental separate from a mover", async () => {
  const { click, turn, dialog, root, setup, save, document, answer, ui, details, forget, error } =
    arrivalGuide();
  await document.send("submit", setup);
  await click("nav", "truck");
  const before = root.innerHTML;
  await click("checkTruck");
  await save({ route: "washington", vehicle: "notSeen" });
  assert.match(dialog.innerHTML, /data-act="arrivalReview"[^>]+disabled/);
  await answer("office", "unreachable");
  assert.equal(ui['[data-act="arrivalReview"]'].disabled, false);
  await turn("arrivalBack");
  await answer("vehicle", "ownRental");
  assert.equal(ui["#arrival-truck"].hidden, true);
  await save({ ...details, vehicle: "ownRental" });
  assert.match(dialog.innerHTML, /Did you send these helpers/);
  assert.doesNotMatch(
    dialog.innerHTML,
    /Details differ|Different number types|Look up the carrier independently/,
  );
  forget(false);
  await turn("arrivalReset");
  assert.match(dialog.innerHTML, /send these helpers/);
  forget(true);
  await turn("arrivalReset");
  assert.match(dialog.innerHTML, /Which truck arrived/);
  assert.doesNotMatch(dialog.innerHTML, /VX-|490013|Practice Pine/);
  await save({ ...details, alreadyLoaded: "on" });
  assert.match(dialog.innerHTML, /What company has my things/);
  await turn("arrivalReview");
  await turn("arrivalBack");
  await dialog.send("cancel");
  assert.equal(dialog.open, false, error.textContent);
  assert.equal(root.innerHTML, before);
});

function rentalGuide() {
  const app = openingGuide();
  const { dialog, window, click, printer, document } = app;
  const advice = surface(),
    copy = surface(),
    prompt = surface();
  const find = dialog.querySelector;
  dialog.querySelector = (k) =>
    ({ "#visit-advice": advice, "#visit-copy": copy, "#visit-prompt": prompt })[k] ?? find(k);
  const turn = (id, key = "") => click("visit", id, key);
  const input = (name, value, checked = false) => dialog.send("input", { name, value, checked });
  const urgent = document.querySelector("#truck-help");
  const track = aidAdapter(urgent);
  let printed = "";
  window.print = () => {
    printed = printer.innerHTML;
  };
  return {
    ...app,
    advice,
    copy,
    prompt,
    turn,
    input,
    urgent,
    print: () => printed,
    respond: (v) => {
      window.confirm = () => v;
    },
    aid: (aid) => track.tap(aid),
  };
}

test("shipped Spanish rental check works with an unfinished setup, a rejected paste and a private print review", async () => {
  const {
    root,
    setup,
    dialog,
    click,
    turn,
    input,
    window,
    printer,
    print,
    respond,
    files,
    advice,
    prompt,
    error,
    urgent,
    aid,
    copy,
  } = rentalGuide();
  const original = root.innerHTML;
  assert.match(original, /Revisar una vivienda de alquiler/);
  setup.values.fromCity = "Practice town";
  await click("walkHome", "es");
  assert.equal(dialog.lang, "es");
  assert.doesNotMatch(dialog.innerHTML, /Practice town|firmas en línea|data-id="save"/);
  await turn("home", "leaving");
  assert.doesNotMatch(dialog.innerHTML, /684-5700/);
  await input("region", "seattle");
  await input("checklist", "lost");
  assert.match(advice.innerHTML, /gratis/);
  assert.match(advice.innerHTML, /684-5700/);
  await turn("room");
  await turn("review");
  assert.match(error.textContent, /al menos una zona/);
  await input("room", "bedroom");
  await input("number", "2");
  await turn("area", "floor");
  await turn("condition", "concern");
  assert.match(dialog.innerHTML, /¿Qué notaste y dónde\? \(opcional\)/);
  await input("concerns", "other", true);
  assert.match(prompt.textContent, /obligatorio/);
  await turn("keep");
  assert.match(error.textContent, /Describe el otro problema/);
  await input("concerns", "other", false);
  assert.match(prompt.textContent, /opcional/);
  await input("concerns", "mark", true);
  await input("concerns", "cleaning", true);
  await input("hasPhoto", "", true);
  await input("detail", "Código 12");
  await turn("keep");
  assert.match(error.textContent, /descripción breve/);
  assert.doesNotMatch(error.textContent, /12/);
  await input("detail", "Mancha gris bajo la ventana");
  respond(false);
  await turn("condition", "clear");
  await turn("back");
  await click("close");
  assert.ok(dialog.open);
  await turn("language");
  assert.match(dialog.innerHTML, /Mancha gris/);
  assert.match(dialog.innerHTML, /value="cleaning" name="concerns" checked/);
  assert.match(dialog.innerHTML, /name="hasPhoto" type="checkbox" checked/);
  const editing = dialog.innerHTML;
  await click("contacts", "en");
  assert.ok(urgent.open);
  assert.doesNotMatch(urgent.innerHTML, /Mancha gris|Practice town/);
  await aid("close");
  assert.equal(dialog.innerHTML, editing);
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /Mancha gris|Practice town|Bedroom 2/);
  await window.send("afterprint");
  await turn("keep");
  await turn("area", "windows");
  await turn("condition", "blocked");
  await turn("keep");
  await turn("review");
  assert.match(dialog.innerHTML, /Moving out · Bedroom 2/);
  assert.match(dialog.innerHTML, /Photo kept separately · Mancha gris/);
  assert.match(dialog.innerHTML, /Windows — Couldn’t check/);
  assert.doesNotMatch(dialog.innerHTML, /data-id="save"/);
  await turn("report");
  assert.doesNotMatch(dialog.innerHTML, /Mancha|684-5700|Practice town|Security deposit/);
  await turn("print");
  assert.match(print(), /Descriptions omitted/);
  assert.doesNotMatch(print(), /Mancha|Practice town|Seattle|data-act=/);
  await input("includeText", "", true);
  assert.match(copy.textContent, /Mancha gris/);
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /Mancha|Bedroom 2/);
  await window.send("afterprint");
  await turn("print");
  assert.match(print(), /Mancha gris/);
  assert.doesNotMatch(print(), /Practice town|Seattle|deposit|keys|684-5700|data-act=/);
  assert.equal(printer.innerHTML, "");
  await turn("back");
  await turn("report");
  assert.doesNotMatch(dialog.innerHTML, /Mancha/);
  await turn("print");
  assert.doesNotMatch(print(), /Mancha/);
  respond(true);
  await click("close");
  assert.equal(dialog.innerHTML, "");
  assert.equal(files.length, 0);
  assert.equal(setup.values.fromCity, "Practice town");
  assert.equal(root.innerHTML, original);
});

test("shipped guide saves two homes and a repeat beside an independent delivery issue, unlocks and removes one visit", async () => {
  const app = rentalGuide();
  const { turn, input, dialog, click, files, root } = app;
  const specimen = new File(
    [readFileSync(new URL("../../schemas/fixtures/SeattleGuide/example.json", import.meta.url))],
    "practice.json",
  );
  await app.select(specimen);
  await app.submit();
  assert.match(root.innerHTML, /Rental walkthrough/);
  await click("walkHome");
  await turn("home", "entering");
  await input("region", "washington");
  await input("checklist", "incomplete");
  await turn("room");
  await input("observedOn", "2026-12-24");
  await turn("area", "doors");
  await turn("condition", "clear");
  await turn("keep");
  await turn("review");
  await turn("save");
  await turn("save");
  assert.match(dialog.innerHTML, /Saved as a separate visit/);
  await turn("again");
  assert.match(dialog.innerHTML, /Check the previous answers/);
  await turn("room");
  assert.doesNotMatch(dialog.innerHTML, /2026-12-24|No visible issue/);
  await turn("area", "doors");
  await turn("condition", "concern");
  await input("concerns", "loose", true);
  await input("detail", "Latch loose at the top");
  await turn("keep");
  await turn("review");
  await turn("save");
  await turn("back");
  assert.match(dialog.innerHTML, /With concerns · 1/);
  assert.match(dialog.innerHTML, /With concerns · 0/);
  assert.doesNotMatch(dialog.innerHTML, /Latch loose/);
  await turn("home", "leaving");
  assert.doesNotMatch(dialog.innerHTML, /incomplete" selected|washington" selected/);
  await turn("room");
  await turn("area", "walls");
  await turn("condition", "blocked");
  await input("detail", "Boxes along the wall");
  await turn("keep");
  await turn("review");
  await turn("save");
  await click("close");
  assert.match(root.innerHTML, /Rental walkthrough \(3\)/);
  await click("save");
  assert.match(dialog.innerHTML, /private rental notes/);
  await app.submit(password, password);
  await app.submit();
  assert.equal(files.length, 1);
  const file = files[0];
  const locked = new Uint8Array(await file.arrayBuffer());
  assert.doesNotMatch(await file.text(), /Latch loose|Boxes along/);
  const b = await Locked.unlock(Locked.inspect(locked), password);
  assert.equal(b.walks.length, 3);
  assert.deepEqual(
    b.walks.map((k) => k.walk.home),
    ["entering", "entering", "leaving"],
  );
  assert.ok(b.conditions.length);
  const reopened = rentalGuide();
  await reopened.select(file);
  await reopened.submit(password);
  assert.match(reopened.dialog.innerHTML, /Rental walkthroughs \(3\)/);
  assert.match(reopened.dialog.innerHTML, /Latch loose/);
  assert.match(reopened.dialog.innerHTML, /Boxes along/);
  await reopened.submit();
  await reopened.click("walkHome");
  await reopened.turn("open", b.walks[1].id);
  assert.match(reopened.dialog.innerHTML, /Latch loose/);
  assert.doesNotMatch(reopened.dialog.innerHTML, /Boxes along/);
  reopened.respond(false);
  await reopened.turn("remove");
  assert.match(reopened.dialog.innerHTML, /Latch loose/);
  reopened.respond(true);
  await reopened.turn("remove");
  assert.match(reopened.dialog.innerHTML, /Visit removed/);
  assert.doesNotMatch(reopened.dialog.innerHTML, /With concerns · 1/);
  await reopened.click("close");
  await reopened.click("save");
  await reopened.submit(password, password);
  await reopened.submit();
  const end = await Locked.unlock(
    Locked.inspect(new Uint8Array(await reopened.files[0].arrayBuffer())),
    password,
  );
  assert.deepEqual(end.walks, [b.walks[0], b.walks[2]]);
  assert.deepEqual(end.conditions, b.conditions);
  assert.deepEqual(end.updates, b.updates);
  assert.deepEqual(end.journal, b.journal);
});

function householdCheck(app) {
  const { document, dialog, window, printer } = app;
  const count = surface(),
    date = { id: "co-calendar", value: "", focus() {} },
    hours = surface(),
    preview = surface();
  let printed = "",
    focused = false;
  preview.querySelector = () => surface();
  preview.hidden = true;
  const find = dialog.querySelector;
  dialog.querySelector = (name) =>
    ({ ".co-count": count, "#co-calendar": date, "#co-times": hours, ".co-preview": preview })[
      name
    ] ?? find(name);
  dialog.contains = (el) => el === date || el?.dataset?.act === "clean";
  const turn = async (id, extra = "") => {
    const trigger = {
      dataset: { act: "clean", id, extra },
      focus() {},
      setAttribute(key, value) {
        this[key] = value;
      },
    };
    assert.ok(await document.send("click", { closest: () => trigger }));
    return trigger;
  };
  const begin = async (lang) => {
    const entry = {
      dataset: { act: "cleanStart", id: lang },
      isConnected: true,
      focus() {
        focused = true;
      },
    };
    assert.ok(await document.send("click", { closest: () => entry }));
    assert.ok(focused);
    focused = false;
  };
  window.print = () => {
    printed = printer.innerHTML;
  };
  return {
    ...app,
    count,
    date,
    hours,
    preview,
    begin,
    turn,
    focused: () => focused,
    print: () => printed,
  };
}

test("the bundled cleanout check stays outside setup, restored move files, print jobs and unsaved changes", async () => {
  const {
    begin,
    turn,
    select,
    submit,
    window,
    dialog,
    root,
    files,
    printer,
    count,
    date,
    hours,
    preview,
    print,
    click,
    focused,
  } = householdCheck(guide());
  const first = root.innerHTML;
  assert.match(first, /Paint, batteries and more/);
  assert.match(first, /Pintura, pilas y más/);
  await begin("es");
  assert.match(dialog.innerHTML, /¿Dónde lo llevo/);
  assert.equal(dialog.lang, "es");
  assert.equal((await turn("toggle", "vehicle"))["aria-pressed"], "true");
  await turn("review");
  assert.doesNotMatch(dialog.innerHTML, /id="co-calendar"/);
  await dialog.send("cancel");
  assert.ok(focused());
  assert.equal(root.innerHTML, first);
  assert.equal(dialog.innerHTML, "");
  await select(known);
  await submit(password);
  await submit();
  const original = root.innerHTML;
  assert.match(original, /Tacoma/);
  const ship = async () => {
    await click("save");
    await click("plainCopy");
    await submit();
    await click("close");
    return parseBytes(new Uint8Array(await files.at(-1).arrayBuffer()));
  };
  const before = await ship();
  await select(known);
  await submit(password);
  await submit();
  assert.equal(await window.send("beforeunload"), false);
  await begin("es");
  assert.doesNotMatch(dialog.innerHTML, /Tacoma|aria-pressed="true"/);
  await turn("toggle", "latex");
  await turn("toggle", "oil");
  await turn("toggle", "meds");
  assert.equal(count.textContent, "Selección · 3");
  await turn("review");
  await turn("language");
  assert.equal(dialog.lang, "en");
  assert.match(dialog.innerHTML, /Oil-based paint/);
  assert.doesNotMatch(dialog.innerHTML, /Tacoma/);
  date.value = "";
  await dialog.send("input", date);
  assert.doesNotMatch(hours.innerHTML, /35101/);
  await dialog.send("change", date);
  await turn("preview");
  assert.ok(!preview.hidden);
  assert.equal(print(), "");
  await turn("print");
  assert.match(print(), /855-724-6809/);
  assert.doesNotMatch(print(), /password|Practice only|Tacoma|35101/);
  assert.equal(printer.innerHTML, "");
  await window.send("beforeprint");
  assert.match(printer.innerHTML, /Oil-based paint/);
  assert.doesNotMatch(printer.innerHTML, /Tacoma|password|Practice only/);
  await window.send("afterprint");
  assert.equal(printer.innerHTML, "");
  await turn("edit");
  assert.equal(dialog.innerHTML.match(/aria-pressed="true"/g).length, 3);
  await turn("toggle", "latex");
  await turn("review");
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /855-724-6809/);
  await window.send("pagehide");
  assert.ok(!dialog.open);
  assert.equal(dialog.innerHTML, "");
  assert.equal(printer.innerHTML, "");
  assert.equal(root.innerHTML, original);
  assert.equal(files.length, 1);
  assert.equal(await window.send("beforeunload"), false);
  const after = await ship();
  assert.deepEqual(after, before);
  assert.doesNotMatch(JSON.stringify(after), /meds|855-724-6809|co-calendar|cleanout/);
});

test("the embedded check doesn't change a partially typed move or its existing leave warning", async () => {
  const { setup, begin, turn, window, dialog, root } = householdCheck(openingGuide());
  const first = root.innerHTML;
  setup.values.fromCity = "Practice town";
  const fields = { ...setup.values };
  assert.equal(await window.send("beforeunload"), true);
  await begin("en");
  await turn("toggle", "unclear");
  await turn("review");
  await turn("language");
  assert.match(dialog.innerHTML, /Llama antes de mover esto/);
  assert.doesNotMatch(dialog.innerHTML, /Practice town/);
  await dialog.send("cancel");
  assert.equal(await window.send("beforeunload"), true);
  assert.deepEqual(setup.values, fields);
  assert.equal(root.innerHTML, first);
});

test("a bilingual packing check uses tag numbers, returns from the local directory, and never prints the chosen line", async () => {
  const { click, root, dialog, window, select, submit, files, printer } = guide();
  const book = blank();
  for (const [i, label] of [
    "Spare cells from SAMPLE drawer",
    "Gasolina and medicine",
    "Dog bed",
    "Pintura al aceite",
    "Cash for a prop",
  ].entries()) {
    book.items.push(
      make({
        number: 11 + i,
        label,
        room: "SAMPLE room",
        type: i === 0 ? "box" : "item",
        disposition: i === 4 ? "donate" : "move",
        packed: false,
        fragile: false,
      }),
    );
  }
  const cargo = serialize(book);
  const original = new File([cargo], "practice.json");
  dialog.contains = (el) => ["packLanguage", "cleanStart", "packPrint"].includes(el.dataset?.act);
  await click("packReview", "es");
  assert.equal(dialog.lang, "es");
  assert.match(dialog.innerHTML, /Revisa antes de empacar/);
  assert.doesNotMatch(dialog.innerHTML, /No hay recordatorios|Caja 11/);
  await click("packLanguage");
  assert.match(dialog.innerHTML, /What do you want to check/);
  await window.send("beforeprint");
  const general = printer.innerHTML;
  assert.match(general, /A general guide for any inventory/);
  await window.send("afterprint");
  let printed = "";
  window.print = () => {
    printed = printer.innerHTML;
  };
  await click("packPrint");
  assert.equal(printed, general);
  assert.equal(printer.innerHTML, "");
  await click("close");
  await select(original);
  await submit();
  await click("nav", "items");
  assert.match(root.innerHTML, /3 lines need review/);
  assert.equal(root.innerHTML.match(/class="link pack-row"/g)?.length, 3);
  const atOpen = root.innerHTML;
  await click("packReview", "en", book.items[0].id);
  assert.match(dialog.innerHTML, /Review this piece · Box 11/);
  assert.doesNotMatch(
    dialog.innerHTML,
    /Item 12|Artículo 14|SAMPLE|Pintura al aceite|Spare cells|Cash for a prop/,
  );
  await window.send("beforeprint");
  assert.equal(printer.innerHTML, general);
  await window.send("afterprint");
  printed = "";
  await click("packPrint");
  assert.equal(printed, general);
  assert.equal(printer.innerHTML, "");
  await click("packLanguage");
  assert.equal(dialog.lang, "es");
  assert.match(dialog.innerHTML, /Caja 11/);
  assert.doesNotMatch(dialog.innerHTML, /Artículo 14|SAMPLE/);
  await click("cleanStart", "es");
  assert.match(dialog.innerHTML, /¿Dónde lo llevo/);
  assert.match(dialog.innerHTML, /Volver/);
  assert.doesNotMatch(dialog.innerHTML, /Caja 11|SAMPLE|aria-pressed="true"/);
  await dialog.send("cancel");
  assert.equal(dialog.lang, "es");
  assert.match(dialog.innerHTML, /Caja 11/);
  await click("close");
  assert.equal(root.innerHTML, atOpen);
  assert.equal(await window.send("beforeunload"), false);
  await click("packReview", "es");
  assert.match(dialog.innerHTML, /Filas para revisar · 3/);
  for (const tag of ["Caja 11", "Artículo 12", "Artículo 14"])
    assert.ok(dialog.innerHTML.includes(tag));
  assert.doesNotMatch(dialog.innerHTML, /Artículo 13|Artículo 15|SAMPLE/);
  await click("cleanStart", "es");
  await window.send("pagehide");
  assert.equal(dialog.open, false);
  assert.equal(dialog.innerHTML, "");
  assert.equal(root.innerHTML, atOpen);
  assert.equal(files.length, 0);
  assert.equal(await window.send("beforeunload"), false);
  await click("save");
  await click("plainCopy");
  await submit();
  assert.equal(files.length, 1);
  const reopened = parseBytes(new Uint8Array(await files[0].arrayBuffer()));
  assert.deepEqual(reopened.items, book.items);
  assert.equal(serialize(reopened), cargo);
});

test("the shipped helper checklist uses only selected public rows for Safari print, buttons and a message", async () => {
  const { click, root, dialog, ctx, window, printer, files, submit, select } = guide({
    crypto: null,
  });
  const b = blank();
  for (const [i, label] of [
    "Glass cups",
    "Oak table",
    "Ink bottle",
    "Purple chair",
    "Pasaporte",
  ].entries()) {
    b.items.push(
      make({
        type: i === 0 ? "box" : "item",
        number: i + 1,
        room: i < 3 ? "Tangerine" : "Lavender",
        label,
        fragile: i === 0,
        packed: false,
        disposition: i === 2 ? "discard" : "move",
      }),
    );
  }
  const original = serialize(b);
  const mock = new File([original], "home.json");
  await select(mock);
  await submit();
  await click("nav", "items");
  assert.match(root.innerHTML, /Make a helper checklist/);
  const under = root.innerHTML;
  assert.match(under, /Glass cups/);
  root.contains = (el) => el.dataset?.act === "briefing";
  dialog.contains = (el) =>
    ["briefCopy", "briefEdit", "briefLanguage", "briefPreview", "briefPrint"].includes(
      el.dataset?.act,
    ) || !!el.dataset?.helper;
  const result = surface(),
    fallback = surface();
  let copied = "",
    printed = "";
  const query = dialog.querySelector;
  dialog.querySelector = (name) =>
    ({ "#helper-result": result, "#helper-text": fallback })[name] ?? query(name);
  window.print = () => {
    printed = printer.innerHTML;
  };
  ctx.navigator = {
    clipboard: {
      async writeText(text) {
        copied = text;
      },
    },
  };
  await click("briefing");
  assert.match(dialog.innerHTML, /Private selection/);
  assert.match(dialog.innerHTML, /Glass cups/);
  await window.send("beforeprint");
  const minimal = printer.innerHTML;
  assert.match(minimal, /Box 01/);
  assert.match(minimal, /1 · R0|· R01/);
  assert.doesNotMatch(
    minimal,
    /Glass|table|Ink|chair|Tangerine|Lavender|Pasaporte|Item 03|Item 05|file:|@/,
  );
  await window.send("afterprint");
  assert.equal(printer.innerHTML, "");
  await click("briefPrint");
  assert.equal(printed, "");
  await click("briefCopy");
  assert.equal(copied, "");
  const change = async (key, on) => {
    const field = { type: "checkbox", dataset: { helper: String(key) }, checked: on };
    await dialog.send("change", field);
  };
  await change(4, false);
  await change("names", true);
  await click("briefLanguage");
  assert.equal(dialog.lang, "es");
  assert.match(dialog.innerHTML, /1 pieza suelta · 1 caja/);
  await click("briefPreview");
  assert.match(dialog.innerHTML, /Revisar la lista/);
  await window.send("beforeprint");
  const approved = printer.innerHTML;
  assert.ok(dialog.innerHTML.includes(approved));
  assert.match(approved, /Oak table/);
  assert.match(approved, /Frágil/);
  assert.match(approved, /Lista parcial/);
  assert.doesNotMatch(
    approved,
    /Purple|Glass|Tangerine|Lavender|Pasaporte|private|underlying|button|textarea|Pieza 0[345]/i,
  );
  await window.send("afterprint");
  await click("briefPrint");
  assert.equal(approved, printed);
  assert.equal(printer.innerHTML, "");
  await click("briefCopy");
  assert.match(copied, /Caja 01 × 1 · R01 · Frágil/);
  assert.match(copied, /Pieza 02 × 1 · R01 · Oak table/);
  assert.match(result.textContent, /Lista copiada/);
  assert.doesNotMatch(copied, /Purple|Glass|Tangerine|Lavender|Pasaporte|Pieza 0[345]|file:|<|>/);
  await click("briefEdit");
  await click("briefLanguage");
  await dialog.send("cancel");
  assert.equal(root.innerHTML, under);
  assert.equal(dialog.innerHTML, "");
  await click("briefing");
  await window.send("beforeprint");
  assert.equal(printer.innerHTML, minimal);
  await window.send("afterprint");
  await window.send("pagehide");
  assert.equal(dialog.innerHTML, "");
  assert.equal(printer.innerHTML, "");
  assert.equal(root.innerHTML, under);
  assert.equal(files.length, 0);
  assert.equal(await window.send("beforeunload"), false);
  await click("save");
  await click("plainCopy");
  await submit();
  assert.equal(files.length, 1);
  assert.equal(serialize(parseBytes(new Uint8Array(await files[0].arrayBuffer()))), original);
});

function claimGuide(app) {
  const { window, ctx, dialog, root, click, printer, error } = app;
  root.contains = (el) => el.dataset?.act === "claim";
  const fields = {};
  const get = (name) =>
    (fields[name] ??= Object.assign(surface(), {
      name,
      dataset: {},
      setAttribute(key, value) {
        this[key] = value;
      },
      closest() {
        return { after() {} };
      },
      scrollHeight: 100,
      clientHeight: 70,
      scrollTop: 0,
    }));
  let printed = "",
    copied = "",
    confirmed = "",
    allow = false;
  const last = dialog.querySelector;
  dialog.querySelector = (q) => {
    if (q === "[aria-invalid=true]") return null;
    if (q.startsWith("#cl-") || q === ".sheet-body") return get(q);
    if (q.startsWith("#f-")) return get(q.slice(3));
    const name = q.match(/^\[name="(\w+)"\]$/u)?.[1];
    return name ? get(name) : last(q);
  };
  dialog.contains = (el) =>
    dialog.open && (el.dataset?.act === "claimStep" || Object.values(fields).includes(el));
  ctx.navigator = {
    clipboard: {
      async writeText(text) {
        copied = text;
      },
    },
  };
  window.print = () => {
    printed = printer.innerHTML;
  };
  window.confirm = (message) => {
    confirmed = message;
    return allow;
  };
  const check = () => {
    assert.ok(!error.textContent, error.textContent);
  };
  const act = async (key, id = "") => {
    await click("claimStep", key, id);
    check();
  };
  const fill = async (values) => {
    for (const [name, value] of Object.entries(values)) {
      const el = get(name);
      if (typeof value === "boolean") {
        el.checked = value;
        el.type = "checkbox";
      } else {
        el.value = value;
        el.type = name === "date" ? "date" : "text";
      }
      await dialog.send("input", el);
      await dialog.send("change", el);
      check();
    }
  };
  const preview = () => {
    const text = dialog.innerHTML.match(/<pre id="cl-letter"[^>]*>([\s\S]*?)<\/pre>/u)?.[1];
    assert.ok(text, dialog.innerHTML.slice(0, 100));
    get("#cl-letter").textContent = text;
    for (const k of ["intent", "privateCopy", "carrierCheck"]) get(k).checked = false;
    return text;
  };
  const print = async () => {
    await window.send("beforeprint");
    const ink = printer.innerHTML;
    await window.send("afterprint");
    assert.equal(printer.innerHTML, "");
    return ink;
  };
  return {
    ...app,
    act,
    fill,
    get,
    preview,
    print,
    permit: (v) => {
      allow = v;
    },
    got: () => ({ printed, copied, confirmed }),
    report: () => get("#cl-error").textContent,
  };
}
const lossCase = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/loss-letter.json", import.meta.url)),
);
test("the shipped letter works before setup, discloses only approved text, and discards on exit", async () => {
  const {
    root,
    dialog,
    act,
    fill,
    get,
    window,
    files,
    click,
    printer,
    preview,
    report,
    got,
    print,
    permit,
  } = claimGuide(guide());
  const original = root.innerHTML;
  assert.match(original, /Preparar un reclamo/);
  await click("claim", "es");
  assert.equal(dialog.lang, "es");
  assert.equal(await window.send("beforeunload"), false);
  assert.match(await print(), /Borrador privado/u);
  await act("proceed");
  assert.match(report(), /Elige|Selecciona/);
  await fill({ service: "interstate" });
  assert.match(get("#cl-route").innerHTML, /49 CFR 370\.3/);
  assert.doesNotMatch(get("#cl-route").innerHTML, /UTC/);
  await fill({ service: "selfMove" });
  assert.doesNotMatch(get("#cl-route").innerHTML, /FMCSA|UTC|meses/);
  await fill({ service: "washington" });
  assert.match(get("#cl-route").innerHTML, /480-15-800/);
  await act("proceed");
  await fill({ ...lossCase.header, reference: "12 Example Street" });
  await act("proceed");
  assert.ok(report() && !report().includes("Example Street"));
  assert.equal(get("reference")["aria-invalid"], "true");
  await fill({ reference: lossCase.header.reference });
  await act("proceed");
  await act("proceed");
  assert.ok(report());
  assert.equal(await window.send("beforeunload"), true);
  for (const [i, row] of lossCase.rows.entries()) {
    await act("manual");
    const field = get("missing");
    let selected = 0;
    field.select = () => {
      selected++;
    };
    field.value = "0";
    await dialog.send("focusin", field);
    assert.equal(selected, 1);
    field.value = "12";
    await dialog.send("focusin", field);
    assert.equal(selected, 1);
    await fill(row);
    if (i === 0) {
      const unsafe = { getData: () => "7\n19" };
      assert.equal(await dialog.send("paste", get("money"), { clipboardData: unsafe }), true);
      assert.equal(await dialog.send("drop", get("money"), { dataTransfer: unsafe }), true);
      assert.equal(
        await dialog.send("paste", get("money"), { clipboardData: { getData: () => "42.13" } }),
        false,
      );
      await fill({ money: "0.003" });
      await act("save");
      assert.ok(report());
      assert.equal(get("piece").value, row.piece);
      await act("language");
      assert.match(dialog.innerHTML, /value="0.003"/);
      await fill({ money: row.money });
    }
    await act("save");
  }
  assert.match(dialog.innerHTML, /\$142\.17 USD/);
  await act("proceed");
  assert.equal(preview(), lossCase.expected.en);
  assert.match(dialog.innerHTML, /id="cl-copy"[^>]*disabled/u);
  assert.match(await print(), /Private worksheet/);
  await fill({ intent: true });
  assert.equal(get("#cl-print").disabled, true);
  await act("copy");
  assert.equal(got().copied, "");
  await fill({ privateCopy: true });
  assert.equal(get("#cl-copy").disabled, false);
  get("#cl-letter").textContent += "Modified.";
  await act("print");
  assert.equal(got().printed, "");
  assert.doesNotMatch(await print(), /Fictional|Rosa|BOL|Modified/u);
  preview();
  await act("language");
  assert.equal(preview(), lossCase.expected.es);
  assert.match(await print(), /Borrador privado/u);
  await fill({ intent: true, privateCopy: true });
  await act("copy");
  assert.equal(got().copied, lossCase.expected.es);
  assert.match(get("#cl-status").textContent, /portapapeles/);
  await act("print");
  const ink = got().printed;
  assert.equal(printer.innerHTML, "");
  assert.equal(ink, await print());
  assert.match(ink, /Rosa Muñoz/);
  assert.match(ink, /\$142\.17 USD/);
  assert.doesNotMatch(ink, /privateCopy|cl-status|input|textarea|<button|\.gov|Guía/u);
  await dialog.send("cancel");
  assert.ok(dialog.open);
  assert.match(got().confirmed, /borrador/);
  permit(true);
  await click("close");
  assert.equal(dialog.open, false);
  assert.equal(dialog.innerHTML, "");
  assert.equal(await window.send("beforeunload"), false);
  assert.equal(root.innerHTML, original);
  assert.equal(files.length, 0);
  await click("claim", "en");
  await fill({ service: "other" });
  await act("proceed");
  assert.doesNotMatch(dialog.innerHTML, /Fictional North|Muñoz|Chipped/);
  await fill({ from: "This stays here" });
  await window.send("pagehide");
  assert.equal(dialog.open, false);
  assert.equal(dialog.innerHTML, "");
  assert.doesNotMatch(await print(), /This stays here|Muñoz/);
});

test("the shipped claim separates the report, edits, an extra charge and the selected copy", async () => {
  const {
    dialog,
    root,
    click,
    act,
    fill,
    preview,
    get,
    permit,
    got,
    report,
    print,
    files,
    ctx,
    document,
    submit,
  } = claimGuide(guide());
  await click("tryMove", "family");
  await click("nav", "issues");
  const before = root.innerHTML;
  const issue = before.match(/data-act="claim" data-id="en" data-extra="([^"]+)"/u)?.[1];
  assert.ok(issue);
  assert.match(before, /Review draft/);
  assert.match(before, /Prepare a loss or damage claim/);
  await click("claim", "en", issue);
  await fill({ service: "washington" });
  await act("proceed");
  assert.doesNotMatch(dialog.innerHTML, /value="Fictional North Transport"/);
  await fill(lossCase.header);
  await act("proceed");
  assert.match(dialog.innerHTML, /Dining chairs/u);
  assert.doesNotMatch(dialog.innerHTML, /235\.99|384\.33|Total requested|Unchecked/);
  await act("source", issue);
  assert.match(dialog.innerHTML, /Missing · <strong>2/);
  assert.match(dialog.innerHTML, /Received damaged · <strong>1/);
  assert.doesNotMatch(dialog.innerHTML, /name="damaged"|name="missing"|value="384\.33"/);
  await act("sourceName");
  await act("sourceAmount");
  await act("save");
  assert.match(report(), /details/);
  await fill({ detail: "One chipped chair" });
  await act("save");
  assert.match(dialog.innerHTML, /384\.33 USD/);
  await act("row", "1");
  await fill({ money: "804.77" });
  await act("stop");
  assert.match(got().confirmed, /Discard/);
  permit(true);
  await act("stop");
  assert.match(dialog.innerHTML, /384\.33 USD/);
  await act("remove", "1");
  assert.doesNotMatch(dialog.innerHTML, /384\.33 USD|edit this line/iu);
  await act("source", issue);
  await fill({
    piece: "Chairs with oak legs",
    detail: "Broken spindle on one chair",
    money: "222.03",
  });
  await act("save");
  await act("proceed");
  const text = preview();
  assert.match(text, /Practice only/);
  assert.match(text, /222\.03 USD/);
  assert.doesNotMatch(text, /Chipped|Dining chairs|384\.33|235\.99|804\.77|Seattle/iu);
  assert.match(dialog.innerHTML, /Check the carrier names/);
  assert.match(
    dialog.innerHTML,
    /Carrier listed on the report · <strong><bdi>Example North Moving/,
  );
  await fill({ intent: true, privateCopy: true });
  assert.equal(get("#cl-copy").disabled, true);
  assert.doesNotMatch(await print(), /Fictional North Transport/);
  await fill({ carrierCheck: true });
  assert.equal(get("#cl-copy").disabled, false);
  ctx.navigator = {};
  await act("copy");
  assert.match(get("#cl-status").textContent, /select the reviewed text/iu);
  assert.equal(got().copied, "");
  const approved = await print();
  assert.match(approved, /Broken spindle on one chair/);
  assert.doesNotMatch(
    approved,
    /384\.33|235\.99|804\.77|Dining chairs|Example North Moving|Check the carrier/,
  );
  const late = Promise.withResolvers();
  let requested = "";
  ctx.navigator = {
    clipboard: {
      writeText(s) {
        requested = s;
        return late.promise;
      },
    },
  };
  await act("copy");
  assert.equal(requested, text);
  await fill({ privateCopy: false });
  late.resolve();
  await Promise.resolve();
  assert.equal(get("#cl-status").textContent, "");
  assert.doesNotMatch(await print(), /Chairs|Rosa|222\.03/);
  await document.send("submit", { id: "modal" });
  assert.equal(root.innerHTML, before);
  assert.ok(dialog.open);
  await click("close");
  assert.equal(dialog.open, false);
  assert.equal(files.length, 0);
  assert.equal(root.innerHTML, before);
  await click("save");
  await click("plainCopy");
  await submit();
  assert.equal(files.length, 1);
  const restored = parseBytes(new Uint8Array(await files[0].arrayBuffer()));
  const raw = serialize(restored);
  assert.match(raw, /38433/);
  assert.doesNotMatch(raw, /22203|spindle|Muñoz|Oak legs|80477|Chipped/iu);
  assert.equal(restored.updates[0].state, "open");
});

// Exercise the actual shipped script. Focus and line wrapping still require
// a browser rehearsal. These surfaces only model the relevant DOM events.
function weightGuide() {
  const app = guide(),
    { ctx, document, window, dialog, root, click, printer, error } = app;
  const original = dialog.querySelector;
  const fields = new Map();
  const field = (name) => {
    if (!fields.has(name))
      fields.set(
        name,
        Object.assign(surface(), {
          name,
          value: "",
          checked: false,
          dataset: {},
          scrollHeight: 125,
          clientHeight: 55,
          scrollTop: 0,
          setAttribute(k, v) {
            this[k] = v;
          },
          closest() {
            return { after() {} };
          },
        }),
      );
    return fields.get(name);
  };
  root.contains = (el) => el?.dataset?.act === "weight";
  dialog.contains = (el) =>
    dialog.open && (el.dataset?.act === "weightStep" || fields.has(el.name));
  dialog.querySelector = (q) => {
    if (q === "[aria-invalid=true]") return null;
    if (q === ".sheet-body" || q.startsWith("#wt-")) return field(q);
    if (q.startsWith("#f-")) return field(q.slice(3));
    const name = q.match(/^\[name="(\w+)"\]$/u)?.[1];
    if (name) return dialog.innerHTML.includes(`name="${name}"`) ? field(name) : null;
    return original(q);
  };
  const draw = () => {
    fields.clear();
    for (const [tag, k] of dialog.innerHTML.matchAll(/<input [^>]*name="(\w+)"[^>]*>/gu)) {
      if (tag.includes('type="radio"')) continue;
      const el = field(k);
      el.value = tag.match(/value="([^"]*)"/u)?.[1] ?? "";
      el.checked = tag.includes("checked");
    }
    const text = dialog.innerHTML.match(/<pre id="wt-preview"[^>]*>([\s\S]*?)<\/pre>/u)?.[1];
    if (text) field("#wt-preview").textContent = text;
  };
  // A real mount replaces controls before field focus and translated errors.
  let markup = dialog.innerHTML;
  Object.defineProperty(dialog, "innerHTML", {
    get: () => markup,
    set: (next) => {
      markup = next;
      draw();
    },
  });
  let asked = "",
    allow = false,
    copied = "",
    printed = "";
  window.confirm = (prompt) => {
    asked = prompt;
    return allow;
  };
  ctx.navigator = {
    clipboard: {
      async writeText(text) {
        copied = text;
      },
    },
  };
  window.print = () => {
    printed = printer.innerHTML;
  };
  const action = async (act, id = "", extra = "") => {
    await click(act, id, extra);
    assert.ok(!error.textContent, error.textContent);
  };
  const fill = async (value) => {
    for (const [k, v] of Object.entries(value)) {
      const el = field(k);
      if (typeof v === "boolean") {
        el.checked = v;
        el.type = "checkbox";
      } else if (["trip", "method", "moment"].includes(k)) {
        el.value = v;
        el.checked = true;
        el.type = "radio";
      } else {
        el.value = v;
        el.type = "text";
      }
      await dialog.send("input", el);
      await dialog.send("change", el);
      assert.ok(!error.textContent, error.textContent);
    }
  };
  const ink = async () => {
    await window.send("beforeprint");
    const text = printer.innerHTML;
    await window.send("afterprint");
    assert.equal(printer.innerHTML, "");
    return text;
  };
  return {
    ...app,
    field,
    ink,
    fill,
    draw,
    step: (key, extra) => action("weightStep", key, extra),
    open: (lang, id) => action("weight", lang, id),
    preview: () => field("#wt-preview").textContent,
    got: () => ({ asked, printed, copied }),
    permit: (flag) => {
      allow = flag;
    },
    async hide() {
      document.hidden = true;
      await document.send("visibilitychange");
      document.hidden = false;
      draw();
    },
  };
}
test("weight help from the shipped opening, exact request and review before every handoff", async () => {
  const { root, dialog, open, step, fill, field, ink, preview, got, hide, window } = weightGuide();
  assert.match(root.innerHTML, /Revisar un comprobante de peso/);
  const before = root.innerHTML;
  await open("en");
  assert.match(dialog.innerHTML, /Ask before unloading/);
  assert.doesNotMatch(dialog.innerHTML, /name="gross"|I request a reweigh/);
  await fill({ trip: "us" });
  assert.match(field("#wt-route").innerHTML, /Charges can go up or down/);
  await fill({ method: "origin", moment: "pending" });
  assert.doesNotMatch(field("#wt-say").innerHTML, /I request a reweigh/);
  await fill({ moment: "disclosed" });
  assert.match(field("#wt-say").innerHTML, /I request a reweigh/);
  await step("ask");
  assert.match(preview(), /^I request a reweigh/u);
  assert.match(dialog.innerHTML, /unloading has not started and I want a reweigh/u);
  await step("copy");
  assert.equal(got().copied, "");
  assert.match(await ink(), /check is private/);
  await fill({ approve: true });
  await step("copy");
  assert.equal(got().copied, preview());
  const intended = preview();
  assert.ok((await ink()).includes(intended));
  field("#wt-preview").textContent = "Different words";
  assert.match(await ink(), /check is private/);
  field("#wt-preview").textContent = intended;
  await step("print");
  assert.ok(got().printed.includes(intended));
  await step("language");
  assert.match(preview(), /Solicito otro pesaje/);
  assert.match(await ink(), /privada/);
  await fill({ approve: true });
  await hide();
  assert.match(await ink(), /privada/);
  await step("back");
  await fill({ trip: "wa", moment: "before" });
  assert.match(field("#wt-say").innerHTML, /no autoriza/);
  await step("ask");
  assert.match(preview(), /cuánto costaría/);
  await window.send("pagehide");
  assert.equal(dialog.open, false);
  assert.equal(dialog.innerHTML, "");
  assert.equal(root.innerHTML, before);
});

test("two tickets, a private paste and a single saved note in the shipped guide", async () => {
  const { dialog, root, open, step, fill, field, preview, got, permit, click, ink, window } =
    weightGuide();
  await click("tryMove", "family");
  await click("nav", "money");
  const before = root.innerHTML;
  const id = before.match(/data-act="weight" data-id="en" data-extra="([^"]+)"/u)?.[1];
  assert.ok(id);
  await open("en", id);
  assert.match(dialog.innerHTML, /Practice move/);
  await step("enter");
  assert.match(dialog.innerHTML, /no usable pounds/);
  const gross = field("gross");
  for (const [kind, key] of [
    ["paste", "clipboardData"],
    ["drop", "dataTransfer"],
  ]) {
    assert.ok(await dialog.send(kind, gross, { type: kind, [key]: { getData: () => "13\n120" } }));
  }
  await fill({ gross: "13,120", tare: "8,15" });
  await step("run");
  assert.equal(field("tare")["aria-invalid"], "true");
  await step("language");
  assert.equal(field("tare").value, "8,15");
  assert.match(field("#wt-error").textContent, /decimales/);
  await step("language");
  await fill({ tare: "" });
  await step("scan", "first");
  const privateLines =
    "Gross 13,500 lb\nTare 8,150 lb\nNet 5,970 lb\nExample Road\nAccess code 0895";
  await fill({ pasteLabel: privateLines });
  assert.doesNotMatch(await ink(), /5,970|Example Road|0895/);
  await step("read");
  assert.match(dialog.innerHTML, /Already filled/);
  assert.doesNotMatch(dialog.innerHTML, /Example Road|0895/);
  await fill({ tare: true, printed: true });
  await step("take");
  assert.equal(field("gross").value, "13,120");
  assert.equal(field("tare").value, "8,150");
  await step("addSecond");
  assert.match(dialog.innerHTML, /aria-label="First weighing · Net shown on ticket \(lb\)"/u);
  assert.match(dialog.innerHTML, /aria-label="Reweigh · Net shown on ticket \(lb\)"/u);
  await fill({ againPrinted: "5,019.99", offer: "4,250", bill: "5,970", samePair: true });
  await step("run");
  assert.match(dialog.innerHTML, /4,970 lb/);
  assert.match(dialog.innerHTML, /\+49\.99 lb/);
  await step("ask");
  assert.doesNotMatch(preview(), /\d/u);
  await fill({ approve: true, include: true });
  assert.equal(field("approve").checked, false);
  assert.match(preview(), /4,970/);
  assert.doesNotMatch(await ink(), /4,970/);
  await fill({ approve: true });
  await step("copy");
  assert.match(got().copied, /\+950\.01/);
  assert.doesNotMatch(got().copied, /Example Road|0895|More space|235\.99/);
  await step("back");
  await step("note");
  const note = preview();
  await step("save");
  assert.equal(root.innerHTML, before);
  await fill({ approve: true });
  assert.match(await ink(), /check is private/);
  await dialog.send("cancel");
  assert.ok(dialog.open);
  assert.match(got().asked, /Discard/);
  await step("save");
  assert.equal(dialog.open, false);
  assert.match(root.innerHTML, /Truck notes/);
  assert.ok(root.innerHTML.includes(note));
  assert.equal(root.innerHTML.match(/Weight check · lb/gu)?.length, 1);
  const after = root.innerHTML;
  await step("save");
  assert.equal(root.innerHTML, after);
  await open("es");
  await step("enter");
  assert.equal(field("gross").value, "");
  await fill({ printed: "98" });
  permit(true);
  await dialog.send("cancel");
  assert.equal(dialog.open, false);
  assert.equal(root.innerHTML, after);
  assert.equal(await window.send("beforeunload"), true);
});

// Model replacement on render. Only live fields are in the query tree.
// Use the shipped click and submit handlers for every change to a record.
function truckGuide() {
  const app = guide(),
    { root, document } = app;
  const active = [],
    original = root.querySelector,
    originalID = document.getElementById;
  let html = "",
    ui = {},
    marks = [],
    rows = [];
  function control(id) {
    const el = surface();
    el.id = id;
    el.hasAttribute = () => false;
    el.focus = () => active.push(id);
    return el;
  }
  Object.defineProperty(root, "innerHTML", {
    get() {
      return html;
    },
    set(next) {
      html = next;
      ui = { h1: control("heading") };
      for (const id of [
        "home-search",
        "home-results",
        "home-sticker",
        "home-offload",
        "home-prompt",
        "find-piece",
        "piece-search",
        "pending-pieces",
        "offload-pieces",
        "piece-results",
        "matching-pieces",
        "truck-problems",
        "truck-records",
        "truck-notes",
        "ledger",
        "money-costs",
        "at-handoff",
        "next-move",
      ]) {
        if (html.includes(`id="${id}"`)) ui[`#${id}`] = control(id);
      }
      for (const key of ["#piece-search", "#pending-pieces", "#offload-pieces"])
        if (ui[key]) ui[key].form = ui["#find-piece"];
      if (html.includes('data-act="mode"'))
        ui['[data-act="mode"][aria-pressed="true"]'] = control("list");
      rows = [...html.matchAll(/data-find-id="([^"]+)"/g)].map(([, id]) => {
        const line = control(`piece-${id}`);
        line.hasAttribute = (name) => name === "data-find-id";
        line.dataset = { findId: id };
        line.hidden = false;
        ui[`#${line.id}`] = line;
        return line;
      });
      const home = ui["#home-results"];
      if (home) {
        Object.defineProperty(home, "innerHTML", {
          get() {
            return this.markup ?? "";
          },
          set(value) {
            this.markup = value;
            for (const key of Object.keys(ui))
              if (/^#(?:home|unpack)-[0-9a-f-]{36}$/.test(key)) delete ui[key];
            for (const [, id] of value.matchAll(
              /id="((?:unpack|home)-[0-9a-f-]{36}|home-pending|home-confirmed)"/g,
            ))
              ui[`#${id}`] = control(id);
          },
        });
        home.querySelector = (key) => ui[key];
        home.innerHTML = html.split('id="home-results">')[1]?.split("</section>")[0] ?? "";
      }
      const list = ui["#matching-pieces"];
      if (list) {
        marks = Array.from(
          html.matchAll(/data-act="mark" data-id="([^"]+)" data-extra="([^"]+)"/g),
          ([, id, extra]) => {
            const line = rows.find((r) => r.dataset.findId === id);
            assert.ok(line);
            return {
              ...surface(),
              dataset: { act: "mark", id, extra },
              parentElement: line,
              closest: (s) => (s === "[data-find-id]" ? line : null),
            };
          },
        );
        list.contains = (el) => marks.includes(el);
        list.querySelectorAll = (selector) =>
          selector === "[data-find-id]"
            ? rows
            : selector === "button[data-act],input[data-pack],select[data-piece-page]"
              ? marks
              : [];
        list.querySelector = () => rows.find((x) => !x.hidden);
      }
    },
  });
  root.querySelector = (s) => ui[s] ?? original(s);
  root.querySelectorAll = (s) =>
    s === ".work-tools[open]" ? Object.values(ui).filter((x) => x.open) : [];
  document.getElementById = (id) => ui[`#${id}`] ?? originalID(id);
  root.contains = () => true;
  return {
    ...app,
    active,
    click: async (act, id, extra, form) => {
      const button =
        act === "mark" && marks.find((m) => m.dataset.id === id && m.dataset.extra === extra);
      if (button) return document.send("click", { closest: () => button });
      return app.click(act, id, extra, form);
    },
    controls: () => ui,
    visible: () => rows.filter((x) => !x.hidden),
    notice: document.querySelector("#notice"),
  };
}

test("a keyboard arrival after an import stays on that household and asks before ending a report", async () => {
  const { root, document, window, dialog, click, crewForm, controls, active, error } = truckGuide();
  dialog.contains = (el) => el === crewForm;
  const submit = async (values) => {
    crewForm.values = values;
    await document.send("submit", crewForm);
  };
  const value = (id) => controls()[`#${id}`];
  const query = async (text) => {
    const field = value("home-search");
    field.value = text;
    await root.send("input", field);
    return value("home-results").innerHTML;
  };
  const now = "2027-01-15T15:14";
  await click("example");
  await click("tryMove", "delivery");
  await click("nav", "items");
  await click("list");
  await submit({
    lines:
      "Room,Item,Quantity,Type,Plan\nKitchen,Kettle,1,Item,Move\nHall,Pan rack,1,Box,Move\nDining,Chairs,6,Item,Move\nStudy,Book,1,Item,Move\nKitchen,Teapot,1,Item,Move\nHall,Rug,1,Item,Move\nHall,Mugs,1,Box,Move\nBedroom,Desk,1,Item,Move\nBedroom,Lamp,1,Item,Move\nBathroom,Comb,1,Item,Move",
    room: "",
    type: "item",
    format: "auto",
  });
  assert.match(dialog.innerHTML, /name="checkedList"/);
  crewForm.values = { checkedList: "on" };
  await dialog.send("input", { form: crewForm, name: "checkedList", checked: true });
  await document.send("submit", crewForm);
  assert.equal(dialog.open, false);
  assert.equal(active.at(-1), "home-search");
  assert.match(value("home-results").innerHTML, /10 lines to review/);
  await click("homePage", "pending", "1");
  assert.equal(active.at(-1), "home-pending");
  assert.match(value("home-results").innerHTML, /Comb/);
  assert.doesNotMatch(value("home-results").innerHTML, /Kettle/);
  const box = await query("Caja #007");
  assert.match(box, /1 line to review/);
  assert.match(box, /Check delivery · Box 07/);
  assert.doesNotMatch(box, /Kettle|Chairs|Comb/);
  const id = box.match(/data-act="unpack" data-id="([^"]+)"/)[1];
  await click("unpack", id);
  assert.match(dialog.innerHTML, /This check covers the carton alone/);
  await submit({ status: "received", time: now });
  assert.equal(value("home-search").value, "Caja #007");
  assert.match(value("home-results").innerHTML, /1 box received/);
  assert.equal(active.at(-1), `home-${id}`);
  const chairs = await query("chair dining");
  const cid = chairs.match(/data-act="unpack" data-id="([^"]+)"/)[1];
  await click("unpack", cid);
  assert.match(dialog.innerHTML, /Chairs × 6/);
  await submit({ present: "4", damaged: "1", missing: "1", time: now });
  assert.equal(active.at(-1), `unpack-${cid}`);
  assert.equal(value("home-search").value, "chair dining");
  assert.match(
    value("home-results").innerHTML,
    /4 of 6 received · 1 damaged · 1 missing · 1 unchecked/,
  );
  assert.doesNotMatch(value("home-results").innerHTML, /In your rooms/);
  assert.match(value("home-results").innerHTML, /Confirm the whole group/);
  assert.doesNotMatch(await query("Kettle"), /Confirm the whole group|incomplete groups/);
  await query("chair dining");
  const before = root.innerHTML;
  await click("unpack", cid);
  const present = { value: "4", dispatchEvent() {}, focus() {} },
    missing = { value: "1" },
    damaged = { value: "1" };
  await click("completeCount", "", "", { elements: { present, missing, damaged } });
  assert.deepEqual([present.value, missing.value, damaged.value], ["6", "0", "1"]);
  await submit({
    present: present.value,
    missing: missing.value,
    damaged: damaged.value,
    time: now,
  });
  assert.ok(dialog.open);
  assert.match(error.textContent, /Confirm the changed/);
  assert.equal(root.innerHTML, before);
  await click("close");
  assert.equal(dialog.open, false);
  assert.equal(root.innerHTML, before);
  await click("homeClear");
  assert.equal(active.at(-1), "home-search");
  assert.equal(value("home-search").value, "");
  await query("One-time phrase");
  await window.send("pagehide");
  assert.equal(value("home-search").value, "");
  await query("Discard this query");
  await click("nav", "truck");
  await click("mode", "pickup");
  await click("nav", "items");
  assert.equal(value("home-search").value, "");
  await click("homeTruck");
  assert.match(root.innerHTML, /5 of 15 received/);
  await click("nav", "items");
  await query("Last example");
  await click("reset");
  await click("copyNext");
  await click("example");
  await click("tryMove", "family");
  await click("nav", "items");
  assert.equal(value("home-search").value, "");
  assert.doesNotMatch(root.innerHTML, /Last example|Kettle/);
});

test("the shipped stage detour escapes a zero-result search without saving, resets at exit and preserves open tools during work", async () => {
  const { root, click, active, controls, visible, window, dialog, notice } = truckGuide();
  await click("example");
  await click("tryMove", "family");
  assert.match(root.innerHTML, /4 of 7 received/);
  assert.equal(await window.send("beforeunload"), false);
  await click("findLoad");
  assert.equal(active.at(-1), "piece-search");
  controls()["#truck-problems"].open = true;
  controls()["#piece-search"].value = "vase";
  await root.send("input", controls()["#piece-search"]);
  assert.equal(visible().length, 0);
  await click("mode", "pickup");
  assert.equal(active.at(-1), "list");
  assert.match(root.innerHTML, /6 of 7 loaded/);
  assert.match(notice.textContent, /Pickup list.*Move stage unchanged/);
  assert.equal(controls()["#piece-search"].value, "vase");
  assert.equal(controls()["#truck-problems"].open, true);
  await click("stage");
  assert.match(dialog.innerHTML, /Current stage · <strong>Delivery/);
  assert.match(dialog.innerHTML, /Delivery · 1 unchecked line/);
  await click("inspectPending", "closed");
  assert.equal(dialog.open, true);
  await click("close");
  assert.equal(visible().length, 0);
  await click("stage");
  await click("inspectPending", "delivery");
  assert.equal(dialog.open, false);
  assert.equal(controls()["#piece-search"].value, "");
  assert.equal(controls()["#pending-pieces"].checked, true);
  assert.equal(active.at(-1), "pending-pieces");
  assert.equal(visible().length, 1);
  assert.match(controls()["#piece-results"].textContent, /Showing 1 of 2 lines · 6 pieces/);
  assert.match(notice.textContent, /Move stage unchanged/);
  await click("workTop");
  assert.equal(active.at(-1), "heading");
  assert.equal(await window.send("beforeunload"), false);
  controls()["#truck-records"].open = true;
  controls()["#piece-search"].value = "Only here";
  await click("reset");
  await click("copyNext");
  assert.match(root.innerHTML, /Your Seattle move/);
  await click("example");
  await click("tryMove", "family");
  assert.equal(controls()["#piece-search"].value, "");
  assert.equal(controls()["#pending-pieces"].checked, false);
  assert.equal(controls()["#truck-records"].open, false);
  assert.equal(visible().length, 2);
  await click("nav", "money");
  await click("seeLedger");
  assert.equal(active.at(-1), "ledger");
});

test("the shipped one-tap handler ignores detached controls and rejects stale observations or the wrong list", async () => {
  const { root, active, click, notice, window, controls, visible, submit, select, dialog } =
    truckGuide();
  const b = blank();
  const line = (label, number) =>
    make({
      label,
      type: "item",
      room: "Den",
      number,
      fragile: false,
      disposition: "move",
      packed: false,
    });
  const lamp = line("Lamp", 1),
    print = line("Print", 2),
    folder = line("Folder", 3);
  b.items = [lamp, print, folder];
  b.conditions = [
    make({ subjectId: print.id, status: "missing", detail: null, offerId: null }),
    make({ subjectId: folder.id, status: "withheld", detail: null, offerId: null }),
  ];
  await select(new File([serialize(b)], "move.json"));
  await submit();
  await click("nav", "truck");
  assert.match(root.innerHTML, /0 of 2 loaded/);
  const mark = async (id, status = "received") => click("mark", id, status);
  root.contains = () => false;
  await mark(lamp.id, "loaded");
  root.contains = () => true;
  await mark(lamp.id);
  assert.match(notice.textContent, /Check this line again/);
  await click("mode", "delivery");
  const original = root.innerHTML;
  for (const id of [print.id, folder.id, crypto.randomUUID()]) await mark(id);
  await mark(lamp.id, "loaded");
  assert.equal(root.innerHTML, original);
  assert.equal(await window.send("beforeunload"), false);
  await click("stage");
  await mark(lamp.id);
  assert.equal(dialog.open, true);
  await click("close");
  assert.equal(root.innerHTML, original);
  controls()["#pending-pieces"].checked = true;
  controls()["#truck-records"].open = true;
  await mark(lamp.id);
  assert.match(root.innerHTML, /1 of 2 received/);
  assert.match(root.innerHTML, /0 unchecked, 1 missing, 0 damaged, 1 off the load/);
  assert.equal(controls()["#truck-records"].open, true);
  assert.equal(visible().length, 0);
  assert.equal(active.at(-1), "piece-results");
  const updated = root.innerHTML;
  for (const status of ["received", "loaded", "damaged", "missing"]) await mark(lamp.id, status);
  assert.equal(root.innerHTML, updated);
  assert.equal(await window.send("beforeunload"), true);
  await click("stage");
  assert.doesNotMatch(dialog.innerHTML, /data-act="inspectPending" data-id="delivery"/);
  await click("inspectPending", "delivery");
  assert.equal(dialog.open, true);
});

function concernsOn(html) {
  return [...html.matchAll(/data-act="concern" data-id="([^"]+)" data-extra="([^"]+)"/gu)].map(
    (hit) => hit.slice(1),
  );
}

test("the shipped guide returns from the exact check without a save and rechecks the earlier party alone", async () => {
  const { root, click, dialog, files, printer, window } = truckGuide();
  dialog.contains = () => true;
  await click("tryMove", "bids");
  await click("close");
  const article = root.innerHTML;
  assert.match(
    article,
    /aria-label="Offer #4 · Fictional Juniper · Proposed change · \$5,475\.00"/,
  );
  assert.match(article, /aria-label="Offer #2 · Fictional Juniper · Estimate · \$4,280\.00"/);
  const buttons = concernsOn(article);
  assert.equal(buttons.length, 2);
  const [current, earlier] = buttons;
  assert.notEqual(current[0], earlier[0]);
  assert.equal(current[1], earlier[1]);
  assert.equal((article.match(/From Offer #4/g) ?? []).length, 1);
  assert.ok(current[1].startsWith(`${earlier[0]}:carrier:`));
  await click("concern", ...current);
  assert.match(dialog.innerHTML, /Review carrier check · Offer #2/);
  assert.match(dialog.innerHTML, /Named carrier/);
  assert.match(dialog.innerHTML, /Fictional Ferry/);
  assert.match(dialog.innerHTML, /Offer #2 · Estimate · Fictional Juniper · \$4,280\.00/);
  assert.match(
    dialog.innerHTML,
    /Later · Offer #4 · Proposed change · Fictional Juniper · \$5,475\.00/,
  );
  assert.match(dialog.innerHTML, /Office disputed offer or payee/);
  assert.match(dialog.innerHTML, /Imported note/);
  assert.match(dialog.innerHTML, /Open the earlier offer/);
  assert.match(dialog.innerHTML, /Open the later offer/);
  assert.doesNotMatch(dialog.innerHTML, /undefined|>null<|Fictional Cedar|206-555|Fictional Maple/);
  await click("concernCheck");
  assert.match(dialog.innerHTML, /Check the carrier/);
  assert.match(dialog.innerHTML, /Offer #2 · Estimate · \$4,280\.00/);
  assert.match(dialog.innerHTML, /On the offer · <strong>Fictional Ferry/);
  assert.doesNotMatch(
    dialog.innerHTML,
    /Fictional Bay|value="Fictional Ferry"|name="resolveConcerns" checked/,
  );
  await click("close");
  assert.equal(dialog.open, false);
  assert.equal(root.innerHTML, article);
  await click("concern", ...earlier);
  assert.doesNotMatch(dialog.innerHTML, /Open the earlier offer|Later · Offer #4/);
  await click("concernOffer");
  assert.equal(dialog.open, false);
  assert.equal(root.innerHTML, article);
  await click("concern", ...current);
  await click("concernLater");
  assert.equal(dialog.open, false);
  assert.equal(root.innerHTML, article);
  assert.equal(await window.send("beforeunload"), false);
  assert.ok(!printer.innerHTML);
  assert.equal(files.length, 0);
});

test("a recheck in the shipped bundle respects the independent resolution and leaves money and cargo alone", async () => {
  const { click, dialog, root, error, files, window, document, crewForm, active, notice } =
    truckGuide();
  dialog.contains = () => true;
  await click("tryMove", "family");
  await click("mode", "pickup");
  const [button] = concernsOn(root.innerHTML);
  await click("concern", ...button);
  assert.match(dialog.innerHTML, /Imported note/);
  await click("concernCheck");
  crewForm.values = {
    registeredName: "Example North Moving",
    registration: "HG00061",
    result: "matched",
    authority: "carrier_active",
    phoneOffered: "2065550124",
    phoneListed: "2065550124",
    callback: "confirmed",
  };
  await document.send("submit", crewForm);
  assert.equal(dialog.open, false, error.textContent);
  assert.equal(active.at(-1), "at-handoff");
  assert.match(notice.textContent, /office you called disputed/);
  assert.equal(await window.send("beforeunload"), true);
  assert.deepEqual(concernsOn(root.innerHTML), [button]);
  assert.match(root.innerHTML, /6 of 7 loaded/);
  await click("nav", "money");
  assert.match(root.innerHTML, /\$235\.99/);
  await click("concern", ...button);
  assert.match(dialog.innerHTML, /Phone numbers differ/);
  assert.doesNotMatch(dialog.innerHTML, /2065550124/);
  await click("concernCheck");
  crewForm.values.resolveConcerns = "on";
  await document.send("submit", crewForm);
  assert.equal(dialog.open, false, error.textContent);
  assert.equal(active.at(-1), "at-handoff");
  assert.match(root.innerHTML, /\$235\.99/);
  assert.doesNotMatch(root.innerHTML, /2065550124|office you called disputed/);
  assert.deepEqual(concernsOn(root.innerHTML), []);
  await click("nav", "truck");
  assert.match(root.innerHTML, /6 of 7 loaded/);
  assert.match(root.innerHTML, /currently Delivery/);
  await click("mode", "delivery");
  assert.match(root.innerHTML, /4 of 7 received/);
  assert.deepEqual(concernsOn(root.innerHTML), []);
  assert.equal(files.length, 0);
});

test("the shipped carrier check keeps an office denial until the independently written number also agrees", async () => {
  const { root, dialog, window, files, click, crewForm, document, error, notice } = truckGuide();
  dialog.contains = () => true;
  await click("tryMove", "bids");
  await click("close");
  const [button] = concernsOn(root.innerHTML);
  await click("concern", ...button);
  await click("concernCheck");
  assert.match(dialog.innerHTML, /Number on the carrier’s paperwork/);
  assert.doesNotMatch(dialog.innerHTML, /value="(Fictional Ferry|USDOT 0000004|MC 0000001)"/);
  const before = root.innerHTML;
  for (const carrierPaper of ["", "US DOT 000004", "MC 0000001", "USDOT 0000004\n"]) {
    crewForm.values = {
      registeredName: "Fictional Ferry",
      registration: "USDOT 0000004",
      carrierPaper,
      result: "matched",
      authority: "carrier_active",
      phoneOffered: "206-555-0133",
      phoneListed: "+1 (206) 555-0133",
      callback: "confirmed",
      resolveConcerns: "on",
    };
    await document.send("submit", crewForm);
    assert.equal(dialog.open, true);
    assert.match(error.textContent, /close earlier concerns/);
    assert.match(error.textContent, /paperwork|differs/);
    assert.equal(root.innerHTML, before);
    assert.equal(await window.send("beforeunload"), false);
  }
  crewForm.values.carrierPaper = "US DOT 0000004";
  await document.send("submit", crewForm);
  assert.equal(dialog.open, false, error.textContent);
  assert.match(root.innerHTML, /Carrier paperwork matched the listed number/);
  assert.match(notice.textContent, /check is recorded/);
  assert.deepEqual(concernsOn(root.innerHTML), []);
  assert.doesNotMatch(root.innerHTML, /206-555-0133|555-0133|US DOT 0000004/);
  await click("nav", "money");
  assert.match(root.innerHTML, /Fictional Cedar · Estimate · \$4,850\.00/);
  assert.match(root.innerHTML, /\$0\.00/);
  assert.equal(files.length, 0);
});

test("the shipped guide keeps the original delivery receipts with their own issue after a new reference is chosen", async () => {
  const { root, dialog, click, form, record, review, error, save, files } = priceCheck();
  await click("tryMove", "delivery");
  if (dialog.open) await click("close");
  await click("nav", "money");
  assert.match(root.innerHTML, /Included · Earlier terms for offer #2/);
  assert.match(root.innerHTML, /Included · On offer #2/);
  assert.match(root.innerHTML, /\$200\.00/);
  const initial = root.innerHTML.match(/data-act="draft" data-id="([^"]+)"/)[1];
  await click("nav", "movers");
  const prior = root.innerHTML.match(/id="offer-([^"]+)"[^>]+aria-label="Offer #2 ·/)[1];
  await click("offer", prior);
  assert.match(dialog.innerHTML, /Starts from #2 · Fictional Ferry/);
  assert.match(dialog.innerHTML, /type="radio" name="kind" value="proposed" checked/);
  assert.match(dialog.innerHTML, /type="radio" name="kind" value="agreed"/);
  form.values = {
    ...firstTerms,
    vendor: "Fictional Ferry",
    identifier: "HG00027",
    kind: "agreed",
    role: "carrier",
    total: "4850",
    terms: "",
  };
  await record();
  assert.match(review.innerHTML, /HG00027/, error.textContent);
  assert.match(
    review.innerHTML,
    /2 earlier receipts would stay separate from this version. The registration changed./,
  );
  assert.equal(save.disabled, true);
  form.values.checkedTerms = "on";
  await dialog.send("input", { name: "checkedTerms", checked: true });
  await record();
  assert.equal(dialog.open, false, error.textContent);
  const newer = root.innerHTML.match(/id="offer-([^"]+)"[^>]+aria-label="Offer #3 ·/)[1];
  await click("choose", newer);
  assert.match(dialog.innerHTML, /2 earlier receipts were left out/);
  form.values = {};
  await record();
  assert.equal(dialog.open, false, error.textContent);
  await click("nav", "money");
  assert.match(root.innerHTML, /Between offers #2 and #3 · The registration changed/);
  assert.match(root.innerHTML, /No linked payments or refunds/);
  assert.match(root.innerHTML, /Confirm earlier credits first/);
  assert.equal(root.innerHTML.match(/Left out of offer #3/g).length, 2);
  await click("draft", initial);
  assert.match(dialog.innerHTML, /Linked payments and refunds \(2\)/);
  assert.doesNotMatch(dialog.innerHTML, /earlier receipts were left out/);
  await click("close");
  await click("entry", "extra_requested");
  assert.match(dialog.innerHTML, /#2 · Fictional Ferry/);
  assert.match(dialog.innerHTML, /#3 · Fictional Ferry/);
  form.values = {
    kind: "extra_requested",
    amount: "17.63",
    reason: "Additional stop",
    time: "2026-12-14T14:00",
    offerId: newer,
  };
  await record();
  assert.equal(dialog.open, false, error.textContent);
  const latest = root.innerHTML.match(/data-act="draft" data-id="([^"]+)"/)[1];
  assert.notEqual(latest, initial);
  await click("draft", latest);
  assert.match(dialog.innerHTML, /2 earlier receipts were left out/);
  assert.doesNotMatch(dialog.innerHTML, /includePayments|\$250\.00|\$50\.00|\$200\.00/);
  assert.equal(files.length, 0);
});

test("offer search in the shipped file reaches a closed version by ID, clears privately and restores its caller on Escape", async () => {
  const { click, root, document, window, dialog, files, printer, crewForm, active } = truckGuide();
  await click("tryMove", "bids");
  await click("close");
  const original = root.innerHTML;
  const offers = [
    ...original.matchAll(/<article id="offer-([a-f0-9-]+)"[^>]*aria-label="Offer #(\d+)/g),
  ];
  const id = offers.find((x) => x[2] === "2")[1];
  const panel = surface(),
    query = surface(),
    results = surface(),
    tally = surface(),
    match = surface(),
    article = surface();
  const normal = dialog.querySelector,
    byID = document.getElementById;
  query.value = "";
  query.focus = () => active.push("query");
  match.focus = () => active.push("match");
  article.focus = () => active.push("article");
  article.hasAttribute = () => false;
  let attached = true;
  const found = '#offer-results button[data-act="openOffer"]';
  dialog.contains = () => attached;
  dialog.querySelector = (key) =>
    ({
      "#offer-query": query,
      "#offer-results": results,
      "#offer-tally": tally,
      [found]: results.innerHTML.includes('data-act="openOffer"') ? match : null,
    })[key] ?? normal(key);
  document.getElementById = (key) =>
    key === `offer-${id}` ? article : key === `open-${id}` ? panel : byID(key);
  const start = async () => {
    const trigger = {
      dataset: { act: "findOffer" },
      isConnected: true,
      focus: () => active.push("caller"),
    };
    await document.send("click", { closest: () => trigger });
    assert.ok(dialog.open);
    assert.equal(active.at(-1), "query");
    assert.match(dialog.innerHTML, /Find an offer/);
  };
  await start();
  query.value = "Test note 2065550188";
  await dialog.send("input", query);
  assert.equal(tally.textContent, "No offers found");
  assert.doesNotMatch(results.innerHTML, /2065550188|Fictional/);
  await document.send("submit", crewForm);
  assert.equal(active.at(-1), "query");
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /2065550188|Fictional Juniper|Cedar/);
  await window.send("afterprint");
  assert.equal(await window.send("beforeunload"), false);
  await click("clearOfferSearch");
  assert.equal(tally.textContent, "4 offers");
  assert.equal(query.value, "");
  assert.equal(active.at(-1), "query");
  await dialog.send("cancel");
  assert.equal(dialog.open, false);
  assert.equal(active.at(-1), "caller");
  assert.ok(!dialog.innerHTML);
  for (const value of ["", "#2"]) {
    await start();
    query.value = value;
    await dialog.send("input", query);
    assert.equal(await dialog.send("keydown", query, { key: "Escape", isComposing: true }), false);
    assert.ok(dialog.open);
    assert.equal(await dialog.send("keydown", query, { key: "Escape" }), true);
    assert.equal(dialog.open, false);
    assert.equal(active.at(-1), "caller");
    assert.ok(!dialog.innerHTML);
  }
  await start();
  query.value = "juniper";
  await dialog.send("input", query);
  assert.equal(tally.textContent, "2 offers");
  query.value = "#2";
  await dialog.send("input", query);
  assert.equal(tally.textContent, "1 offer");
  assert.match(results.innerHTML, /#2 · Fictional Juniper/);
  assert.doesNotMatch(results.innerHTML, /#4 · Fictional Juniper/);
  await document.send("submit", crewForm);
  assert.equal(active.at(-1), "match");
  assert.equal(panel.open, false);
  attached = false;
  await click("openOffer", id, "2");
  assert.ok(dialog.open);
  attached = true;
  await click("openOffer", id, "2");
  assert.equal(dialog.open, false);
  assert.equal(active.at(-1), "article");
  assert.ok(panel.open);
  assert.equal(root.innerHTML, original);
  assert.equal(await window.send("beforeunload"), false);
  assert.equal(files.length, 0);
  assert.ok(!printer.innerHTML);
});

// The actual listeners read only an explicit paste, then compare a
// short-lived proposal again on every edit and on acceptance.
const sampleRecords = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/mover-listing.json", import.meta.url), "utf8"),
).raw;
const familyUTC = sampleRecords.wa
  .replace("Río Example Moving LLC", "Example North Moving")
  .replace("HG000719", "HG00061");
const carrierUS = sampleRecords.us
  .replaceAll(/Río Example Moving LLC/giu, "Fictional Ferry")
  .replaceAll("0007341", "0000004");
function recordedGuide() {
  const app = truckGuide();
  const { dialog, document, crewForm: form, click, error } = app;
  const original = dialog.querySelector;
  const actions = [],
    focused = [];
  let mounts = {},
    reads = 0;
  function control(id) {
    const field = surface();
    field.id = id;
    field.form = form;
    field.hidden = false;
    field.value = "";
    field.focus = () => focused.push(id);
    field.closest = () => null;
    return field;
  }
  function start(extra = {}) {
    form.values = {
      registeredName: "",
      registration: "",
      phoneOffered: "",
      phoneListed: "",
      callback: "unanswered",
      result: "unresolved",
      authority: "unclear",
      ...extra,
    };
    form.elements = {};
    for (const name of Object.keys(form.values)) {
      const el = control(`f-${name}`);
      el.name = name;
      Object.defineProperty(el, "value", {
        get() {
          return form.values[name];
        },
        set(value) {
          form.values[name] = value;
        },
      });
      el.dispatchEvent = (e) => {
        assert.equal(e.type, "input");
        assert.equal(e.bubbles, true);
        actions.push(dialog.send("input", el));
      };
      form.elements[name] = el;
    }
    const resolve = control("resolve");
    resolve.name = "resolveConcerns";
    Object.defineProperty(resolve, "checked", {
      get() {
        return !!form.values.resolveConcerns;
      },
      set(value) {
        if (value) form.values.resolveConcerns = "on";
        else delete form.values.resolveConcerns;
      },
    });
    form.elements.resolveConcerns = resolve;
    mounts = { "#modal": form, ".error": error, 'button[type="submit"]': control("save") };
    for (const id of [
      "directory-control",
      "directory-input",
      "directory-review",
      "directory-status",
      "directory-verdict",
      "directory-hold",
      "directory-option",
      "directory-phone",
      "registrationHint",
      "phoneHint",
      "permitHint",
      "verify-regulator",
      "listing-control",
      "listing-paste",
      "listing-preview",
      "listing-issues",
      "permit-review",
    ])
      mounts[`#${id}`] = control(id);
    mounts["#directory-control"].querySelector = () => control("summary");
  }
  const find = (id) => mounts[`#${id}`];
  dialog.contains = (el) => dialog.open && (el === form || el.form === form) && !el.detached;
  dialog.querySelector = (key) => mounts[key] ?? original(key);
  form.querySelector = (key) => mounts[key] ?? null;
  app.window.confirm = () => true;
  async function paste(text, type = "paste", target = find("directory-input")) {
    const clipboardData = {
      getData(key) {
        reads++;
        assert.equal(key, "text/plain");
        if (text instanceof Error) throw text;
        return text;
      },
    };
    return await dialog.send(type, target, { type, clipboardData });
  }
  async function offer(text) {
    const control = find("directory-control");
    control.open = true;
    assert.equal(await paste(text), true);
    assert.equal(control.open, false);
    assert.equal(control.hidden, true);
    assert.equal(find("directory-input").value, "");
    assert.equal(focused.at(-1), "directory-review");
    const review = find("directory-review").innerHTML;
    assert.doesNotMatch(
      review,
      /example.invalid|Example Way|9807643|1010101|Annual Report|555-0119|Marker|Company Details|P[.]O[.]/i,
    );
    const id = review.match(/data-act="removeListingFields" data-id="(\d+)"/)?.[1];
    assert.ok(id);
    find("directory-phone").checked = review.includes('type="checkbox" checked');
    return id;
  }
  async function press(act, id, detached = false) {
    const button = { dataset: { act, id }, form, detached, focus() {} };
    await document.send("click", { closest: () => button });
    await Promise.all(actions);
  }
  async function type(key, value) {
    const field = form.elements[key] ?? find(key);
    if (typeof value === "boolean") field.checked = value;
    else field.value = value;
    await dialog.send("input", field, { type: "input" });
  }
  const save = () => document.send("submit", form);
  const verdict = () => find("directory-hold").innerHTML + find("directory-verdict").innerHTML;
  const preview = () => find("directory-review").innerHTML;
  async function opened(example = "family", index = 0, party = "company", extra = {}) {
    if (example) {
      await click("tryMove", example);
      if (dialog.open) await click("close");
    }
    await click("nav", "movers");
    const ids = [
      ...app.root.innerHTML.matchAll(/data-act="check" data-id="([^"]+)" data-extra="([^"]+)"/g),
    ].filter(([, , side]) => side === party);
    if (typeof index === "string") index = ids.findIndex((row) => row[1] === index);
    assert.ok(ids[index], `record check ${index} ${party}`);
    await click("check", ids[index][1], party);
    assert.match(dialog.innerHTML, /id="directory-input"/);
    assert.doesNotMatch(dialog.innerHTML, /textarea id="directory-input"[^>]*(?:name=|maxlength=)/);
    start(extra);
    return ids[index][1];
  }
  return {
    ...app,
    form,
    start,
    opened,
    press,
    find,
    focused,
    offer,
    paste,
    type,
    save,
    verdict,
    preview,
    reads: () => reads,
  };
}

test("B2317–2320, B2327 · public permit rows change with the paperwork but never fill or reach print", async () => {
  const g = recordedGuide();
  const { form, dialog, window, click, start, save, paste, find, printer } = g;
  const input = `${sampleRecords.wa}\n207|Household Goods Carriers|Canceled|9807643|CC000719|Permanent`;
  await click("checkMover");
  start();
  for (const [name, value] of [
    ["route", "wa"],
    ["role", "carrier"],
  ])
    await dialog.send("input", { name, value, type: "radio", checked: true, form });
  await save();
  const target = find("listing-paste");
  const control = find("listing-control");
  const preview = find("listing-preview");
  const panel = find("permit-review");
  const enter = async (value) =>
    dialog.send("input", { name: "offerNumber", type: "text", value, form, setAttribute() {} });
  const tryPaste = (text) => paste(text, "paste", target);
  assert.equal(await tryPaste(input), true);
  assert.equal(g.reads(), 0);
  control.open = true;
  for (const event of ["drop", "beforeinput"])
    assert.equal(await paste(input, event, target), true);
  await paste(input, "paste", { ...target });
  target.detached = true;
  await tryPaste(input);
  target.detached = false;
  assert.equal(g.reads(), 0);
  await enter("CC000719");
  await tryPaste(input);
  assert.equal(g.reads(), 1);
  assert.equal(target.value, "");
  assert.equal(control.open, false);
  assert.match(preview.innerHTML, /More than one 207/);
  assert.match(panel.innerHTML, /does not say Active/);
  assert.match(panel.innerHTML, /HG000719[\s\S]*CC000719[\s\S]*Canceled[\s\S]*Number on paperwork/);
  assert.doesNotMatch(
    preview.innerHTML,
    /Río|9807643|555|Brisa|Marker|Main Contact|useListing|href=/,
  );
  await enter("HG000719");
  assert.match(panel.innerHTML, /One row has that number/);
  assert.match(panel.innerHTML, /HG000719[\s\S]*Number on paperwork[\s\S]*CC000719/);
  await enter("HG719");
  assert.match(panel.innerHTML, /No row here has that exact number/);
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /HG719|CC000719|HG000719|555-0138/);
  await window.send("afterprint");
  await click("verifyLanguage");
  assert.match(dialog.innerHTML, /Hay varias filas de permisos 207/);
  assert.match(dialog.innerHTML, /Ninguna fila tiene ese número exacto/);
  await save();
  assert.match(dialog.innerHTML, /Hay varias filas 207 por revisar/);
  assert.doesNotMatch(dialog.innerHTML, /CC000719|HG000719|HG719|Example Moving/);
  await click("verifyBack");
  control.open = true;
  await tryPaste(Error("Private 9013"));
  assert.equal(g.reads(), 2);
  assert.match(preview.innerHTML, /No se pudo leer/);
  assert.doesNotMatch(preview.innerHTML, /CC000719|HG000719|9013|useListing/);
  await dialog.send("cancel");
  assert.equal(g.files.length, 0);
});

test("B2321–2327 · a mixed record over a saved estimate cannot be applied, submitted or reused", async () => {
  const g = recordedGuide();
  const { form, root, dialog, opened, find, offer, press, type, save, preview, verdict, paste } = g;
  await opened("family", 0, "company", { permitLine: "" });
  const screen = root.innerHTML;
  const next = `${familyUTC}\n207|Household Goods Carriers|Canceled|9807643|CC00061|Permanent`;
  const earlier = await offer(familyUTC);
  assert.match(verdict(), /Fill 2 blanks/);
  await press("removeListingFields", earlier);
  await type("registeredName", "Manual");
  await type("authority", "carrier_active");
  await type("result", "matched");
  await type("callback", "denied");
  await type("resolveConcerns", true);
  const id = await offer(next);
  assert.match(preview(), /More than one 207/);
  assert.match(verdict(), /One row has that number/);
  assert.match(verdict(), /HG00061[\s\S]*Number on paperwork[\s\S]*CC00061/);
  assert.doesNotMatch(
    preview() + verdict(),
    /name="useListing"|useListingFields|Fill [0-9]|555|Example North|9807643|Marker|P\.O\.|href=/,
  );
  assert.deepEqual(form.values, {
    registeredName: "Manual",
    registration: "",
    phoneOffered: "",
    phoneListed: "",
    callback: "denied",
    authority: "unclear",
    result: "unresolved",
    permitLine: "",
  });
  const before = structuredClone(form.values);
  await paste(familyUTC);
  assert.equal(g.reads(), 2);
  await press("useListingFields", earlier);
  await press("useListingFields", id);
  await press("removeListingFields", earlier);
  await save();
  assert.equal(dialog.open, true);
  assert.equal(root.innerHTML, screen);
  assert.deepEqual(form.values, before);
  assert.match(find("directory-status").textContent, /before saving/);
  await press("removeListingFields", id);
  assert.deepEqual(form.values, before);
  assert.equal(preview(), "");
  assert.equal(find("directory-control").hidden, false);
  await dialog.send("cancel");
  assert.equal(root.innerHTML, screen);
  assert.equal(g.files.length, 0);
});

test("B2321–2324 · change just the carrier’s written number in a Washington broker check", async () => {
  const g = recordedGuide();
  const raw = JSON.parse(readFileSync(new URL("../samples/bids.json", import.meta.url)));
  const book = raw.move ?? raw;
  book.demo = false;
  book.profile.toCity = "Bellevue";
  book.profile.toState = "WA";
  book.checks = [];
  const terms = book.offers[1].terms;
  for (const offer of book.offers) offer.terms.identifier = "HG000719";
  assert.equal(terms.role, "broker");
  await g.select(new File([serialize(book)], "fictional.json"));
  await g.submit();
  assert.equal(g.dialog.open, false, g.error.textContent);
  await g.opened(null, book.offers[1].id, "carrier", { carrierPaper: "" });
  assert.match(g.dialog.innerHTML, /Use a UTC listing/);
  const text = `${sampleRecords.wa.replace("Río Example Moving LLC", terms.carrier)}\n207|Household Goods Carriers|Canceled|9807643|CC000719|Permanent`;
  const id = await g.offer(text);
  assert.match(g.verdict(), /Check the document/);
  assert.doesNotMatch(g.verdict(), /Number on paperwork|Fill [0-9]/);
  await g.type("carrierPaper", "CC000719");
  assert.match(g.verdict(), /does not say Active/);
  await g.type("callback", "confirmed");
  await g.type("authority", "carrier_active");
  await g.type("result", "matched");
  await g.type("resolveConcerns", true);
  await g.type("carrierPaper", "HG719");
  assert.match(g.verdict(), /No row here has that exact number/);
  assert.equal(g.form.values.authority, "unclear");
  assert.equal(g.form.values.callback, "unanswered");
  assert.equal(g.form.values.result, "unresolved");
  assert.ok(!g.form.values.resolveConcerns);
  await g.type("carrierPaper", "HG000719");
  assert.match(g.verdict(), /One row has that number/);
  assert.match(g.verdict(), /HG000719[\s\S]*Number on paperwork[\s\S]*CC000719/);
  await g.press("useListingFields", id);
  await g.save();
  assert.ok(g.dialog.open);
  assert.match(g.find("directory-status").textContent, /Check these permits with UTC/);
  await g.press("removeListingFields", id);
  assert.equal(g.form.values.carrierPaper, "HG000719");
  assert.equal(g.form.values.registration, "");
  assert.equal(g.form.values.registeredName, "");
  assert.equal(g.form.values.phoneListed, "");
  assert.equal(g.files.length, 0);
});

test("a recorded UTC paste fills three blanks only after review, reopens answers and cannot dispose of an office denial", async () => {
  const g = recordedGuide();
  const {
    form,
    root,
    dialog,
    opened,
    find,
    type,
    offer,
    paste,
    press,
    verdict,
    preview,
    window,
    printer,
    save,
  } = g;
  await opened("family", 0, "company", { permitLine: "" });
  assert.match(dialog.innerHTML, /Use a UTC listing/);
  assert.match(dialog.innerHTML, /Read a WA permit line/);
  assert.match(dialog.innerHTML, /name="resolveConcerns"/);
  await type("phoneOffered", "206 555 0138");
  await type("authority", "carrier_active");
  await type("result", "matched");
  await type("callback", "confirmed");
  await type("resolveConcerns", true);
  const before = root.innerHTML;
  const id = await offer(familyUTC);
  assert.equal(g.reads(), 1);
  assert.match(preview(), /Example North Moving/);
  assert.match(preview(), /HG00061/);
  assert.match(preview(), /206-555-0138/);
  assert.doesNotMatch(preview(), /<a |tel:|href=/);
  assert.match(verdict(), /Fill 3 blanks/);
  assert.match(verdict(), /name, registration and office phone/);
  assert.deepEqual(form.values, {
    registeredName: "",
    registration: "",
    phoneOffered: "206 555 0138",
    phoneListed: "",
    authority: "unclear",
    callback: "unanswered",
    result: "unresolved",
    permitLine: "",
  });
  await paste("ignored");
  assert.equal(g.reads(), 1);
  await save();
  assert.equal(dialog.open, true);
  assert.equal(root.innerHTML, before);
  assert.match(find("directory-status").textContent, /before saving/);
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /North Moving|HG00061|555|Pine room|Marker|9807643/);
  await window.send("afterprint");
  await type("directory-phone", false);
  assert.match(verdict(), /Fill 2 blanks/);
  assert.match(verdict(), /name and registration/);
  await type("directory-phone", true);
  await press("useListingFields", id, true);
  assert.equal(form.values.registration, "");
  await press("useListingFields", id);
  assert.equal(preview(), "");
  assert.match(find("directory-status").textContent, /3 fields filled/);
  assert.equal(form.values.registeredName, "Example North Moving");
  assert.equal(form.values.registration, "HG00061");
  assert.equal(form.values.phoneListed, "206-555-0138");
  assert.deepEqual(
    [form.values.authority, form.values.callback, form.values.result],
    ["unclear", "unanswered", "unresolved"],
  );
  await type("authority", "carrier_active");
  await type("result", "matched");
  await type("callback", "confirmed");
  await type("resolveConcerns", true);
  await type("registeredName", "Example North Moving ");
  await type("registeredName", "Example North Moving");
  assert.equal(form.values.resolveConcerns, undefined);
  assert.deepEqual(
    [form.values.authority, form.values.callback, form.values.result],
    ["unclear", "unanswered", "unresolved"],
  );
  await type("authority", "carrier_active");
  await type("result", "matched");
  await type("callback", "confirmed");
  await save();
  assert.equal(dialog.open, false, g.error.textContent);
  assert.match(root.innerHTML, /office you called disputed/);
  assert.doesNotMatch(root.innerHTML, /555-0138|555 0138|Marker|9807643/);
  assert.equal(g.files.length, 0);
});

test("failed and restricted UTC copies cannot be replaced, saved, printed, applied from stale controls or silently dropped into the sheet", async () => {
  const g = recordedGuide();
  const {
    form,
    root,
    dialog,
    opened,
    find,
    type,
    offer,
    paste,
    press,
    verdict,
    preview,
    save,
    window,
  } = g;
  await opened("delivery", 0, "company", {
    permitLine: "",
    registeredName: "Manual entry",
    callback: "denied",
    result: "discrepancy",
    authority: "restricted",
  });
  const before = root.innerHTML;
  const source = familyUTC
    .replace("Example North Moving", "Fictional Ferry")
    .replace("HG00061", "HG00026");
  const control = find("directory-control");
  await paste(source);
  assert.equal(g.reads(), 0);
  control.open = true;
  for (const key of ["drop", "beforeinput", "input"]) {
    find("directory-input").value = "unreviewed";
    assert.equal(await paste(source, key), true);
    assert.equal(find("directory-input").value, "");
    assert.equal(g.reads(), 0);
    assert.equal(preview(), "");
  }
  const restricted = await offer(source.replace("|Active|9807643", "|Suspended|9807643"));
  assert.match(verdict(), /restriction/);
  assert.equal(find("directory-option").hidden, true);
  assert.match(find("directory-hold").innerHTML, /restriction/);
  assert.equal(form.querySelector('button[type="submit"]').textContent, "Review copy");
  assert.doesNotMatch(verdict(), /useListingFields/);
  await paste(source);
  await press("useListingFields", restricted);
  await save();
  assert.match(verdict(), /restriction/);
  assert.equal(root.innerHTML, before);
  assert.match(find("directory-status").textContent, /confirmed a restriction/);
  assert.equal(g.reads(), 1);
  await press("removeListingFields", restricted);
  assert.equal(g.focused.at(-1), "summary");
  assert.equal(form.querySelector('button[type="submit"]').textContent, "Keep my check");
  for (const malformed of [
    "",
    new Error("paste denied"),
    "personal-phrase".repeat(1600),
    `${source}\n${source}`,
  ]) {
    const id = await offer(malformed);
    assert.doesNotMatch(preview(), /personal-phrase|denied|Fictional Ferry/);
    assert.match(verdict(), /one complete listing/);
    await save();
    assert.equal(root.innerHTML, before);
    await press("removeListingFields", id);
  }
  assert.equal(form.values.registeredName, "Manual entry");
  const valid = await offer(source);
  assert.match(verdict(), /name you entered differs/);
  await press("removeListingFields", restricted);
  assert.match(preview(), /Fictional Ferry/);
  await type("registeredName", "Fictional  Ferry");
  assert.match(verdict(), /Fill 1 blank/);
  await type("permitLine", source.split("\n").at(-1));
  assert.match(verdict(), /single permit line/);
  await press("usePermit", "");
  assert.equal(form.values.registration, "");
  await type("permitLine", "");
  form.values.registration = "HG00027";
  await press("useListingFields", valid);
  assert.match(verdict(), /registration you entered differs/);
  assert.equal(form.values.registration, "HG00027");
  await type("registration", "");
  await press("useListingFields", valid);
  assert.equal(form.values.registration, "HG00026");
  assert.equal(form.values.registeredName, "Fictional  Ferry");
  assert.equal(form.values.phoneListed, "");
  assert.deepEqual(
    [form.values.authority, form.values.callback, form.values.result],
    ["restricted", "denied", "discrepancy"],
  );
  await type("registration", "");
  await press("useListingFields", valid);
  assert.equal(form.values.registration, "");
  await dialog.send("cancel");
  assert.equal(dialog.open, false);
  assert.equal(root.innerHTML, before);
  assert.equal(await window.send("beforeunload"), false);
});

test("a recorded FMCSA paste never supplies the carrier’s paperwork and the downloaded check omits both phone digits and the second document", async () => {
  const g = recordedGuide();
  const {
    form,
    dialog,
    opened,
    type,
    offer,
    press,
    verdict,
    preview,
    save,
    root,
    click,
    files,
    submit,
    error,
  } = g;
  const id = await opened("bids", "a028d99d-9532-41f0-a3aa-000000000008", "carrier", {
    carrierPaper: "",
    phoneOffered: "206.555.0138",
  });
  assert.match(dialog.innerHTML, /Use an FMCSA listing/);
  assert.doesNotMatch(dialog.innerHTML, /Use a UTC listing|Read a WA permit/);
  assert.match(dialog.innerHTML, /Number on the carrier’s paperwork/);
  const copy = await offer(carrierUS.replace("12/12/2026", "3/4/2001"));
  assert.match(preview(), /March 4, 2001/);
  assert.match(preview(), /USDOT 0000004/);
  assert.match(verdict(), /written number/);
  await type("carrierPaper", "US DOT 000004");
  assert.match(verdict(), /number on the paperwork differs/);
  await press("useListingFields", copy);
  assert.equal(form.values.registration, "");
  await type("carrierPaper", "");
  await press("useListingFields", copy);
  assert.equal(form.values.registration, "USDOT 0000004");
  assert.equal(form.values.carrierPaper, "");
  assert.match(g.find("directory-status").textContent, /own document/);
  assert.equal(form.values.phoneOffered, "206.555.0138");
  assert.equal(form.values.phoneListed, "(206)555-0138");
  await type("result", "matched");
  await save();
  assert.equal(dialog.open, true);
  assert.match(error.textContent, /carrier’s number|paperwork/);
  await type("carrierPaper", "US DOT-0000004");
  await type("authority", "carrier_active");
  await type("callback", "confirmed");
  await type("result", "matched");
  await type("resolveConcerns", true);
  await save();
  assert.equal(dialog.open, false, error.textContent);
  assert.doesNotMatch(root.innerHTML, /206.555.0138|US DOT-0000004|0119|1010101/);
  await click("save");
  await submit(password, password);
  await submit();
  assert.equal(files.length, 1);
  const bytes = new Uint8Array(await files[0].arrayBuffer());
  const book = await Locked.unlock(Locked.inspect(bytes), password);
  assert.equal(book.demo, true);
  const row = book.checks.at(-1);
  assert.deepEqual(
    [row.subject, row.offerId, row.registration, row.registeredName, row.result],
    ["carrier", id, "USDOT 0000004", "Fictional Ferry", "matched"],
  );
  const { inquiry } = book.worksheets.calls.find((r) => r.checkId === row.id);
  assert.equal(inquiry.phone, "same");
  assert.doesNotMatch(
    JSON.stringify(book),
    /"stamp"|March 4, 2001|3\/4\/2001|2001-03-04|The data is from/,
  );
  assert.doesNotMatch(
    JSON.stringify(book),
    /206.555|US DOT-0000004|555.0138|555.0119|1010101|EXAMPLE WAY|directory-|carrierPaper|carrierNumberMatched|includePhone|listing-paste/i,
  );
  const reopened = recordedGuide();
  await reopened.select(files[0]);
  await reopened.submit(password);
  await reopened.submit();
  await reopened.click("nav", "movers");
  assert.match(reopened.root.innerHTML, /office you called disputed/);
  assert.match(reopened.root.innerHTML, /Recheck imported notes/);
});

test("a pasted office number that disagrees stays an alert when the name and registration match", async () => {
  const g = recordedGuide();
  const { form, dialog, opened, type, offer, press, verdict, save, root, click, files, submit } = g;
  await opened("delivery", 0, "company", { phoneOffered: "2065550139" });
  const source = familyUTC
    .replace("Example North Moving", "Fictional Ferry")
    .replace("HG00061", "HG00026");
  const id = await offer(source);
  assert.match(verdict(), /phone on the offer differs/);
  await type("directory-phone", false);
  assert.match(verdict(), /Include the listed phone/);
  assert.equal(g.find("directory-option").hidden, false);
  assert.doesNotMatch(verdict(), /Fill 2/);
  await press("useListingFields", id);
  assert.equal(form.values.registration, "");
  await type("directory-phone", true);
  await press("useListingFields", id);
  await type("authority", "carrier_active");
  await type("result", "matched");
  await type("callback", "confirmed");
  await save();
  assert.equal(dialog.open, false, g.error.textContent);
  assert.match(root.innerHTML, /offered phone differs/);
  assert.match(root.innerHTML, /Check the discrepancy/);
  assert.doesNotMatch(root.innerHTML, /555.0138|5550139/);
  await click("save");
  await submit(password, password);
  await submit();
  const copy = await Locked.unlock(
    Locked.inspect(new Uint8Array(await files[0].arrayBuffer())),
    password,
  );
  assert.equal(copy.worksheets.calls.at(-1).inquiry.phone, "different");
  assert.equal(copy.checks.at(-1).result, "matched");
  assert.doesNotMatch(
    JSON.stringify(copy),
    /555.?013[89]|marker|Brisa|9807643|Office phone|directory-/i,
  );
});

test("temporary and recorded directory records never flow between one another, offers, sessions or pages", async () => {
  const g = recordedGuide();
  const { form, dialog, window, offer, opened, click, start, save, paste, find, printer } = g;
  async function privateCheck() {
    await click("checkMover");
    start();
    for (const [name, value] of [
      ["route", "wa"],
      ["role", "carrier"],
    ])
      await dialog.send("input", { name, value, type: "radio", checked: true, form });
    await save();
    assert.match(dialog.innerHTML, /listing-paste/);
    assert.doesNotMatch(
      dialog.innerHTML,
      /directory-input|555-0138|Río|Example North Moving|HG00061/,
    );
  }
  await privateCheck();
  find("listing-control").open = true;
  await paste(sampleRecords.wa, "paste", find("listing-paste"));
  assert.match(find("listing-preview").innerHTML, /Río/);
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /Río|555-0138|HG000719/);
  await window.send("afterprint");
  await dialog.send("cancel");
  await opened();
  assert.doesNotMatch(dialog.innerHTML, /Río|HG000719|206-555/);
  await offer(familyUTC);
  await dialog.send("cancel");
  await privateCheck();
  await dialog.send("cancel");
  await opened(null);
  await offer(familyUTC);
  await window.send("pagehide");
  assert.equal(dialog.open, false);
  assert.equal(dialog.innerHTML, "");
  assert.equal(g.files.length, 0);
});

test("a directory paste before typing an offered number explains both ways to proceed", async () => {
  const g = recordedGuide();
  await g.opened();
  const id = await g.offer(familyUTC);
  assert.match(g.verdict(), /Fill 2 blanks/);
  await g.type("directory-phone", true);
  await g.press("useListingFields", id);
  assert.match(
    g.find("directory-status").textContent,
    /Enter the phone on the offer or clear the independent number/,
  );
  assert.match(g.find("phoneHint").textContent, /Enter the phone on the offer/);
  await g.type("phoneOffered", "206");
  assert.equal(g.find("directory-status").textContent, "");
  assert.match(g.find("phoneHint").textContent, /Check the phone on the offer/);
  await g.type("phoneOffered", "2065550138");
  assert.equal(g.find("phoneHint").textContent, "Same phone number");
  await g.type("phoneListed", "");
  assert.match(g.find("phoneHint").textContent, /Enter the independent number/);
  await g.type("phoneOffered", "");
  assert.equal(g.find("phoneHint").textContent, "Phone not compared");
  await g.dialog.send("cancel");
  assert.equal(g.dialog.open, false);
});

test("keyboard decisions in the shipped guide keep the same exact sticker, focus and unfinished count", async () => {
  const {
    root,
    dialog,
    document,
    window,
    error,
    crewForm,
    select,
    submit,
    click,
    active,
    controls,
    files,
  } = truckGuide();
  let b = apply(blank(), "list", {
    lines: "Room,Item,Quantity,Type,Plan\nDen,Lamps,2,Item,Move\nHall,Rug,1,Item,Move",
  });
  const id = b.items[0].id;
  b = apply(b, "stickers", { codes: "B-003", confirmed: true }, id);
  b = apply(b, "observe", { time: "2027-02-15T16:55", kept: true }, id, "pickup");
  b = apply(b, "stage", { stage: "delivery" });
  await select(new File([serialize(b)], "separate.json"));
  await submit();
  await click("nav", "items");
  const field = (key) => controls()[`#home-${key}`];
  const check = async (values) => {
    crewForm.values = values;
    await document.send("submit", crewForm);
  };
  const count = { hidden: true },
    confirmed = { checked: true };
  crewForm.elements = { confirmed };
  crewForm.querySelector = (key) => (key === "#personal-count" ? count : null);
  dialog.contains = (element) => element === crewForm;
  field("sticker").checked = true;
  await root.send("input", field("sticker"));
  field("search").value = "B-003";
  await root.send("input", field("search"));
  const results = () => field("results").innerHTML;
  assert.match(results(), /Kept off the load/);
  assert.doesNotMatch(results(), /Rug|Check delivery/);
  const open = () => click("separate", id, "items");
  await click("separate", id, "truck");
  assert.equal(dialog.open, false);
  root.contains = () => false;
  await open();
  assert.equal(dialog.open, false);
  root.contains = () => true;
  for (const state of [
    { hidden: true },
    { parentElement: { hidden: true } },
    { parentElement: { inert: true } },
    { disabled: true },
    { isConnected: false },
    { checkVisibility: () => false },
  ]) {
    let moved = false;
    const trigger = {
      dataset: { act: "separate", id, extra: "items" },
      focus() {
        moved = true;
      },
      ...state,
    };
    await document.send("click", { closest: () => trigger });
    assert.equal(dialog.open, false, "a hidden or inactive control cannot open the editor");
    assert.equal(moved, false);
  }
  await open();
  assert.match(dialog.innerHTML, /Lamps × 2/);
  assert.match(dialog.innerHTML, /id="personal-count" hidden/);
  await check({ confirmed: "on" });
  assert.match(error.textContent, /Choose a current option/);
  const choose = async (name, value) =>
    dialog.send("input", { name, value, form: crewForm, closest: () => null });
  await choose("choice", "here");
  assert.equal(confirmed.checked, false);
  assert.equal(count.hidden, false);
  confirmed.checked = true;
  await choose("choice", "shipment");
  assert.equal(confirmed.checked, false);
  assert.equal(count.hidden, true);
  await choose("choice", "here");
  await check({ choice: "here", count: "1", confirmed: "on" });
  assert.match(error.textContent, /exactly 2/);
  window.confirm = () => false;
  await dialog.send("cancel");
  assert.equal(dialog.open, true);
  window.confirm = () => true;
  await dialog.send("cancel");
  assert.equal(dialog.open, false);
  assert.equal(await window.send("beforeunload"), false);
  assert.match(results(), /Kept off the load/);
  await open();
  await choose("choice", "here");
  confirmed.checked = true;
  await choose("count", "2");
  assert.equal(confirmed.checked, false);
  await check({ choice: "here", count: "2" });
  assert.match(error.textContent, /Confirm/);
  dialog.contains = () => false;
  await check({ choice: "here", count: "2", confirmed: "on" });
  assert.match(error.textContent, /move changed/);
  dialog.contains = (el) => el === crewForm;
  crewForm.hidden = true;
  await check({ choice: "here", count: "2", confirmed: "on" });
  assert.equal(dialog.open, true);
  assert.match(error.textContent, /move changed/);
  crewForm.hidden = false;
  count.hidden = true;
  await check({ choice: "here", count: "2", confirmed: "on" });
  assert.equal(dialog.open, true);
  assert.match(error.textContent, /count/i);
  count.hidden = false;
  await check({ choice: "here", count: "2", confirmed: "on" });
  assert.equal(dialog.open, false, error.textContent);
  assert.equal(active.at(-1), `home-${id}`);
  assert.equal(field("search").value, "B-003");
  assert.equal(field("sticker").checked, true);
  assert.match(results(), /Brought home separately/);
  assert.doesNotMatch(results(), /Rug|Received at delivery/);
  assert.equal(files.length, 0);
  await open();
  assert.match(dialog.innerHTML, /Withdraw my home check/);
  await check({ choice: "apart", confirmed: "on" });
  assert.equal(active.at(-1), `unpack-${id}`);
  assert.match(results(), /Kept off the load/);
  await click("homeTruck");
  assert.match(root.innerHTML, /0 of 1 received/);
  await click("separate", id, "truck");
  assert.match(dialog.innerHTML, /Change the shipment total from 1 to 3/);
  await check({ choice: "shipment", confirmed: "on" });
  assert.equal(dialog.open, false);
  assert.match(root.innerHTML, /0 of 3 received/);
  assert.match(root.innerHTML, /3 unchecked/);
  assert.equal(files.length, 0);
});

test("the household and truck filters find separate arrivals plus pickup conflicts and never change totals", async () => {
  const { root, document, click, controls, visible, active, crewForm, dialog, select, submit } =
    truckGuide();
  const bytes = readFileSync(
    new URL("../../schemas/vectors/seattle-off-load.json", import.meta.url),
  );
  const { items } = parseBytes(bytes);
  const [camera, lamps, box, chairs, , rug] = items;
  await select(new File([bytes], "kept items.json"));
  await submit();
  await click("nav", "truck");
  await click("mode", "delivery");
  const truck = () => visible().map((x) => x.dataset.findId);
  const toggle = async (id, on = true) => {
    const el = controls()[`#${id}`];
    assert.ok(el, id);
    el.checked = on;
    await root.send("input", el);
  };
  assert.match(root.innerHTML, /3 of 6 received/);
  await toggle("offload-pieces");
  assert.deepEqual(new Set(truck()), new Set([camera.id, lamps.id, box.id, rug.id]));
  assert.match(controls()["#piece-results"].textContent, /4 of 6 lines · 5 pieces/);
  await toggle("pending-pieces");
  assert.equal(controls()["#offload-pieces"].checked, false);
  assert.deepEqual(new Set(truck()), new Set([chairs.id, rug.id]));
  await toggle("offload-pieces");
  assert.equal(controls()["#pending-pieces"].checked, false);
  await click("mode", "pickup");
  assert.equal(controls()["#offload-pieces"].checked, true);
  assert.equal(truck().length, 4);
  await click("resetFind");
  assert.equal(controls()["#offload-pieces"].checked, false);
  assert.equal(truck().length, 6);
  await click("nav", "items");
  const home = () => controls()["#home-results"].innerHTML;
  await toggle("home-offload");
  assert.match(home(), /Wool rug|Rug/);
  assert.match(home(), /Camera/);
  assert.match(home(), /Records/);
  assert.match(home(), /Reading room/);
  assert.doesNotMatch(home(), /Chairs|Desk|Photo studio/);
  await toggle("home-sticker");
  const search = controls()["#home-search"];
  search.value = "B-003";
  await root.send("input", search);
  assert.match(home(), /Lamps/);
  assert.doesNotMatch(home(), /Rug|Camera|Desk/);
  await click("separate", lamps.id, "items");
  dialog.contains = (el) => el === crewForm;
  crewForm.values = { choice: "shipment", confirmed: "on" };
  await document.send("submit", crewForm);
  assert.equal(dialog.open, false);
  assert.equal(controls()["#home-offload"].checked, false);
  assert.equal(controls()["#home-search"].value, "B-003");
  assert.equal(active.at(-1), `unpack-${lamps.id}`);
  assert.match(home(), /Lamps/);
  assert.doesNotMatch(home(), /Reading room/);
  await toggle("home-offload");
  assert.match(home(), /No matching off-load/);
  await click("homeClear");
  assert.equal(controls()["#home-offload"].checked, false);
  assert.equal(controls()["#home-sticker"].checked, false);
  assert.match(home(), /Chairs/);
  await click("homeTruck");
  assert.match(root.innerHTML, /3 of 8 received/);
  assert.equal(controls()["#offload-pieces"].checked, false);
});

function overnightGuide() {
  const app = guide();
  app.root.contains = () => true;
  const { window, document, dialog, printer } = app;
  const control = surface(),
    urgent = document.querySelector("#truck-help");
  const track = aidAdapter(urgent);
  const fields = { "#night-count": surface(), "#night-jump": surface(), "#night-finish": control };
  const original = dialog.querySelector;
  dialog.querySelector = (name) => fields[name] ?? original(name);
  dialog.contains = (el) => dialog.open && !el.detached;
  control.dataset = { act: "nightFinish" };
  control.disabled = true;
  const finish = () => document.send("click", { closest: () => control });
  const choose = async (key, checked = true) => {
    const el = { id: `night-${key}`, dataset: { night: key }, type: "checkbox", checked };
    await dialog.send("input", el);
    await dialog.send("change", el);
  };
  const prints = [];
  window.print = () => prints.push(printer.innerHTML);
  return { ...app, urgent, track, choose, control, finish, fields, prints };
}

test("overnight with no file keeps Spanish checks during urgent help and printing. Closing clears them", async () => {
  const {
    dialog,
    root,
    click,
    document,
    choose,
    window,
    printer,
    urgent,
    track,
    prints,
    fields,
    files,
  } = overnightGuide();
  const initial = root.innerHTML;
  assert.match(initial, /data-act="essentials" data-id="" data-extra="es"/);
  await click("essentials", "", "es");
  assert.equal(dialog.lang, "es");
  assert.match(dialog.innerHTML, /La primera noche/);
  assert.doesNotMatch(dialog.innerHTML, /<form|type="submit"|name=|id="night-finish"| checked/);
  await choose("entryKeys");
  assert.match(fields["#night-count"].textContent, /1 de 6/);
  await click("contacts", "es");
  assert.equal(urgent.open, true);
  assert.doesNotMatch(urgent.innerHTML, /data-aid="truck"/);
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /night-paper|entryKeys|Mi bolso/);
  await window.send("afterprint");
  await track.tap("close");
  assert.equal(dialog.open, true);
  await click("nightStep", "lang");
  assert.equal(dialog.lang, "en");
  assert.match(dialog.innerHTML, /data-night="entryKeys"[^>]+checked/);
  await click("nightStep", "leave");
  await dialog.send("change", { id: "night-method", value: "rental" });
  assert.match(dialog.innerHTML, /rental agreement/);
  assert.doesNotMatch(dialog.innerHTML, /bill of lading/);
  await click("nightStep", "lang");
  await click("nightPrint");
  assert.equal(prints.length, 1);
  assert.match(prints[0], /Último repaso/);
  assert.doesNotMatch(prints[0], /<input|checked|data-night/);
  assert.equal(printer.innerHTML, "");
  await document.send("submit", { id: "modal" });
  assert.equal(dialog.open, true);
  await click("close");
  assert.equal(root.innerHTML, initial);
  await click("essentials", "", "es");
  assert.doesNotMatch(dialog.innerHTML, / checked/);
  assert.equal(files.length, 0);
});

test("overnight in a real move saves only an explicit checked bag and returns to the same move", async () => {
  const {
    root,
    dialog,
    click,
    document,
    select,
    submit,
    choose,
    control,
    finish,
    error,
    files,
    window,
    printer,
  } = overnightGuide();
  const input = new File(
    [readFileSync(new URL("../../schemas/fixtures/SeattleGuide/example.json", import.meta.url))],
    "practice.json",
  );
  const before = parseBytes(new Uint8Array(await input.arrayBuffer()));
  await select(input);
  await submit();
  await click("nav", "truck");
  const same = root.innerHTML;
  assert.match(same, /data-act="essentials"/);
  await click("essentials", "", "en");
  assert.match(dialog.innerHTML, /aria-pressed="true">\s*<span>Tonight/);
  await click("nightStep", "leave");
  assert.match(dialog.innerHTML, /Dining room/);
  await choose("room-0");
  await window.send("beforeprint");
  assert.match(printer.innerHTML, /night-paper/);
  assert.doesNotMatch(printer.innerHTML, /Dining room|Kitchen|Seattle|2027|checked/);
  await window.send("afterprint");
  await click("close");
  assert.equal(root.innerHTML, same);
  await click("nav", "plan");
  assert.match(root.innerHTML, /data-act="essentials" data-id="bag"/);
  await click("essentials", "bag", "en");
  assert.match(dialog.innerHTML, /id="night-finish"[^>]+disabled/);
  const keys = [...dialog.innerHTML.matchAll(/data-night="([^"]+)"/g)].map((m) => m[1]);
  assert.equal(keys.length, 6);
  await finish();
  assert.equal(dialog.open, true);
  for (const k of keys) await choose(k);
  assert.equal(control.disabled, false);
  await choose(keys[1], false);
  assert.equal(control.disabled, true);
  await choose(keys[1]);
  await document.send("submit", { id: "modal" });
  assert.equal(dialog.open, true);
  control.hidden = true;
  await finish();
  assert.equal(dialog.open, true);
  control.hidden = false;
  await finish();
  assert.equal(dialog.open, false, error.textContent);
  assert.match(root.innerHTML, /data-task="essentials"[^>]+checked/);
  await finish();
  await click("essentials", "bag", "es");
  assert.doesNotMatch(dialog.innerHTML, /id="night-finish"| checked/);
  assert.match(dialog.innerHTML, /recordatorio del bolso ya/);
  await click("close");
  await click("save");
  await click("plainCopy");
  await submit();
  assert.equal(files.length, 1);
  const after = parseBytes(new Uint8Array(await files[0].arrayBuffer()));
  assert.deepEqual({ ...after, done: before.done }, before);
  assert.deepEqual(after.done, [...before.done, "essentials"]);
});

function publicMailGuide() {
  const app = guide(),
    { dialog, document, window, printer } = app,
    fields = {};
  app.root.contains = () => true;
  dialog.contains = (el) => dialog.open && !el.detached;
  for (const suffix of [
    "save",
    "count",
    "concern",
    "safety",
    "agencies",
    "response-household",
    "response-duration",
    "response-licensing",
    "status-post",
    "status-senders",
    "status-records",
    "answer-household-stay",
    "household-single",
    "household-stay",
    "mark-post",
    "licensing-current",
  ])
    fields[`#mail-${suffix}`] = surface();
  const base = dialog.querySelector;
  dialog.querySelector = (k) => fields[k] ?? base(k);
  const control = fields["#mail-save"];
  control.dataset = { act: "mailSave" };
  control.disabled = true;
  const save = () => document.send("click", { closest: () => control });
  const mark = async (key, checked = true, kind = "review", detached = false) => {
    const id = kind === "sender" ? "sender" : "mark";
    const el = {
      type: "checkbox",
      id: `mail-${id}-${key}`,
      dataset: { [kind]: key },
      checked,
      detached,
    };
    await dialog.send("input", el);
    await dialog.send("change", el);
  };
  const answer = (key, value) =>
    dialog.send("change", {
      type: "radio",
      id: `mail-${key}-${value}`,
      dataset: { choice: key },
      value,
      checked: true,
    });
  const prints = [];
  window.print = () => prints.push(printer.innerHTML);
  return { ...app, control, fields, save, answer, mark, prints };
}
test("mail guide before setup, safety and charge paths, no submission from keyboard and blank Spanish print", async () => {
  const { root, window, document, dialog, click, answer, fields, files, prints, printer } =
    publicMailGuide();
  const initial = root.innerHTML;
  assert.match(initial, /data-act="mailOpen" data-id="" data-extra="es"/);
  await click("mailOpen", "", "es");
  assert.equal(dialog.lang, "es");
  assert.match(dialog.innerHTML, /Correo y cambio de dirección/);
  assert.doesNotMatch(dialog.innerHTML, /<form|type="submit"|id="mail-save"/);
  assert.match(dialog.innerHTML, /data-id="to-household"/);
  assert.match(dialog.innerHTML, /data-id="to-duration"/);
  assert.doesNotMatch(dialog.innerHTML, /data-id="to-licensing"/);
  const focused = [];
  for (const id of ["household-single", "household-stay", "mark-post", "licensing-current"])
    fields[`#mail-${id}`].focus = () => focused.push(id);
  await click("mailGo", "to-household");
  await click("mailGo", "to-licensing");
  await answer("household", "stay");
  await click("mailGo", "to-household");
  await click("mailGo", "to-reviewMark");
  assert.deepEqual(focused, ["household-single", "household-stay", "mark-post"]);
  assert.match(fields["#mail-response-household"].textContent, /Individual/);
  assert.equal(fields["#mail-answer-household-stay"].hidden, false);
  await click("mailGo", "safety");
  assert.match(dialog.innerHTML, /ACP/);
  assert.doesNotMatch(dialog.innerHTML, /www\.usps\.com|id="mail-save"/);
  await window.send("beforeprint");
  assert.match(printer.innerHTML, /mail-paper/);
  assert.doesNotMatch(printer.innerHTML, /ACP|PMB|<input| checked/);
  await window.send("afterprint");
  await click("mailGo", "back");
  assert.match(dialog.innerHTML, /id="mail-household-stay"[^>]+ checked/);
  await click("mailGo", "concern");
  assert.match(dialog.innerHTML, /1-877-876-2455/);
  assert.match(dialog.innerHTML, /1-800-275-8777/);
  await click("mailGo", "language");
  assert.match(dialog.innerHTML, /Contact the issuer|contact the issuer/);
  await click("mailGo", "back");
  await click("mailGo", "records");
  await answer("licensing", "arriving");
  assert.match(fields["#mail-agencies"].innerHTML, /dol.wa.gov\/moving-washington/);
  await answer("licensing", "other");
  assert.equal(fields["#mail-agencies"].innerHTML, "");
  await click("mailGo", "language");
  await click("mailPrint");
  assert.equal(prints.length, 1);
  assert.match(prints[0], /Avisa directamente/);
  assert.doesNotMatch(prints[0], /ACP|<form|<input|checked|data-review/);
  assert.equal(printer.innerHTML, "");
  await document.send("submit", { id: "modal" });
  assert.equal(dialog.open, true);
  await click("close");
  assert.equal(root.innerHTML, initial);
  await click("mailOpen", "", "es");
  assert.doesNotMatch(dialog.innerHTML, /<input[^>]+checked/);
  await click("close");
  assert.equal(files.length, 0);
});
test("mail guide saves only explicitly chosen steps, verifies the downloaded copy and continues from its first unfinished step", async () => {
  const {
    root,
    window,
    document,
    dialog,
    click,
    save,
    fields,
    answer,
    mark,
    control,
    select,
    submit,
    files,
    error,
  } = publicMailGuide();
  const input = new File(
    [readFileSync(new URL("../../schemas/fixtures/SeattleGuide/example.json", import.meta.url))],
    "practice.json",
  );
  const before = parseBytes(new Uint8Array(await input.arrayBuffer()));
  await select(input);
  await submit();
  await click("nav", "plan");
  const first = root.innerHTML;
  assert.match(first, /data-act="mailOpen"/);
  await click("mailOpen", "", "en");
  assert.match(dialog.innerHTML, /id="mail-save"[^>]+disabled/);
  await answer("household", "different");
  await mark("post", true, "review", true);
  await save();
  assert.equal(dialog.open, true);
  await mark("post");
  assert.equal(control.disabled, false);
  assert.match(fields["#mail-count"].textContent, /1\/3/);
  await click("mailGo", "senders");
  await mark("money", true, "sender");
  await click("mailGo", "concern");
  await click("mailGo", "back");
  assert.match(dialog.innerHTML, /id="mail-sender-money"[^>]+checked/);
  await document.send("submit", { id: "modal" });
  assert.equal(dialog.open, true);
  window.confirm = () => false;
  await click("close");
  assert.equal(dialog.open, true);
  window.confirm = () => true;
  await click("close");
  assert.equal(dialog.open, false);
  assert.equal(root.innerHTML, first);
  await click("mailOpen", "", "es");
  await mark("post");
  await click("mailGo", "records");
  await answer("licensing", "current");
  await mark("records");
  await click("mailGo", "senders");
  await mark("publicMail", true, "sender");
  control.hidden = true;
  await save();
  assert.equal(dialog.open, true);
  control.hidden = false;
  await save();
  assert.equal(dialog.open, false, error.textContent);
  assert.match(root.innerHTML, /2 of 3 reviewed/);
  assert.doesNotMatch(root.innerHTML, /data-task="address"[^>]+checked/);
  await click("save");
  await click("plainCopy");
  await submit();
  assert.equal(files.length, 1);
  const copy = parseBytes(new Uint8Array(await files[0].arrayBuffer()));
  assert.deepEqual(copy, { ...before, mail: ["post", "records"] });
  await click("close");
  await click("mailOpen", "", "en");
  assert.match(dialog.innerHTML, /id="mail-tab-senders"[^>]+aria-pressed="true"/);
  assert.doesNotMatch(dialog.innerHTML, /data-sender="[^"]+"[^>]+checked/);
  await mark("senders");
  await save();
  assert.match(root.innerHTML, /data-task="address"[^>]+checked/);
  await click("mailOpen", "", "en");
  await mark("post", false);
  await save();
  assert.doesNotMatch(root.innerHTML, /data-task="address"[^>]+checked/);
  assert.match(root.innerHTML, /2 of 3 reviewed/);
});

test("B1992 · the guide has no dangling dialog title before a tool opens or after Escape", async () => {
  const starts = Array.from(build().matchAll(/<dialog\b[^>]*>/g), ([tag]) => tag);
  assert.equal(starts.length, 5);
  for (const tag of starts) assert.doesNotMatch(tag, /\baria-labelledby=|\bopen\b/);
  for (const lang of ["en", "es"]) {
    for (const [topic, layer, title] of [
      [null, "layer", "find-heading"],
      ["urgent", "urgent", "truck-title"],
      ["math", "math", "math-title"],
      ["coverage", "loss", "loss-title"],
      ["parking", "dialog", "sheet-title"],
    ]) {
      const h = helpAdapter(guide({ crypto: {} }), surface);
      const target = h[layer];
      const check = () => {
        assert.equal(target.getAttribute("aria-labelledby"), title);
        assert.equal(target.lang, lang);
        assert.equal(target.innerHTML.split(`id="${title}"`).length, 2);
        assert.match(target.innerHTML, new RegExp(`<h2 [^>]*id="${title}"[^>]*>[^<\\s]`));
      };
      let shown = 0;
      const show = target.showModal.bind(target);
      target.showModal = () => {
        check();
        shown++;
        show();
      };
      if (topic === "math")
        target.querySelector = (sel) => (sel === "#math-form" ? h.priceForm : surface());
      await h.open(lang);
      if (topic) {
        await h.tap("topic", topic);
        assert.equal(h.layer.getAttribute("aria-labelledby"), null);
      }
      assert.equal(shown, 1);
      assert.equal(target.open, true);
      check();
      await target.send("cancel");
      assert.equal(target.open, false);
      assert.equal(target.innerHTML, "");
      assert.equal(target.getAttribute("aria-labelledby"), null);
      assert.equal(h.files.length, 0);
    }
  }
});

test("B1497–1503, B1536–1538 • every help topic in the packaged file opens its own screen in the selected language", async () => {
  const screens = {
    urgent: /id="truck-title"/,
    weight: /data-act="weightStep"/,
    claims: /data-act="claimStep"/,
    company: /class="verify"/,
    math: /id="math-title"/,
    rate: /id="rate-result"/,
    coverage: /id="loss-guide"/,
    mail: /data-act="mailGo"/,
    utility: /data-act="utilitiesAction"/,
    inspect: /data-act="visit"/,
    refund: /data-act="depositPage"/,
    housing: /data-act="rentPage"/,
    overnight: /data-act="nightStep"/,
    parking: /data-act="parkingLanguage"/,
    packing: /data-act="packLanguage"/,
    cleanout: /data-act="clean"/,
    trips: /id="drive-result"/,
  };
  const failures = [];
  for (const l of ["en", "es"])
    for (const [key, check] of Object.entries(screens)) {
      const h = helpAdapter(guide({ crypto: {} }), surface);
      const previous = h.root.innerHTML;
      const start = await h.open(l);
      assert.equal(h.focus(), h.field());
      assert.equal(h.layer.lang, l);
      assert.equal(h.layer.open, true);
      assert.equal(h.layer.getAttribute("aria-labelledby"), "find-heading");
      assert.deepEqual(h.controlsByKey(), Object.keys(screens));
      await h.tap("topic", key);
      const destination = { urgent: h.urgent, math: h.math, coverage: h.loss }[key] ?? h.dialog;
      assert.equal(h.layer.open, false);
      assert.equal(h.layer.innerHTML, "");
      assert.equal(h.layer.getAttribute("aria-labelledby"), null);
      const title =
        { urgent: "truck-title", math: "math-title", coverage: "loss-title" }[key] ?? "sheet-title";
      assert.equal(destination.getAttribute("aria-labelledby"), title);
      assert.equal(destination.innerHTML.split(`id="${title}"`).length, 2);
      assert.equal(h.focus(), start);
      assert.equal(h.root.innerHTML, previous);
      assert.equal(h.files.length, 0);
      const expected = l;
      if (!destination.open || !check.test(destination.innerHTML) || destination.lang !== expected)
        failures.push([
          key,
          l,
          destination.open,
          destination.lang,
          h.error.textContent,
          destination.innerHTML.match(/<h2.*?<\/h2>/)?.[0]?.slice(0, 110),
        ]);
    }
  assert.deepEqual(failures, []);
});
test("B1517–1525 • focus a topic without opening, switch languages, reject stale, edited and synthetic buttons", async () => {
  const h = helpAdapter(guide(), surface);
  h.setup.values = {
    method: "professional",
    fromCity: "Coriander Quartz",
    toCity: "Bellevue",
    pickup: "2027-09-01",
  };
  const before = structuredClone(h.setup.values);
  const opener = await h.open("en");
  const initial = h.field();
  const stale = h.button("topic", "mail");
  await h.type("No me llega el correo");
  assert.equal(h.focus(), h.field());
  assert.match(h.status.textContent, /matching topic/i);
  assert.equal(await h.key({ isComposing: true }), false);
  assert.equal(h.focus(), initial);
  assert.equal(await h.key({ repeat: true }), true);
  assert.equal(h.focus(), initial);
  assert.equal(await h.key(), true);
  assert.equal(h.focus(), h.button("topic", "mail"));
  assert.ok(!h.dialog.open);
  const old = h.focus();
  await h.tap("language");
  assert.equal(initial.value, "");
  assert.equal(h.field().value, "No me llega el correo");
  assert.equal(h.layer.lang, "es");
  assert.equal(h.focus(), h.field());
  assert.doesNotMatch(h.status.textContent, /correo|Coriander/);
  assert.doesNotMatch(h.list.innerHTML, /me llega el|Coriander/);
  await h.layer.send("click", old);
  await h.layer.send("click", stale);
  const tampered = h.button("topic", "mail");
  tampered.dataset.guide = "urgent";
  await h.layer.send("click", tampered);
  assert.ok(h.layer.open && !h.urgent.open && !h.dialog.open);
  await h.tap("clear");
  assert.equal(h.field().value, "");
  assert.equal(h.controlsByKey().length, 17);
  await h.type("Coriander Quartz <img onerror=alert(1)>");
  assert.doesNotMatch(h.status.textContent + h.list.innerHTML, /Coriander|onerror|alert\(1\)/);
  assert.match(h.status.textContent, /No hay/);
  await h.key();
  assert.equal(h.focus(), h.button("browse"));
  assert.deepEqual(h.controlsByKey(), ["urgent"]);
  await h.tap("browse");
  assert.equal(h.focus(), h.field());
  await h.type("x".repeat(161));
  assert.match(h.status.textContent, /160/);
  assert.equal(h.field().value, "");
  await h.tap("language");
  assert.match(h.status.textContent, /160/);
  await h.type("correo");
  const current = h.field();
  const fresh = h.button("topic", "mail");
  await h.tap("exit");
  assert.equal(h.focus(), opener);
  assert.equal(current.value, "");
  assert.equal(h.list.innerHTML, "");
  await h.open("es");
  assert.equal(h.field().value, "");
  await h.layer.send("click", fresh);
  assert.ok(h.layer.open && !h.dialog.open);
  await h.type("mail");
  await h.tap("topic", "mail");
  assert.equal(h.dialog.lang, "es");
  assert.match(h.dialog.innerHTML, /data-act="mailGo"/);
  assert.deepEqual(h.setup.values, before);
  assert.equal(h.files.length, 0);
});

test("B1498, B1524–1527, B1533 • search and printing leave a protected household in its original tab", async () => {
  const h = helpAdapter(guide(), surface);
  await h.select(known);
  await h.submit(password);
  await h.submit();
  await h.click("nav", "money");
  const previous = h.root.innerHTML;
  const before = h.document.title;
  assert.match(before, /Money/);
  h.printer.innerHTML = "Previously printed Cormorant Ridge";
  const start = await h.open("en");
  assert.equal(h.printer.innerHTML, "");
  await h.type("SecretQuartz076");
  assert.equal(h.focus(), h.field());
  assert.match(h.status.textContent, /No matching/);
  assert.doesNotMatch(h.list.innerHTML + h.layer.innerHTML, /SecretQuartz076|Tacoma/);
  await h.window.send("beforeprint");
  assert.match(h.printer.innerHTML, /pocket checklist/);
  assert.doesNotMatch(h.printer.innerHTML, /SecretQuartz076|Tacoma|7,250|Cormorant Ridge/);
  await h.window.send("afterprint");
  await h.type("SecretQuartz076 mail");
  assert.match(h.list.innerHTML, /Can use this move/);
  await h.click("tryMove", "delivery");
  await h.click("save");
  await h.click("packet", "EN");
  await h.document.send("submit", { id: "setup" });
  assert.equal(h.root.innerHTML, previous);
  assert.equal(h.document.title, before);
  assert.equal(h.files.length, 0);
  assert.equal(h.dialog.open, false);
  const input = h.field();
  await h.layer.send("cancel");
  assert.equal(input.value, "");
  assert.equal(h.focus(), start);
  assert.equal(h.root.innerHTML, previous);
  assert.equal(await h.window.send("beforeunload"), false);
  for (const key of ["coverage", "rate", "trips", "parking"]) {
    await h.open("es");
    await h.tap("topic", key);
    await h.window.send("beforeprint");
    assert.match(h.printer.innerHTML, /pocket checklist/, key);
    assert.doesNotMatch(h.printer.innerHTML, /Tacoma|SecretQuartz076/, key);
    await h.window.send("afterprint");
    if (key === "coverage") await h.loss.send("cancel");
    else await h.click("close");
    assert.ok(!h.loss.open && !h.dialog.open, key);
    assert.equal(h.root.innerHTML, previous);
  }
  await h.click("save");
  await h.submit(password, password);
  await h.submit();
  assert.equal(h.files.length, 1);
  const artifact = Locked.inspect(new Uint8Array(await h.files[0].arrayBuffer()));
  const opened = await Locked.unlock(artifact, password);
  const original = await Locked.unlock(
    Locked.inspect(new Uint8Array(await known.arrayBuffer())),
    password,
  );
  assert.deepEqual(opened, original);
  assert.doesNotMatch(serialize(opened), /SecretQuartz076/);
});
test("B1498, B1522–1524, B1532–1535 • no item names in the matches, plain copy unchanged, closed and example contexts explicit", async () => {
  const h = helpAdapter(guide(), surface);
  const name = "Coriander Quartz",
    b = blank();
  b.profile.fromCity = name;
  b.profile.fromState = "WA";
  b.items = [
    make({
      label: name,
      room: name,
      number: 1,
      type: "item",
      fragile: false,
      disposition: "move",
      packed: false,
    }),
  ];
  await h.select(new File([serialize(b)], "Coriander Quartz.json"));
  await h.submit();
  await h.click("nav", "items");
  const prior = h.root.innerHTML;
  assert.match(prior, /Coriander Quartz/);
  await h.open("es");
  await h.type(name);
  assert.match(h.status.textContent, /No hay/);
  assert.doesNotMatch(
    h.layer.innerHTML + h.status.textContent + h.list.innerHTML,
    /Coriander Quartz/,
  );
  const forgotten = h.field();
  await h.window.send("pagehide");
  assert.equal(forgotten.value, "");
  assert.equal(h.layer.open, false);
  assert.equal(h.root.innerHTML, prior);
  await h.click("save");
  await h.click("plainCopy");
  await h.submit();
  assert.equal(h.files.length, 1);
  assert.deepEqual(
    parseBytes(new Uint8Array(await h.files[0].arrayBuffer())),
    parseBytes(new TextEncoder().encode(serialize(b))),
  );
  const closed = helpAdapter(guide(), surface);
  const original = readFileSync(
    new URL("../../schemas/fixtures/SeattleMailFile/closed.json", import.meta.url),
  );
  await closed.select(new File([original], "finished.json"));
  await closed.submit();
  const before = closed.root.innerHTML;
  await closed.open("es");
  await closed.type("mail");
  assert.match(closed.list.innerHTML, /mudanza cerrada/);
  await closed.tap("topic", "mail");
  assert.equal(closed.dialog.lang, "es");
  assert.doesNotMatch(closed.dialog.innerHTML, /data-act="mailSave"/);
  await closed.click("close");
  assert.equal(closed.root.innerHTML, before);
  assert.equal(await closed.window.send("beforeunload"), false);
  const example = helpAdapter(guide(), surface);
  await example.click("tryMove", "family");
  await example.open("en");
  assert.match(example.list.innerHTML, /Can use the example/);
  assert.match(example.list.innerHTML, /Separate check/);
});
test("B1499, B1519, B1522–1524, B1530–1531 • urgent choices open the right disclosure, never over an open form or from a detached launch", async () => {
  const h = helpAdapter(guide({ crypto: {} }), surface);
  for (const forbidden of [
    { disabled: true },
    { hidden: true },
    { isConnected: false },
    { parentElement: { inert: true } },
    { checkVisibility: () => false },
  ]) {
    await h.document.send("click", Object.assign(h.opener("en"), forbidden));
    assert.equal(h.layer.open, false);
  }
  await h.click("quickQuote");
  const form = h.dialog.innerHTML;
  assert.ok(h.dialog.open);
  await h.open("es");
  assert.equal(h.layer.open, false);
  assert.equal(h.dialog.innerHTML, form);
  await h.click("close");
  const detached = await h.open("es");
  await h.type("mail");
  detached.isConnected = false;
  await h.tap("topic", "mail");
  assert.ok(!h.layer.open && !h.dialog.open);
  await h.open("es");
  await h.type("me amenazaron y subieron el precio");
  assert.match(h.list.innerHTML, /Peligro inmediato/);
  assert.doesNotMatch(h.list.innerHTML, /tel:|href=|<a |data-act=/);
  await h.key();
  assert.equal(h.focus(), h.button("topic", "urgent"));
  assert.ok(h.layer.open && !h.urgent.open);
  await h.tap("language");
  assert.match(h.list.innerHTML, /In immediate danger/);
  await h.type("parking at 911 Paperbell Ave");
  assert.doesNotMatch(h.list.innerHTML, /In immediate danger/);
  await h.type("they threatened us and doubled the bill");
  await h.tap("topic", "urgent");
  assert.ok(h.urgent.open && !h.layer.open);
  assert.doesNotMatch(h.urgent.innerHTML, /data-aid-topic="\w+" open|Paperbell/);
  await h.urgent.send("cancel");
  for (const [message, choice] of [
    ["they sent me a code", "pressure"],
    ["yo envié el código", "sent"],
    ["ya di mi código", "sent"],
    ["driver won’t hand over boxes", "held"],
    ["I need to pay now", "pressure"],
    ["different company showed up", "crew"],
    ["quieren más dinero", "higher"],
  ]) {
    await h.open("es");
    await h.type(message);
    await h.tap("topic", "urgent");
    assert.ok(h.urgent.open && !h.layer.open);
    assert.equal(h.urgent.lang, "es");
    const disclosure = `data-aid-topic="${choice}" open`;
    const active = h.urgent.innerHTML.indexOf(disclosure);
    assert.ok(
      active > h.urgent.innerHTML.indexOf('class="aid-danger"') &&
        active < h.urgent.innerHTML.indexOf("tel:"),
      message,
    );
    assert.equal(h.urgent.innerHTML.split(`data-aid-topic="${choice}"`).length, 2);
    assert.equal(h.urgent.innerHTML.split("tel:").length, 3);
    assert.equal(h.urgent.innerHTML.match(/data-aid-topic="\w+" open/g).length, 1);
    await h.open("en");
    assert.equal(h.layer.open, false);
    await h.urgent.send("cancel");
  }
  await h.open("es");
  await h.type("Lluvia de Mármol");
  await h.tap("topic", "urgent");
  assert.doesNotMatch(h.urgent.innerHTML, /data-aid-topic="\w+" open|Mármol/);
  await h.urgent.send("cancel");
  await h.open("es");
  await h.tap("about");
  assert.equal(h.dialog.lang, "es");
  assert.match(h.dialog.innerHTML, /Cómo funciona Homer/);
  assert.doesNotMatch(h.dialog.innerHTML, /How Homer works|Opens in English|Se abre en inglés/);
  assert.equal(h.files.length, 0);
});

// Capture actual buttons each time the packaged guide replaces the sheet.
// A button from a stale render retains the old identity and attributes.
function rentSurface() {
  const h = helpAdapter(guide(), surface);
  const { document, dialog } = h;
  const query = dialog.querySelector,
    all = dialog.querySelectorAll;
  let html = "",
    controls = [],
    currentFocus = null,
    printed = "";
  const buttons = (markup) =>
    Array.from(markup.matchAll(/<button\b[^>]*data-act="([^"]+)"[^>]*>/g), ([tag, act]) => {
      const slot = {
        ...surface(),
        isConnected: true,
        dataset: {
          act,
          id: /data-id="([^"]*)"/.exec(tag)?.[1],
          extra: /data-extra="([^"]*)"/.exec(tag)?.[1],
        },
      };
      slot.closest = () => slot;
      slot.focus = () => {
        currentFocus = slot;
      };
      return slot;
    });
  Object.defineProperty(dialog, "innerHTML", {
    get: () => html,
    set: (markup) => {
      for (const button of controls) button.isConnected = false;
      html = markup;
      controls = buttons(html);
    },
  });
  dialog.contains = (target) => controls.includes(target);
  dialog.querySelectorAll = (selector) =>
    selector === "button[data-act]" && !html.includes("data-file-choices")
      ? controls
      : all(selector);
  dialog.querySelector = (selector) => {
    const extra = /data-extra="(\w+)"/.exec(selector)?.[1];
    if (extra) return controls.find((el) => el.dataset.extra === extra) ?? null;
    if (selector === "#sheet-title")
      return {
        focus() {
          currentFocus = "heading";
        },
      };
    return query(selector);
  };
  const press = async (el) => {
    assert.ok(el, "Missing housing control");
    await document.send("click", el);
  };
  const pick = (id, extra = "") =>
    controls.find((el) =>
      id === "close"
        ? el.dataset.act === "close"
        : el.dataset.act === "rentPage" && el.dataset.id === id && el.dataset.extra === extra,
    );
  const read = (id, extra) => press(pick(id, extra));
  const start = async (l) => {
    const el = buttons(h.root.innerHTML).find(
      (b) => b.dataset.act === "rentHelp" && b.dataset.id === l,
    );
    await press(el);
    return el;
  };
  h.window.print = () => {
    printed = h.printer.innerHTML;
  };
  return {
    ...h,
    press,
    pick,
    read,
    start,
    currentFocus: () => currentFocus,
    printed: () => printed,
  };
}

test("B1607, B1629–1637 • all eight housing paths switch languages, restore focus and ignore replaced controls", async () => {
  const h = rentSurface();
  const topics = [
    "court",
    "shelter",
    "notice",
    "arrears",
    "increase",
    "building",
    "deposit",
    "listing",
  ];
  const initial = h.root.innerHTML;
  for (const l of ["en", "es"]) {
    const launch = await h.start(l);
    assert.ok(h.dialog.open);
    assert.equal(h.dialog.lang, l);
    assert.equal(h.currentFocus(), "heading");
    assert.match(h.dialog.innerHTML, /tel:\+18556578387/);
    assert.match(h.dialog.innerHTML, /tel:\+12062451026/);
    const menu = h.dialog.innerHTML;
    assert.deepEqual(
      Array.from(menu.matchAll(/data-id="open" data-extra="(\w+)"/g), (m) => m[1]),
      topics,
    );
    assert.doesNotMatch(menu, /<form|<input|textarea|datalist/);
    for (const id of topics) {
      const old = h.pick("open", id);
      await h.press(old);
      assert.equal(h.currentFocus(), "heading");
      const englishOrSpanish = h.dialog.innerHTML;
      assert.notEqual(englishOrSpanish, menu);
      assert.match(englishOrSpanish, /class="rent-script"/);
      assert.match(englishOrSpanish, /class="rent-links"/);
      assert.match(englishOrSpanish, /referrerpolicy="no-referrer"/);
      const earlier = h.pick("close");
      await h.read("switch");
      assert.notEqual(h.dialog.lang, l);
      const translated = h.dialog.innerHTML;
      assert.notEqual(translated, englishOrSpanish);
      await h.press(earlier);
      await h.press(old);
      await h.press(launch);
      await h.click("packet", "EN");
      await h.click("rentPage", "open", "court");
      await h.click("close");
      await h.click("quickQuote");
      await h.document.send("submit", { id: "setup" });
      assert.equal(h.files.length, 0);
      assert.ok(h.dialog.open);
      assert.equal(h.dialog.innerHTML, translated);
      await h.read("switch");
      assert.equal(h.dialog.innerHTML, englishOrSpanish);
      const changed = h.pick("switch");
      changed.dataset.act = "tryMove";
      await h.press(changed);
      assert.equal(h.dialog.innerHTML, englishOrSpanish);
      await h.read("all");
      assert.equal(h.dialog.innerHTML, menu);
      assert.equal(h.currentFocus(), h.pick("open", id));
    }
    await h.read("close");
    assert.equal(h.dialog.open, false);
    assert.equal(h.currentFocus(), launch);
    assert.equal(h.root.innerHTML, initial);
  }
  await h.start("en");
  await h.read("open", "notice");
  await h.read("open", "court");
  assert.match(h.dialog.innerHTML, /Eviction Defense Screening/);
  const oldClose = h.pick("close");
  await h.window.send("pagehide");
  assert.ok(!h.dialog.open);
  await h.click("quickQuote");
  assert.ok(h.dialog.open);
  const form = h.dialog.innerHTML;
  await h.press(oldClose);
  await h.press({
    dataset: { act: "rentHelp", id: "en" },
    closest() {
      return this;
    },
  });
  assert.equal(h.dialog.innerHTML, form);
  assert.equal(h.root.innerHTML, initial);
});

test("B1634–1636, B1643–1645 • housing help and both print paths leave a protected copy and the current tab untouched", async () => {
  const h = rentSurface();
  await h.select(known);
  await h.submit(password);
  await h.submit();
  await h.click("nav", "money");
  const initial = h.root.innerHTML,
    title = h.document.title;
  let neutral;
  for (const id of ["shelter", "arrears", "notice", "listing"]) {
    h.printer.innerHTML = "Previous worksheet for SecretPuffer";
    const opener = await h.open("es");
    await h.tap("topic", "housing");
    await h.read("open", id);
    assert.equal(h.printer.innerHTML, "");
    await h.window.send("beforeprint");
    const print = h.printer.innerHTML;
    assert.equal((print.match(/class="rent-leaf"/g) ?? []).length, 2);
    assert.match(print, /Pay move-in costs over time/);
    assert.match(print, /Aviso del propietario/);
    assert.doesNotMatch(print + h.dialog.innerHTML, /Tacoma|SecretPuffer|7,250/);
    assert.doesNotMatch(print, /data-act|<button|data-extra|<input|<a |aria-current|<form/);
    neutral ??= print;
    assert.equal(print, neutral);
    await h.window.send("afterprint");
    await h.read("switch");
    await h.read("paper");
    assert.equal(h.printed(), neutral);
    assert.equal(h.printer.innerHTML, "");
    await h.dialog.send("cancel");
    assert.ok(!h.dialog.open);
    assert.equal(h.focus(), opener);
    assert.equal(h.root.innerHTML, initial);
    assert.equal(h.document.title, title);
  }
  assert.equal(await h.window.send("beforeunload"), false);
  await h.click("save");
  await h.submit(password, password);
  await h.submit();
  assert.equal(h.files.length, 1);
  const decode = async (file) =>
    Locked.unlock(Locked.inspect(new Uint8Array(await file.arrayBuffer())), password);
  assert.deepEqual(await decode(h.files[0]), await decode(known));
});

test("B1613, B1631–1634 • renter questions open only the named sections from both languages", async () => {
  const cases = JSON.parse(
    readFileSync(new URL("../../schemas/vectors/renter-help.json", import.meta.url)),
  );
  const h = rentSurface();
  const routes = [
    ["court", "tel:+18556578387", "/es/respondiendo-", "/en/respond-"],
    ["shelter", "tel:+12062451026", "kcrha.org/severe-weather", "youthcare.org/contact"],
    ["notice", "tel:+12066845700", "rentinginseattle/renters/managing", "kingcounty.gov/"],
    ["arrears", "tel:211", "www.uwkc.org/renthelp", "kingcounty.gov/"],
    ["increase", "tel:+12066845700", "/edra-application", "/a/130804"],
    [
      "building",
      "tel:+12066845700",
      "/tenant-relocation-assistance-ordinance",
      "/tenant-relocation-assistance-ordinance",
    ],
    ["deposit", "tel:211", "cite=59.18.610", "/move-in-charges"],
    ["listing", "ftc.gov/", "estafas-de-listados", "rental-listing-scams"],
  ];
  for (const l of ["en", "es"])
    for (const [key, phone, pa, pb] of routes) {
      const previous = h.root.innerHTML;
      await h.open(l);
      const word = cases.topics[key][0];
      const query = `CorianderQuartz ${word}`;
      await h.type(query);
      const field = h.field();
      await h.key();
      assert.equal(h.focus(), h.button("topic", "housing"), word);
      assert.ok(!h.dialog.open && h.layer.open);
      await h.tap("topic", "housing");
      assert.equal(h.dialog.lang, l);
      assert.equal(field.value, "");
      assert.ok(h.dialog.open && !h.layer.open);
      assert.ok(h.dialog.innerHTML.includes(phone), key);
      assert.ok(h.dialog.innerHTML.includes(l === "es" ? pa : pb), key);
      assert.doesNotMatch(h.dialog.innerHTML, /CorianderQuartz|<form|<input|data-act="save"/);
      await h.read("switch");
      assert.ok(h.dialog.innerHTML.includes(l === "es" ? pb : pa), key);
      await h.read("close");
      assert.equal(h.root.innerHTML, previous);
    }
  assert.equal(h.files.length, 0);
});

test("B1634–1636, B1643–1645 • a requested handout is the same public PDF from any topic or language", async () => {
  const h = rentSurface();
  const name = "Rent help - Seattle and King County.pdf";
  const original = readFileSync(new URL(`../../ios/Homer/Paper/${name}`, import.meta.url));
  await h.select(known);
  await h.submit(password);
  await h.submit();
  const start = h.root.innerHTML;
  await h.open("es");
  await h.tap("topic", "housing");
  await h.read("open", "arrears");
  const old = h.pick("download");
  await h.read("switch");
  await h.press(old);
  await h.click("rentPage", "download");
  assert.equal(h.files.length, 0);
  await h.read("download");
  await h.read("all");
  await h.read("open", "notice");
  await h.read("switch");
  const spanish = h.pick("download");
  await h.press(spanish);
  await h.read("close");
  await h.press(spanish);
  assert.equal(h.files.length, 2);
  for (const exposed of h.files) {
    assert.equal(exposed.name, name);
    assert.deepEqual(Buffer.from(await exposed.arrayBuffer()), original);
  }
  assert.equal(h.root.innerHTML, start);
  assert.equal(await h.window.send("beforeunload"), false);
});

test("B1655–1658, B1675–1685 • a new estimate above an unfinished quote cannot consume a delayed click, change, Escape or submit from underneath", async () => {
  const app = priceCheck();
  const { root, form, window, document, dialog, click, printer, files, setup } = app;
  const urgent = document.querySelector("#truck-help");
  const controls = aidAdapter(urgent);
  setup.values = { ...fromKent };
  const original = root.innerHTML;
  await click("quickQuote");
  form.values = {
    ...firstTerms,
    vendor: "Practice Hawk",
    total: "1240",
    deposit: "460",
    terms: "Private piano • row 82519",
  };
  const copy = structuredClone(form.values);
  const before = dialog.innerHTML;
  printer.innerHTML = "Old pickup for Pomelo";
  await click("contacts", "es", "higher");
  assert.equal(urgent.getAttribute("aria-labelledby"), "truck-title");
  assert.equal(dialog.getAttribute("aria-labelledby"), "sheet-title");
  assert.equal(printer.innerHTML, "");
  assert.equal(controls.topic("higher").open, false);
  controls.topic("higher").open = true;
  controls.topic("talk").open = true;
  const previous = controls.button("close");
  await controls.tap("price");
  assert.equal(controls.focus, "#price-question");
  await controls.tap("option", "us");
  const choice = controls.button("option", "usPart");
  await urgent.send("click", choice);
  await urgent.send("click", choice);
  await controls.tap("option", "size");
  const answer = urgent.innerHTML;
  assert.match(answer, /antes de cargar/);
  assert.match(answer, /convertir|convierten/);
  assert.match(answer, /what did we agree to before loading/);
  assert.doesNotMatch(answer, /Hawk|1240|460|Pomelo|82519|Kent|deposi|paymentHelp|data-act=/);
  await click("close");
  await click("packet", "EN");
  await click("tryMove", "family");
  await click("quickCharge");
  await click("nav", "items");
  await click("save");
  await document.send("submit", form);
  await dialog.send("change", form);
  await dialog.send("input", form);
  await dialog.send("cancel");
  await urgent.send("click", previous);
  assert.equal(urgent.innerHTML, answer);
  assert.equal(urgent.open, true);
  assert.equal(dialog.innerHTML, before);
  assert.deepEqual(form.values, copy);
  assert.deepEqual(files, []);
  assert.equal(root.innerHTML, original);
  await window.send("beforeprint");
  assert.match(printer.innerHTML, /ambas partes deben firmarlo/i);
  assert.match(printer.innerHTML, /acuerdo mutuo antes de cargar/);
  assert.match(printer.innerHTML, /1-888-333-9882/);
  assert.match(printer.innerHTML, /1-888-368-7238/);
  assert.doesNotMatch(
    printer.innerHTML,
    /what did we agree|convierten|Pomelo|Hawk|1240|460|82519|Kent|price-question/,
  );
  await window.send("afterprint");
  assert.equal(printer.innerHTML, "");
  await controls.tap("switch");
  await controls.tap("back");
  await controls.tap("option", "requested");
  assert.match(urgent.innerHTML, /bill of lading is issued/);
  await urgent.send("cancel");
  assert.equal(controls.topic("higher").open, true);
  assert.equal(controls.topic("talk").open, true);
  assert.equal(controls.focus, "price");
  assert.equal(urgent.lang, "en");
  assert.equal(urgent.getAttribute("aria-labelledby"), "truck-title");
  assert.equal(dialog.getAttribute("aria-labelledby"), "sheet-title");
  await controls.tap("close");
  assert.equal(urgent.open, false);
  assert.equal(urgent.getAttribute("aria-labelledby"), null);
  assert.equal(dialog.open, true);
  assert.equal(dialog.getAttribute("aria-labelledby"), "sheet-title");
  assert.deepEqual(form.values, copy);
  assert.equal(dialog.innerHTML, before);
  await app.record();
  assert.equal(app.warning.hidden, false);
  assert.equal(app.review.innerHTML, "");
  form.values.firstStops = "pair";
  await app.record();
  assert.match(app.review.innerHTML, /Practice Hawk/);
  assert.match(app.review.innerHTML, /1,240/);
  assert.equal(app.save.disabled, true);
});

test("B1660–1679, B1680–1688 • price help in the shipped guide keeps examples, closed moves and a protected file intact", async () => {
  for (const context of ["none", "example", "closed", "protected"]) {
    const h = helpAdapter(guide(), surface);
    const controls = aidAdapter(h.urgent);
    if (context === "protected") {
      await h.select(known);
      await h.submit(password);
      await h.submit();
    } else if (context === "example") await h.click("tryMove", "family");
    else if (context === "closed") {
      const bytes = readFileSync(
        new URL("../../schemas/fixtures/SeattleMailFile/closed.json", import.meta.url),
      );
      await h.select(new File([bytes], "finished.json"));
      await h.submit();
    }
    const before = h.root.innerHTML,
      title = h.document.title;
    const unload = await h.window.send("beforeunload");
    for (const [text, language, route, other] of [
      [
        "Revised Written Estimate",
        "en",
        ["us", "usPart", "paperwork"],
        "Rescission of Old Estimate",
      ],
      ["Agregaron pies cúbicos", "es", ["wa", "waStarted", "size"], "WAC 480-15-660"],
      ["Load already started", "en", ["other", "bill"], "doesn’t assign"],
    ]) {
      await h.open(language);
      await h.type(`${text} SecretBlackberry`);
      assert.equal(h.controlsByKey()[0], "urgent");
      const field = h.field();
      await h.tap("topic", "urgent");
      assert.ok(!h.layer.open && h.urgent.open);
      assert.equal(field.value, "");
      assert.equal(controls.topic("higher").open, true);
      await controls.tap("price");
      assert.equal(controls.button("restart"), undefined);
      for (const pick of route) await controls.tap("option", pick);
      const markup = h.urgent.innerHTML;
      assert.ok(markup.includes(other), text);
      assert.doesNotMatch(
        markup,
        /Tacoma|SecretBlackberry|7,250|Courtney|Practice town|help-search/,
      );
      await h.window.send("beforeprint");
      assert.doesNotMatch(
        h.printer.innerHTML,
        /SecretBlackberry|Tacoma|7,250|price-question|WAC 480|Rescission of Old/,
      );
      await h.window.send("afterprint");
      const old = controls.button("held");
      await h.window.send("pagehide");
      await h.urgent.send("click", old);
      assert.equal(h.urgent.open, false);
      assert.equal(h.urgent.innerHTML, "");
      assert.equal(h.document.title, title);
      assert.equal(h.root.innerHTML, before);
      assert.equal(await h.window.send("beforeunload"), unload);
      assert.deepEqual(h.files, []);
    }
    if (context === "protected") {
      await h.click("save");
      await h.submit(password, password);
      await h.submit();
      assert.equal(h.files.length, 1);
      const read = async (file) =>
        Locked.unlock(Locked.inspect(new Uint8Array(await file.arrayBuffer())), password);
      assert.deepEqual(await read(h.files[0]), await read(known));
    }
  }
});

test("B1681, B1685 • both password fields and a previous print are empty on entry, before any price response", async () => {
  const app = guide();
  const { document, click, select, fields, printer, dialog, files } = app;
  const urgent = document.querySelector("#truck-help");
  const controls = aidAdapter(urgent);
  await select(known);
  assert.match(dialog.innerHTML, /Unlock a saved copy/);
  fields.copyPass.value = password;
  fields.copyAgain.value = password;
  printer.innerHTML = "Old print Mariposa";
  assert.match(dialog.innerHTML, /data-act="contacts" data-id=""/);
  await click("contacts");
  assert.equal(fields.copyPass.value, "");
  assert.equal(fields.copyAgain.value, "");
  assert.equal(printer.innerHTML, "");
  controls.topic("higher").open = true;
  await controls.tap("price");
  await controls.tap("option", "other");
  await controls.tap("option", "bill");
  assert.doesNotMatch(urgent.innerHTML, /Mariposa|Practice only|Mudanza del|Tacoma/);
  await controls.tap("close");
  assert.ok(dialog.open && !urgent.open);
  assert.equal(fields.copyPass.value, "");
  assert.equal(fields.copyAgain.value, "");
  assert.deepEqual(files, []);
});

test("B1715–1723, B1741, B1747–1750 • check the amount, missing pounds and public questions in the single file", async () => {
  const h = guide();
  const data = readFileSync(
    new URL("../../schemas/fixtures/SeattleGuide/example.json", import.meta.url),
  );
  const book = parseBytes(data);
  const request = book.entries.find((row) => row.kind === "extra_requested");
  const previous = book.worksheets.measurements.find((row) => row.entryId === request.offerId);
  previous.weightLb = 7523.29;
  const bytes = serialize(book);
  await h.select(new File([bytes], "private offer.json"));
  await h.submit();
  await h.click("nav", "money");
  const start = h.root.innerHTML;
  assert.match(start, /\$2,400\.00/);
  assert.match(start, /\+460 ft³/);
  assert.match(start, /7,523\.29 lb/);
  assert.match(start, /No pounds recorded here for the request/);
  assert.match(start, /data-act="checkPrice"/);
  const urgent = h.document.querySelector("#truck-help");
  const controls = aidAdapter(urgent);
  h.printer.innerHTML = "Private prior printed copy";
  h.root.contains = () => false;
  await h.click("checkPrice");
  assert.equal(urgent.open, false);
  h.root.contains = (el) => el.dataset?.act === "checkPrice";
  await h.click("checkPrice");
  assert.equal(urgent.open, true);
  assert.equal(h.printer.innerHTML, "");
  assert.equal(controls.focus, "#price-question");
  const panel = urgent.innerHTML;
  for (const value of [
    request.id,
    request.offerId,
    "7,523",
    "7523",
    "Sample broker",
    "Private prior",
    "2,400",
    "1,240",
    "1700",
    "1,700",
    "Extra service",
  ])
    assert.ok(!panel.includes(value), value);
  await controls.tap("option", "wa");
  await controls.tap("switch");
  assert.equal(urgent.lang, "es");
  assert.doesNotMatch(urgent.innerHTML, /7523|7,523|Sample broker|Extra service/);
  await h.click("measurement", request.id);
  assert.equal(h.dialog.open, false);
  await controls.tap("close");
  assert.equal(h.root.innerHTML, start);
  assert.equal(await h.window.send("beforeunload"), false);
  await h.click("checkPrice");
  assert.equal(urgent.innerHTML, panel);
  await controls.tap("close");
  await h.click("measurement", request.id);
  assert.match(h.dialog.innerHTML, /name="clearFigures"/);
  assert.match(h.dialog.innerHTML, /Correct the linked offer/);
  h.crewForm.values = { volumeCuFt: "", weightLb: "", offerId: request.offerId };
  await h.document.send("submit", h.crewForm);
  assert.equal(h.dialog.open, true);
  assert.match(h.error.textContent, /Confirm.*remove both figures/i);
  assert.equal(h.root.innerHTML, start);
  Object.assign(h.crewForm.values, { volumeCuFt: "1,700", weightLb: "7,523.28" });
  await h.document.send("submit", h.crewForm);
  assert.equal(h.dialog.open, false);
  assert.match(h.root.innerHTML, /\+460 ft³ · -0\.01 lb/);
  assert.doesNotMatch(h.root.innerHTML, /No pounds recorded here/);
  assert.equal(await h.window.send("beforeunload"), true);
  await h.click("measurement", request.id);
  h.crewForm.values = {
    volumeCuFt: "",
    weightLb: "",
    offerId: request.offerId,
    clearFigures: "on",
  };
  await h.document.send("submit", h.crewForm);
  assert.equal(h.dialog.open, false);
  assert.doesNotMatch(h.root.innerHTML, /\+460 ft³|7,523\.28/);
  assert.match(h.root.innerHTML, /No shipment figures recorded here for the request/);
  assert.match(h.root.innerHTML, /\$2,400\.00/);
  assert.deepEqual(h.files, []);
});

test("B1757, B1764–1767, B1784 · switch the inlined trip sheet without losing unsubmitted values", async () => {
  const app = worksheetAdapter(guide({ crypto: {} }), surface);
  const original = app.root.innerHTML;
  await app.click("drive");
  assert.equal(app.dialog.lang, "en");
  assert.equal(app.focus, app.node("#sheet-title"));
  assert.match(app.dialog.innerHTML, /autocomplete="off" novalidate/);
  await app.enter({
    loads: 2,
    miles: 11,
    handling: 45,
    handlingHigh: 55,
    extraMinutes: 30,
    available: 90,
  });
  assert.equal(app.node("#drive-back").hidden, false);
  const old = app.form;
  const lang = app.chosen("sheetLanguage");
  await app.tap(lang);
  assert.equal(app.dialog.lang, "es");
  assert.equal(app.focus, app.chosen("sheetLanguage"));
  assert.deepEqual(app.form.values, old.values);
  assert.equal(app.node("#drive-result").innerHTML, "");
  await app.tap(lang);
  await app.document.send("submit", old);
  assert.equal(app.node("#drive-result").innerHTML, "");
  await app.send();
  const output = () => app.node("#drive-result").innerHTML;
  assert.match(output(), /Ya faltan al menos 30 min/);
  assert.match(output(), /120–140/);
  assert.equal(app.focus, app.node("#drive-result"));
  await app.tap("sheetLanguage");
  assert.equal(app.dialog.lang, "en");
  assert.match(output(), /Already short by at least 30 min/);
  await app.enter({
    minutes: 20,
    returnAfter: true,
    differentReturn: true,
    backMiles: 7,
    backMinutes: 22,
  });
  assert.equal(app.node("#drive-separate").hidden, false);
  assert.equal(output(), "");
  await app.send();
  assert.match(output(), /204–224/);
  await app.tap("sheetLanguage");
  assert.match(output(), /2 regresos/);
  assert.match(output(), /204–224/);
  assert.equal(app.form.values.differentReturn, "on");
  await app.enter({ returnAfter: false, loads: 1, backMinutes: "-8" });
  assert.equal(app.node("#drive-back").hidden, true);
  await app.send();
  assert.match(output(), /1 viaje con carga · 0 regresos/);
  assert.match(output(), /95–105/);
  await app.enter({ minutes: "-2" });
  await app.send();
  assert.equal(app.focus, app.error);
  assert.match(app.error.textContent, /minutos enteros/);
  const fix = app.chosen("correctSheet");
  assert.equal(fix.hidden, false);
  await app.tap("correctSheet");
  assert.equal(app.focus.name, "minutes");
  await app.tap("sheetLanguage");
  assert.match(app.error.textContent, /whole minutes/);
  assert.equal(app.form.values.minutes, "-2");
  await app.tap(fix);
  assert.equal(app.focus, app.error);
  await app.tap("correctSheet");
  assert.equal(app.focus.name, "minutes");
  await app.enter({ minutes: "15", minutesHigh: "13" });
  assert.equal(app.chosen("correctSheet").hidden, true);
  await app.send();
  await app.tap("correctSheet");
  assert.equal(app.focus.name, "minutesHigh");
  await app.tap("clearSheet");
  assert.equal(app.form.values.loads, "1");
  assert.equal(app.form.values.minutes, "");
  assert.equal(output(), "");
  await app.dialog.send("cancel");
  assert.equal(app.dialog.open, false);
  assert.equal(app.dialog.innerHTML, "");
  assert.equal(app.files.length, 0);
  assert.equal(app.root.innerHTML, original);
  assert.equal(await app.window.send("beforeunload"), false);
});
test("B1765–1767, B1770–1779, B1784 · a new language keeps the rate and a new unit clears it", async () => {
  const app = worksheetAdapter(guide({ crypto: {} }), surface);
  await app.click("rate", "", "es");
  assert.equal(app.dialog.lang, "es");
  assert.equal(app.form.values.basis, "crew_time");
  const output = () => app.node("#rate-result").innerHTML;
  await app.enter({
    basis: "worker_time",
    rateLow: "60.00",
    count: "3",
    recording: "up",
    increment: "15",
    minimum: "120",
    low: "100",
    travelLow: "12",
  });
  await app.send();
  assert.match(output(), /3 trabajadores/);
  assert.match(output(), /\$360\.00/);
  const original = app.form;
  app.node("#rate-questions").open = true;
  await app.enter({ rateRoute: "washington", distance: "55" });
  assert.match(app.node("#rate-guide").innerHTML, /cuarto de hora/);
  assert.match(output(), /\$360\.00/);
  await app.tap("sheetLanguage");
  assert.deepEqual(app.form.values, original.values);
  assert.equal(app.node("#rate-questions").open, true);
  assert.match(output(), /3 workers/);
  assert.match(output(), /120 min rounded up/);
  assert.match(output(), /\$360\.00/);
  await app.enter({ recording: "nearest" });
  assert.equal(output(), "");
  assert.ok(!Object.hasOwn(app.form.values, "increment"));
  assert.equal(app.form.values.count, "3");
  await app.send();
  assert.match(output(), /105 min rounded/);
  assert.match(output(), /\$360\.00/);
  await app.enter({ distance: "56" });
  assert.match(app.node("#rate-guide").innerHTML, /shipment weight/);
  await app.enter({ rateRoute: "interstate" });
  assert.equal(app.node("#rate-distance").hidden, true);
  assert.doesNotMatch(app.node("#rate-guide").innerHTML, /Washington/);
  await app.enter({ rateLow: "1,50" });
  await app.send();
  assert.equal(output(), "");
  assert.match(app.error.textContent, /USD/);
  await app.tap("sheetLanguage");
  assert.match(app.error.textContent, /por ejemplo|Por ejemplo/);
  assert.equal(app.form.values.rateLow, "1,50");
  await app.tap("correctSheet");
  assert.equal(app.focus.name, "rateLow");
  await app.enter({ basis: "fuel" });
  assert.equal(app.chosen("correctSheet").hidden, true);
  await app.enter({ rateLow: "4", rateHigh: "3" });
  await app.send();
  await app.tap("correctSheet");
  assert.equal(app.focus.name, "rateHigh");
  await app.enter({ rateHigh: "", low: 10, high: 11, mpgLow: 7, mpgHigh: 151 });
  await app.send();
  await app.tap("correctSheet");
  assert.equal(app.focus.name, "mpgHigh");
  await app.enter({ basis: "crew_time" });
  await app.enter({ rateLow: "4" });
  await app.send();
  await app.tap("correctSheet");
  assert.equal(app.focus.name, "recording");
  await app.enter({ basis: "fuel" });
  for (const key of ["count", "recording", "increment", "minimum", "travelLow"])
    assert.ok(!Object.hasOwn(app.form.values, key));
  assert.equal(app.form.values.rateLow, "");
  await app.enter({ rateLow: "4", rateHigh: "5.50", low: 10, high: 11, mpgLow: 7, mpgHigh: 12 });
  await app.send();
  assert.match(output(), /\$3\.33–\$8\.65/);
  await app.tap("clearSheet");
  assert.equal(app.form.values.rateLow, "");
  assert.equal(app.form.values.basis, "crew_time");
  assert.equal(app.form.values.rateRoute, "unknown");
  assert.equal(app.dialog.lang, "es");
  await app.click("close");
  await app.click("drive");
  await app.document.send("submit", original);
  assert.equal(app.node("#drive-result").innerHTML, "");
  assert.equal(app.error.hidden, true);
  await app.click("close");
  assert.equal(await app.window.send("beforeunload"), false);
  assert.equal(app.files.length, 0);
});

// Editable fields are retained as live controls in the document. A file
// review has distinct controls, even when the wording is unchanged.
test("B1787–1798, B1800–1801, B1813–1817 · two readers save, check and reopen the same protected move", async () => {
  const h = helpAdapter(guide(), surface);
  const { dialog, document, fields, fileUI, error, files, window, printer, root, reminder } = h;
  const initial = root.innerHTML;
  const current = () => dialog.innerHTML;
  const idle = async () => assert.equal(await window.send("beforeunload"), false);
  const pending = async () => assert.equal(await window.send("beforeunload"), true);
  const press = async (target) => document.send("click", { closest: () => target });
  const noPrint = async () => {
    printer.innerHTML = "former printer contents";
    await window.send("beforeprint");
    assert.doesNotMatch(
      printer.innerHTML,
      /Practice only|Mudanza del|former printer|Tacoma|Seattle-protected|café/,
    );
    await window.send("afterprint");
  };
  await h.open("es");
  await h.type("frase privada");
  await h.tap("about");
  assert.equal(dialog.lang, "es");
  assert.match(current(), /Cómo funciona Homer/);
  assert.match(current(), /Abrir una copia/);
  assert.doesNotMatch(current(), /frase privada|data-act="save"|How Homer works/);
  await noPrint();
  await h.click("open");
  await h.select(known);
  assert.match(current(), /Desbloquear una copia guardada/);
  assert.doesNotMatch(current(), /Tacoma|current-password" name/);
  await h.submit(`${password}!`);
  assert.match(error.textContent, /No se pudo desbloquear/);
  assert.equal(fields.copyPass.value, "");
  assert.doesNotMatch(error.textContent, /Practice only|Mudanza del/);
  await h.click("fileLanguage");
  assert.match(error.textContent, /Couldn’t unlock/);
  const input = fields.copyPass;
  fields.copyPass.value = password;
  const wrongButton = fileUI.find("copyNext");
  await h.click("fileLanguage");
  assert.equal(fields.copyPass, input);
  assert.equal(fields.copyPass.value, password);
  assert.doesNotMatch(current(), /Practice only|Mudanza del|Tacoma/);
  await press(wrongButton);
  assert.equal(fields.copyPass.value, password);
  await noPrint();
  await h.submit(password);
  assert.match(current(), /¿Abrir esta mudanza/);
  assert.match(current(), /Tacoma/);
  assert.match(current(), /archivo en inglés/);
  assert.equal(root.innerHTML, initial);
  await h.click("fileLanguage");
  assert.match(current(), /Password accepted/);
  await h.click("fileLanguage");
  await noPrint();
  await h.submit();
  assert.notEqual(root.innerHTML, initial);
  assert.match(root.innerHTML, /Tacoma/);
  await idle();
  await h.click("files");
  assert.match(current(), /Tus archivos/);
  assert.match(current(), /Abriste un archivo/);
  assert.match(current(), /Guardar copia/);
  assert.ok(current().indexOf("Abrir una copia") < current().indexOf("Imprimir el plan"));
  await noPrint();
  await h.click("save");
  assert.match(current(), /Guardar una copia privada/);
  await h.submit("corta", "corta");
  assert.match(error.textContent, /15 a 256/);
  await h.submit(password, `${password} `);
  assert.match(error.textContent, /no coinciden/);
  assert.equal(files.length, 0);
  fields.copyPass.value = password;
  fields.copyAgain.value = password.normalize("NFD");
  await dialog.send("input", fields.copyAgain);
  const oldFirst = fields.copyPass,
    oldSecond = fields.copyAgain;
  await h.click("fileLanguage");
  assert.equal(dialog.lang, "en");
  assert.equal(fileUI.focused, fileUI.find("fileLanguage"));
  assert.equal(fields.copyPass, oldFirst);
  assert.equal(fields.copyAgain, oldSecond);
  assert.equal(fields.copyAgain.value, password.normalize("NFD"));
  assert.doesNotMatch(current(), /Practice only|café/);
  await dialog.send("keydown", fields.copyAgain, { key: "Enter", isComposing: true });
  await dialog.send("keydown", fields.copyAgain, { key: "Enter", repeat: true });
  assert.doesNotMatch(current(), /Download protected copy/);
  const create = fileUI.find("copyNext");
  await press(create);
  assert.equal(oldFirst.value, "");
  assert.equal(oldSecond.value, "");
  assert.match(current(), /Nothing has been downloaded yet/);
  assert.equal(files.length, 0);
  const oldDownload = fileUI.find("copyNext");
  await h.click("fileLanguage");
  await press(oldDownload);
  await press(create);
  assert.equal(files.length, 0);
  assert.match(current(), /Descargar copia protegida/);
  const download = fileUI.find("copyNext");
  await h.submit();
  await press(download);
  assert.equal(files.length, 1);
  assert.equal(files[0].name, "Homer-protected.json");
  assert.doesNotMatch(await files[0].text(), /Tacoma|Practice only|Mudanza del|fileLang/);
  assert.match(current(), /Comprueba tu descarga/);
  assert.match(reminder.innerHTML, /Comprobar la última descarga/);
  await pending();
  const before = new Uint8Array(await files[0].arrayBuffer());
  const bad = before.slice();
  bad[bad.length - 1] ^= 1;
  await h.verify(new File([bad], "same-name.json"));
  assert.match(error.textContent, /no coincide/);
  await pending();
  const past = fileUI.verifier;
  await h.click("close");
  assert.equal(reminder.hidden, false);
  await h.click("checkCopy");
  await dialog.send("change", Object.assign(past, { files: [files[0]] }));
  await pending();
  await h.click("fileLanguage");
  assert.match(current(), /Choose downloaded file/);
  await h.click("fileLanguage");
  await h.verify(new File([before], "renamed.json"));
  assert.match(current(), /La descarga coincide/);
  assert.match(current(), /contraseña aparte/);
  assert.equal(reminder.hidden, true);
  await idle();
  await h.click("close");
  await h.click("files");
  assert.match(current(), /coincide con la descarga/);
  await h.click("reset");
  await noPrint();
  assert.match(current(), /archivos guardados/i);
  await h.click("close");
  assert.notEqual(root.innerHTML, initial);
  assert.match(root.innerHTML, /Tacoma/);
  await h.click("reset");
  await h.submit();
  assert.equal(root.innerHTML, initial);
  await idle();
  await h.select(files[0]);
  await h.submit(password);
  assert.match(current(), /Tacoma/);
  await h.submit();
  assert.notEqual(root.innerHTML, initial);
  assert.match(root.innerHTML, /Tacoma/);
  const read = async (file) =>
    Locked.unlock(Locked.inspect(new Uint8Array(await file.arrayBuffer())), password);
  assert.deepEqual(await read(files[0]), await read(known));
  assert.equal(files.length, 1);
});

test("B1792, B1795, B1800–1804, B1810, B1814 · urgent help and late file results cannot finish a save or a reset", async () => {
  const h = guide();
  const { document, dialog, window, click, fileUI, fields, files, root } = h;
  const urgent = document.querySelector("#truck-help");
  const help = aidAdapter(urgent);
  const press = async (target) => document.send("click", { closest: () => target });
  const pending = async () => assert.equal(await window.send("beforeunload"), true);
  const hold = (file) => {
    let resume, mark;
    const waiting = new Promise((resolve) => {
      resume = resolve;
    });
    const reading = new Promise((resolve) => {
      mark = resolve;
    });
    const later = {
      size: file.size,
      async arrayBuffer() {
        mark();
        await waiting;
        return file.arrayBuffer();
      },
    };
    return { resume, later, reading };
  };
  await click("tryMove", "family");
  const previous = root.innerHTML;
  await click("save");
  await click("fileLanguage");
  fields.copyPass.value = password;
  fields.copyAgain.value = password;
  await click("plainCopy");
  assert.equal(fields.copyPass.value, "");
  assert.equal(fields.copyAgain.value, "");
  const old = fileUI.find("copyNext");
  await dialog.send("cancel");
  assert.equal(files.length, 0);
  await click("save");
  await click("plainCopy");
  await press(old);
  assert.equal(files.length, 0);
  const plain = fileUI.find("copyNext");
  plain.disabled = true;
  await press(plain);
  plain.disabled = false;
  plain.hidden = true;
  await press(plain);
  plain.hidden = false;
  plain.dataset.act = "save";
  await press(plain);
  plain.dataset.act = "copyNext";
  assert.match(dialog.innerHTML, /Descargar JSON sin contraseña/);
  assert.equal(files.length, 0);
  await press(plain);
  await press(plain);
  assert.equal(files.length, 1);
  const file = files[0];
  assert.equal(file.name, "Homer-example-plain.json");
  await pending();
  const first = hold(file);
  const attempt = h.verify(first.later);
  await first.reading;
  assert.equal(fileUI.find("fileLanguage").disabled, true);
  await click("fileLanguage");
  assert.equal(dialog.lang, "es");
  await click("contacts", "es");
  assert.equal(urgent.open, true);
  first.resume();
  await attempt;
  assert.match(dialog.innerHTML, /Comprueba tu descarga/);
  assert.doesNotMatch(urgent.innerHTML, /Fictional|Practice only|offer #1|Mudanza del café/i);
  await help.tap("close");
  await pending();
  const second = hold(file);
  const checking = h.verify(second.later);
  await second.reading;
  await click("close");
  await click("files");
  second.resume();
  await checking;
  assert.match(dialog.innerHTML, /Tus archivos/);
  await pending();
  await click("reset");
  assert.match(dialog.innerHTML, /cancelará la comprobación/);
  const reset = fileUI.find("copyNext");
  await click("close");
  await click("reset");
  await press(reset);
  assert.equal(root.innerHTML, previous);
  await click("checkCopy");
  await h.verify(file);
  assert.match(dialog.innerHTML, /La descarga coincide/);
  assert.equal(await window.send("beforeunload"), false);
  await click("close");
  const third = hold(known);
  const opening = h.select(third.later);
  await third.reading;
  await click("files");
  third.resume();
  await opening;
  assert.match(dialog.innerHTML, /Tus archivos/);
  assert.equal(previous, root.innerHTML);
  await click("save");
  fields.copyPass.value = fields.copyAgain.value = password;
  const fromPrevious = fields.copyAgain;
  const working = click("copyNext");
  await click("contacts", "es");
  await working;
  await help.tap("close");
  assert.match(dialog.innerHTML, /Preparar copia protegida/);
  assert.doesNotMatch(dialog.innerHTML, /Descargar copia protegida/);
  assert.equal(fields.copyPass.value, "");
  assert.equal(fields.copyAgain.value, "");
  await click("close");
  await click("save");
  fields.copyPass.value = fields.copyAgain.value = password;
  await dialog.send("keydown", fromPrevious, { key: "Enter" });
  assert.equal(fields.copyPass.value, password);
  await window.send("pagehide");
  assert.equal(dialog.open, false);
  assert.equal(fields.copyAgain.value, "");
  assert.equal(fields.copyPass.value, "");
  assert.equal(files.length, 1);
  assert.equal(previous, root.innerHTML);
});

test("B1787, B1792, B1797, B1801–1813, B1815 · keep a changed tab beside an incoming file, including no protection support", async () => {
  const h = guide({ crypto: { randomUUID: () => globalThis.crypto.randomUUID() } });
  const { click, document, dialog, root, setup, submit, select, window, printer, files, fields } =
    h;
  const start = root.innerHTML;
  await click("help", "es");
  await click("open");
  await select(known);
  assert.equal(dialog.open, false);
  const note = document.querySelector("#notice");
  assert.match(note.textContent, /Este navegador.*Web Crypto/);
  assert.equal(note.lang, "es");
  await select({
    size: 99,
    arrayBuffer: async () => {
      throw new Error("private local folder");
    },
  });
  assert.match(note.textContent, /descarga local/);
  assert.doesNotMatch(note.textContent, /private local folder/);
  await select(new File(["incompatible"], "bad.json"));
  assert.match(note.textContent, /JSON completa/);
  assert.equal(root.innerHTML, start);
  setup.id = "setup";
  await document.send("submit", setup);
  const unchanged = root.innerHTML;
  assert.notEqual(unchanged, start);
  await click("save");
  assert.equal(dialog.lang, "es");
  assert.match(dialog.innerHTML, /Web Crypto/);
  assert.doesNotMatch(dialog.innerHTML, /type="password"|data-act="copyNext"/);
  assert.equal(files.length, 0);
  await click("plainCopy");
  await click("fileLanguage");
  assert.match(dialog.innerHTML, /Anyone with this file/);
  await click("fileLanguage");
  assert.match(dialog.innerHTML, /Cualquier persona/);
  assert.equal(files.length, 0);
  await submit();
  const first = files.at(-1);
  assert.equal(first.name, "Homer-plain.json");
  assert.doesNotMatch(
    await first.text(),
    /fileLang|copyPass|currentFile|Borrar los datos|Comparar/,
  );
  await click("close");
  const seed = JSON.parse(await first.text());
  const profile = (seed.move ?? seed).profile;
  profile.fromCity = "Tacoma";
  profile.fromState = "WA";
  profile.pickupOn = "2028-02-29";
  const different = new File([JSON.stringify(seed)], "practice.json");
  await click("files");
  await click("open");
  await select(different);
  assert.match(dialog.innerHTML, /Se.*reemplaza|reemplazar la mudanza/);
  assert.match(dialog.innerHTML, /Tu trabajo|Perderás/);
  assert.match(dialog.innerHTML, /No has comprobado la última descarga/);
  assert.match(dialog.innerHTML, /Guardar la mudanza actual/);
  assert.match(dialog.innerHTML, /data-compare="route"/);
  assert.match(dialog.innerHTML, /data-compare="pickup"/);
  assert.match(dialog.innerHTML, /Tacoma/);
  assert.match(dialog.innerHTML, /29 feb/);
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /Tacoma|2028/);
  await window.send("afterprint");
  const other = h.fileUI.find("copyNext");
  await document.send("submit", setup);
  assert.equal(dialog.open, true);
  assert.equal(root.innerHTML, unchanged);
  await click("fileLanguage");
  assert.match(dialog.innerHTML, /Differences in this summary/);
  assert.match(dialog.innerHTML, /including unsaved changes/);
  await click("close");
  assert.equal(root.innerHTML, unchanged);
  assert.equal(await window.send("beforeunload"), true);
  await click("files");
  await click("checkCopy");
  await h.verify(first);
  assert.match(dialog.innerHTML, /Download matches/);
  await click("close");
  await select(first);
  assert.match(dialog.innerHTML, /Other information may differ/);
  assert.doesNotMatch(dialog.innerHTML, /including unsaved changes|data-compare="/);
  await click("close");
  await select(different);
  await document.send("click", { closest: () => other });
  assert.equal(dialog.open, true);
  assert.equal(root.innerHTML, unchanged);
  await submit();
  assert.notEqual(root.innerHTML, unchanged);
  assert.match(root.innerHTML, /Tacoma/);
  assert.equal(await window.send("beforeunload"), false);
  assert.equal(files.length, 1);
  let resume, startRead;
  const reading = new Promise((resolve) => {
    startRead = resolve;
  });
  const delay = new Promise((resolve) => {
    resume = resolve;
  });
  const later = select({
    size: first.size,
    async arrayBuffer() {
      startRead();
      await delay;
      return first.arrayBuffer();
    },
  });
  await reading;
  await click("files");
  await click("close");
  const now = root.innerHTML;
  resume();
  await later;
  assert.equal(dialog.open, false);
  assert.equal(root.innerHTML, now);
  assert.equal(fields.copyPass.value, "");
});

test("B1788–1789, B1797, B1804, B1807, B1810 · a partial setup survives file errors, an unlock and a canceled replacement", async () => {
  const h = openingGuide();
  const { click, dialog, input, submit, select, setup, window, ui, root } = h;
  await input("fromCity", "Ravenna");
  await input("pickup", h.day);
  await input("sameDay", h.day);
  const original = structuredClone(setup.values);
  await click("help", "es");
  assert.match(dialog.innerHTML, /datos iniciales solo están en esta pestaña/);
  await click("open");
  await select(new File(["{bad}"], "old.json"));
  assert.match(ui[".error"].textContent, /JSON completa/);
  assert.equal(ui[".error"].lang, "es");
  assert.deepEqual(setup.values, original);
  await select(known);
  await submit(password);
  assert.match(dialog.innerHTML, /perderás los datos iniciales/);
  assert.match(dialog.innerHTML, /Conservar mi trabajo/);
  assert.match(dialog.innerHTML, /Reemplazar los datos iniciales/);
  assert.doesNotMatch(dialog.innerHTML, /data-act="save"/);
  await click("fileLanguage");
  assert.match(dialog.innerHTML, /Opening this file will clear the setup/);
  await dialog.send("cancel");
  assert.deepEqual(setup.values, original);
  assert.equal(await window.send("beforeunload"), true);
  await click("example");
  await click("tryMove", "family");
  await click("help", "es");
  assert.match(dialog.innerHTML, /ejemplo ficticio/);
  await click("reset");
  assert.match(dialog.innerHTML, /Salir del ejemplo/);
  await submit();
  assert.match(root.innerHTML, /Ravenna/);
  assert.deepEqual(setup.values, original);
  assert.equal(await window.send("beforeunload"), true);
});

const phonePass = "Práctica · six chairs & café";
const phoneFile = new File(
  [
    readFileSync(
      new URL("../../schemas/fixtures/SeattleProtectedList/known.json", import.meta.url),
    ),
  ],
  "Extra private filename.json",
);
async function receiveList(h, file = phoneFile) {
  await h.select(file);
  assert.match(h.dialog.innerHTML, /List from a phone/);
  assert.doesNotMatch(h.dialog.innerHTML, /Extra private|six chairs|Comedor|<form/);
  await h.submit(phonePass);
  assert.match(h.dialog.innerHTML, /Lines to review · 4/);
  assert.doesNotMatch(h.dialog.innerHTML, /Replace|Comedor|Extra private/);
  await h.submit();
}
async function approveList(h, duplicates = false) {
  const flags = { checkedList: "on", ...(duplicates ? { keepDuplicates: "on" } : {}) };
  h.crewForm.values = flags;
  await h.dialog.send("input", { form: h.crewForm, name: "checkedList", checked: true });
  await h.save(flags);
  assert.equal(h.dialog.open, false, h.error.textContent);
}

test("B1836–39, B1843–45, B1848 · phone list enters a first plan only through the live room checks", async () => {
  const h = openingGuide();
  const { setup, root, document, day, fields, error, click, dialog, window, printer, submit } = h;
  const start = root.innerHTML;
  setup.values = {
    ...setup.values,
    fromCity: "Seattle, WA to Portland, OR",
    toCity: "",
    toState: "",
    pickup: day,
    sameDay: day,
  };
  const original = structuredClone(setup.values);
  await h.select(phoneFile);
  fields.copyPass.value = phonePass;
  await click("fileLanguage");
  assert.equal(fields.copyPass.value, phonePass);
  assert.match(dialog.innerHTML, /Lista de un teléfono/);
  assert.doesNotMatch(dialog.innerHTML, /six chairs|Comedor|Extra private/);
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /café|Extra private|Portland|six chairs|Comedor/i);
  await window.send("afterprint");
  document.hidden = true;
  await document.send("visibilitychange");
  document.hidden = false;
  assert.equal(fields.copyPass.value, "");
  await submit(`${phonePass} `);
  assert.match(error.textContent, /No se pudo desbloquear/);
  await submit(phonePass.normalize("NFD"));
  assert.match(dialog.innerHTML, /Piezas sueltas · 7/);
  assert.match(dialog.innerHTML, /Revisar líneas en inglés/);
  await click("fileLanguage");
  await click("close");
  assert.deepEqual(setup.values, original);
  assert.equal(root.innerHTML, start);
  await receiveList(h);
  assert.match(dialog.innerHTML, /name="firstStops"/);
  assert.doesNotMatch(dialog.innerHTML, /Café|Comedor/);
  await h.save({});
  assert.match(dialog.innerHTML, /name="firstStops"/);
  await h.save({ firstStops: "pair" });
  assert.match(dialog.innerHTML, /Review your list/);
  assert.match(dialog.innerHTML, /Phone carton 7 · Café/);
  assert.doesNotMatch(dialog.innerHTML, /Edit source|Extra private|six chairs/);
  assert.ok(dialog.innerHTML.includes("Comedor"));
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /Café|Portland|Comedor|301|six chairs/);
  await window.send("afterprint");
  await h.save({ checkedList: "on" });
  assert.equal(dialog.open, true);
  await click("listSkip", "4");
  assert.match(dialog.innerHTML, /1 skipped/);
  await approveList(h);
  assert.equal(await window.send("beforeunload"), true);
  const b = await h.copy();
  assert.equal(b.profile.method, "rental");
  assert.deepEqual(
    [b.profile.fromCity, b.profile.toCity, b.profile.pickupOn, b.profile.deliveryOn],
    ["Seattle", "Portland", day, day],
  );
  assert.equal(b.items.length, 3);
  assert.ok(b.items.every((i) => !i.packed));
  assert.equal(b.items[2].number, 3);
  assert.equal(b.items[2].type, "box");
  assert.equal(b.items[2].fragile, true);
  assert.equal(b.planning.groups[0].quantity, 6);
  assert.equal(b.conditions.length, 0);
  assert.doesNotMatch(
    serialize(b),
    /Bookcase|Room B|six chairs|Extra private|Room,Item,Quantity|ensureCurrent/,
  );
});

test("B1838, B1841–45 · adding a phone list retires the prior download check only after approval", async () => {
  const h = openingGuide();
  const { select, submit, dialog, window, click, verify, files, root } = h;
  window.confirm = () => true;
  const base = new File(
    [readFileSync(new URL("../../schemas/vectors/seattle-bids.json", import.meta.url))],
    "bids.json",
  );
  await select(base);
  await submit();
  const first = parseBytes(new Uint8Array(await base.arrayBuffer()));
  await click("save");
  await click("plainCopy");
  await submit();
  await click("close");
  const original = root.innerHTML;
  assert.equal(await window.send("beforeunload"), true);
  await receiveList(h);
  await click("close");
  assert.equal(root.innerHTML, original);
  assert.equal(await window.send("beforeunload"), true);
  await click("checkCopy");
  await verify(files[0]);
  await click("close");
  assert.equal(await window.send("beforeunload"), false);
  await receiveList(h);
  await approveList(h);
  assert.equal(await window.send("beforeunload"), true);
  assert.doesNotMatch(h.reminder.innerHTML, /data-act="checkCopy"/);
  await receiveList(h);
  assert.match(dialog.innerHTML, /similar names/);
  await h.save({ checkedList: "on", keepDuplicates: "on" });
  assert.equal(dialog.open, true);
  await click("listOnly");
  assert.match(dialog.innerHTML, /Show all lines/);
  await click("close");
  await click("save");
  await submit(phonePass, phonePass);
  await submit();
  assert.equal(files.length, 2);
  await verify(files[0]);
  assert.equal(await window.send("beforeunload"), true);
  await verify(files[1]);
  await click("close");
  assert.equal(await window.send("beforeunload"), false);
  const b = await Locked.unlock(
    Locked.inspect(new Uint8Array(await files[1].arrayBuffer())),
    phonePass,
  );
  assert.equal(b.items.length, first.items.length + 4);
  assert.deepEqual(b.offers, first.offers);
  assert.deepEqual(b.conditions, first.conditions);
  assert.deepEqual(b.checks, first.checks);
  assert.deepEqual(b.entries, first.entries);
});

test("B1840, B1844 · the picker cannot add real belongings to practice, a closed move or stale setup", async () => {
  const h = openingGuide();
  await h.click("tryMove", "family");
  await h.select(phoneFile);
  assert.match(h.dialog.innerHTML, /Exit the example/);
  assert.doesNotMatch(h.dialog.innerHTML, /copyPass|copyNext/);
  const closed = openingGuide();
  await closed.select(
    new File(
      [
        readFileSync(
          new URL("../../schemas/fixtures/SeattleMailFile/closed.json", import.meta.url),
        ),
      ],
      "closed.json",
    ),
  );
  await closed.submit();
  await closed.select(phoneFile);
  assert.match(closed.dialog.innerHTML, /This move is closed/);
  assert.doesNotMatch(closed.dialog.innerHTML, /copyPass|copyNext/);
  const next = openingGuide();
  await next.select(phoneFile);
  await next.input("fromCity", "Tacoma");
  await next.submit(phonePass);
  assert.match(next.error.textContent, /work changed/);
  assert.doesNotMatch(next.dialog.innerHTML, /Comedor|Maple|six chairs/);
  await next.click("close");
  await next.select(phoneFile);
  const late = next.submit(phonePass);
  await next.click("close");
  await next.click("help");
  await late;
  assert.doesNotMatch(next.dialog.innerHTML, /Lines to review|Comedor|Maple/);
  assert.equal(next.setup.values.fromCity, "Tacoma");
});

async function receiveAppleExport(bytesOnly) {
  const directory = process.env.HOMER_TEST_LIST_DIRECTORY;
  const sample = directory
    ? join(directory, "practice-apple.json")
    : new URL("../../schemas/vectors/phone-list-apple.json", import.meta.url);
  const data = readFileSync(sample);
  const rows = await Locked.unlockList(Locked.inspect(data), phonePass);
  assert.deepEqual(
    rows.map((r) => [r.room, r.label, r.quantity, r.type, r.fragile, r.disposition]),
    [
      ["Studio", "Bookcase", 2, "item", false, "donate"],
      ["Comedor", "Chair", 6, "item", false, "move"],
      ["Comedor", 'Table, "Maple"', 1, "item", true, "move"],
      ["Cocina", "Phone carton 1 · Café", 1, "box", true, "move"],
    ],
  );
  const h = openingGuide();
  const checkIDs = bytesOnly ? useRandomBytesForIDs(h) : null;
  h.setup.values.toCity = "Tacoma";
  h.setup.values.pickup = h.day;
  await receiveList(h, new File([data], "Protected list from a phone.json"));
  assert.match(h.dialog.innerHTML, /Phone carton 1 · Café/);
  await approveList(h);
  checkIDs?.();
  await h.click("save");
  await h.submit(password, password);
  await h.submit();
  assert.equal(h.files.length, 1);
  const [file] = h.files;
  await h.verify(file);
  assert.match(h.dialog.innerHTML, /Download matches/);
  const bytes = new Uint8Array(await file.arrayBuffer());
  const b = await Locked.unlock(Locked.inspect(bytes), password);
  assert.deepEqual(
    b.items.map((x) => x.label),
    rows.map((r) => r.label),
  );
  assert.equal(b.items[3].number, 4);
  assert.equal(b.items[0].disposition, "donate");
  assert.deepEqual(
    b.items.map((piece) => b.planning.groups.find((g) => g.itemId === piece.id)?.quantity ?? 1),
    [2, 6, 1, 1],
  );
  assert.equal(b.profile.toCity, "Tacoma");
  assert.equal(b.profile.pickupOn, h.day);
  assert.equal(b.conditions.length, 0);
  const name = bytesOnly ? "practice-guide-bytes.json" : "practice-guide.json";
  if (directory) writeFileSync(join(directory, name), bytes, { flag: "wx" });
}

test("B3096–3097 · check a mover's offer against a reviewed scan in the shipped guide", async () => {
  const directory = process.env.HOMER_TEST_SURVEY_DIRECTORY;
  const name = "practice-survey.json";
  const bytes = readFileSync(
    directory
      ? join(directory, name)
      : new URL("../../schemas/vectors/practice-survey.json", import.meta.url),
  );
  const rows = await Locked.unlockList(Locked.inspect(bytes), phonePass);
  assert.equal(rows.length, 2);
  assert.deepEqual(rows.map((r) => [r.room, r.label, r.quantity, r.type, r.disposition]).sort(), [
    ["Room A", "Dining chairs", 6, "item", "move"],
    ["Room A", "Lamp", 1, "item", "move"],
  ]);
  const h = openingGuide(priceCheck());
  const { dialog, root, click, form, error, review } = h;
  Object.assign(h.setup.values, { toCity: "Tacoma", method: "professional", pickup: h.day });
  await h.select(new File([bytes], "Private kitchen reading.json"));
  assert.match(dialog.innerHTML, /List from a phone/);
  assert.doesNotMatch(dialog.innerHTML, /kitchen|Dining chairs|Lamp|Room A/i);
  await h.submit(phonePass);
  assert.match(dialog.innerHTML, /Lines to review · 2/);
  assert.doesNotMatch(dialog.innerHTML, /kitchen|Dining chairs|Lamp|Room A/i);
  await h.submit();
  assert.match(dialog.innerHTML, /Dining chairs/);
  await approveList(h);
  await click("nav", "movers");
  await click("offer", "");
  const terms = { ...firstTerms, terms: "", total: "850", written: "on", role: "carrier" };
  await h.save(terms);
  assert.match(review.innerHTML, /\$850\.00/, error.textContent);
  assert.doesNotMatch(root.innerHTML, /Example South Sound/);
  await h.save({ ...terms, checkedTerms: "on" });
  assert.equal(dialog.open, false, error.textContent);
  const offer = root.innerHTML.match(/data-act="scope" data-id="([^"]+)"/)?.[1];
  assert.ok(offer);
  await click("scope", offer);
  const chairs = dialog.innerHTML.match(/data-expected="6"[^>]*>[\s\S]*?name="count-([^"]+)"/)?.[1];
  assert.ok(chairs);
  assert.match(dialog.innerHTML, /Lamp/);
  assert.match(dialog.innerHTML, /Dining chairs/);
  form.elements.pasted = { value: "" };
  await h.save({
    boxBasis: "manual",
    plannedBoxes: "34",
    quotedBoxes: "18",
    [`count-${chairs}`]: "4",
  });
  assert.equal(dialog.open, false, error.textContent);
  assert.match(root.innerHTML, /2 fewer on bid/);
  assert.match(root.innerHTML, /16 fewer on bid/);
  assert.match(root.innerHTML, /Still unchecked · 1 loose line/);
  await click("correction", offer);
  assert.match(dialog.innerHTML, /18 boxes. I expect 34/);
  assert.doesNotMatch(dialog.innerHTML, /Dining chairs|Lamp|Room A|kitchen|mailto:/i);
  await click("close");
  assert.equal(h.files.length, 0);
  await click("save");
  await h.submit(password, password);
  await h.submit();
  assert.equal(h.files.length, 1);
  const [copy] = h.files;
  await h.verify(copy);
  assert.match(dialog.innerHTML, /Download matches/);
  const protectedCopy = new Uint8Array(await copy.arrayBuffer());
  const b = await Locked.unlock(Locked.inspect(protectedCopy), password);
  assert.equal(b.offers[0].terms.total.amountCents, 85000);
  assert.equal(b.selected, null);
  assert.equal(b.worksheets.scopes.length, 1);
  assert.deepEqual(b.worksheets.scopes[0].counts, [{ itemId: chairs, quantity: 4 }]);
  assert.equal(b.items.find((row) => row.id === chairs).label, "Dining chairs");
  assert.deepEqual(b.planning.groups, [{ itemId: chairs, quantity: 6 }]);
  assert.equal(b.items.length, 2);
  assert.doesNotMatch(
    serialize(b),
    /kitchen|leather|Private kitchen reading|packed_size|roomplan|homer\.seattle\/list/i,
  );
  if (directory) {
    writeFileSync(join(directory, "practice-survey-move.json"), protectedCopy, { flag: "wx" });
    const checksum = createHash("sha256").update(bytes).digest("hex");
    writeFileSync(join(directory, "survey-input.sha256"), checksum, { flag: "wx" });
  }
});

test("B1849–50 · Apple's protected export becomes a checked, editable guide copy", () =>
  receiveAppleExport(false));
test("B1849–50 · the Apple list also becomes a protected move without randomUUID", () =>
  receiveAppleExport(true));

test("B1853–67 · payment help reaches a checked step from the Spanish urgent line without opening the plan", async () => {
  const app = guide({ crypto: null });
  const { document, click, window, root, printer, files } = app;
  const urgent = document.querySelector("#truck-help");
  const track = aidAdapter(urgent);
  const initial = root.innerHTML;
  await click("contacts", "es", "", "");
  const old = track.button("pay-pressure");
  assert.ok(old);
  await track.tap("pay-pressure");
  assert.ok(track.topic("pressure"), "closed disclosure cannot navigate");
  track.topic("pressure").open = true;
  await track.tap("pay-pressure");
  assert.match(urgent.innerHTML, /Antes de pagar/);
  assert.match(urgent.innerHTML, /Nunca comparta un código/);
  assert.match(urgent.innerHTML, /Did you issue this request/);
  assert.match(urgent.innerHTML, /consumidor.ftc.gov/);
  assert.doesNotMatch(urgent.innerHTML, /data-act=|<form|type="submit"/);
  const firstMessage = track.fields.get("#aid-phrase");
  firstMessage.value = "Cuenta nueva. Pague ahora. 823951";
  track.fields.get('[name="topic-cash"]').checked = true;
  const read = track.button("pay-read");
  await track.tap("pay-read");
  assert.ok(firstMessage.value, "the closed message reader does not receive a click");
  track.fields.get(".phrase-check").open = true;
  await track.tap("pay-read");
  assert.equal(firstMessage.value, "");
  assert.doesNotMatch(urgent.innerHTML, /823951|Cuenta nueva/);
  assert.equal(track.focus, "#aid-word-review");
  assert.equal(track.scroll, "#aid-word-review");
  assert.equal(urgent.innerHTML.match(/Coincidencia ·/g)?.length, 2);
  assert.ok(track.fields.get('[name="topic-cash"]').checked);
  assert.equal(track.fields.get('[name="topic-recipient"]').checked, false);
  const later = track.fields.get("#aid-phrase");
  later.value = "do not transfer 551920";
  await track.tap("switch");
  assert.equal(later.value, "");
  assert.equal(urgent.lang, "en");
  assert.equal(urgent.innerHTML.match(/Word match ·/g)?.length, 2);
  assert.equal(track.fields.get('[name="topic-cash"]').checked, true);
  const switched = urgent.innerHTML;
  await urgent.send("click", read);
  await urgent.send("click", old);
  assert.equal(urgent.innerHTML, switched);
  const field = track.fields.get("#aid-phrase");
  field.value = "Sensitive content 551920";
  document.hidden = true;
  await document.send("visibilitychange");
  assert.equal(field.value, "");
  document.hidden = false;
  field.value = "another excerpt";
  await track.tap("pay-task");
  assert.equal(field.value, "");
  assert.match(urgent.innerHTML, /Contact the payment provider now/);
  assert.doesNotMatch(urgent.innerHTML, /textarea|topic-cash|551920|Word match/);
  track.fields.get('details[data-pay-step="bank"]').open = true;
  track.fields.get('details[data-pay-step="device"]').open = true;
  await track.tap("switch");
  assert.equal(urgent.lang, "es");
  assert.match(urgent.innerHTML, /¿Qué envió o compartió/);
  assert.match(urgent.innerHTML, /reportefraude.ftc.gov/);
  assert.ok(track.fields.get('details[data-pay-step="bank"]').open);
  assert.ok(track.fields.get('details[data-pay-step="device"]').open);
  await window.send("beforeprint");
  assert.match(printer.innerHTML, /Guía de pagos sin respuestas/);
  assert.doesNotMatch(
    printer.innerHTML,
    /details|textarea|823951|data-act|data-aid|data-pay-step|551920/,
  );
  await window.send("afterprint");
  await urgent.send("cancel");
  assert.equal(track.focus, "pay-pressure");
  assert.ok(track.topic("pressure").open);
  track.topic("sent").open = true;
  await track.tap("pay-sent");
  assert.equal(track.fields.get('details[data-pay-step="bank"]').open, false);
  await track.tap("pay-held");
  assert.ok(track.topic("sent").open && track.topic("held").open);
  await track.tap("close");
  assert.equal(urgent.innerHTML, "");
  assert.equal(root.innerHTML, initial);
  assert.equal(files.length, 0);
  assert.equal(await window.send("beforeunload"), false);
});

test("B1873–83 · payment printing never falls back to a private plan and a covered review cannot submit", async () => {
  const app = guide();
  const { dialog, document, window, printer, root, files } = app;
  const sample = readFileSync(
    new URL("../../schemas/fixtures/SeattleGuide/example.json", import.meta.url),
  );
  await app.select(new File([sample], "home.json"));
  await app.submit();
  assert.match(root.innerHTML, /Bellevue/);
  const before = root.innerHTML,
    status = await window.send("beforeunload");
  const urgent = document.querySelector("#truck-help"),
    help = aidAdapter(urgent);
  const track = paymentAdapter(app, surface);
  await window.send("beforeprint");
  assert.match(printer.innerHTML, /pocket checklist/);
  assert.doesNotMatch(printer.innerHTML, /Bellevue/);
  printer.innerHTML = "Earlier private job with Bellevue";
  await track.open();
  assert.equal(printer.innerHTML, "");
  assert.match(dialog.innerHTML, /Sample broker/);
  assert.doesNotMatch(dialog.innerHTML, /<form|type="submit"/);
  assert.equal(track.focus, "#sheet-title");
  track.fields.get(".phrase-check").open = true;
  const phrase = track.fields.get("#phrase");
  phrase.value = "Pay the driver now, sampleID880211";
  track.fields.get('[name="topic-hold"]').checked = true;
  await track.click("readWords");
  assert.equal(phrase.value, "");
  assert.equal(track.focus, "word-review");
  assert.match(dialog.innerHTML, /Word match/);
  assert.doesNotMatch(dialog.innerHTML, /sampleID880211/);
  const old = track.button("paymentTask");
  const typed = track.fields.get("#phrase");
  typed.value = "never print 918271";
  await track.click("paymentLanguage");
  assert.equal(typed.value, "");
  assert.equal(dialog.lang, "es");
  assert.match(dialog.innerHTML, /Datos y avisos de esta mudanza en inglés/);
  assert.match(dialog.innerHTML, /Sample broker/);
  assert.match(dialog.innerHTML, /Coincidencia ·/);
  assert.equal(track.fields.get('[name="topic-hold"]').checked, true);
  const screen = dialog.innerHTML;
  await track.press(old);
  await document.send("submit", { id: "modal" });
  assert.equal(dialog.innerHTML, screen);
  const entry = track.fields.get("#phrase");
  entry.value = "private 84629";
  printer.innerHTML = "Last print 425.99 Bellevue";
  await window.send("beforeprint");
  assert.equal(entry.value, "");
  assert.match(printer.innerHTML, /Guía de pagos sin respuestas/);
  assert.doesNotMatch(
    printer.innerHTML,
    /Sample broker|Bellevue|425.99|918271|880211|84629|Coincidencia|textarea|data-act|type="checkbox"/,
  );
  await window.send("afterprint");
  entry.value = "Another 994029";
  await track.click("contacts");
  assert.equal(entry.value, "");
  assert.equal(urgent.lang, "es");
  assert.ok(dialog.open);
  help.topic("sent").open = true;
  await help.tap("pay-sent");
  assert.match(urgent.innerHTML, /Actúe cuanto antes/);
  await help.tap("pay-task");
  assert.doesNotMatch(urgent.innerHTML, /Sample broker|Bellevue|994029|<textarea|data-act=/);
  await track.click("paymentTask");
  await document.send("submit", { id: "modal" });
  assert.equal(dialog.innerHTML, screen);
  await help.tap("close");
  assert.equal(dialog.innerHTML, screen);
  assert.ok(track.fields.get('[name="topic-hold"]').checked);
  await track.click("paymentTask");
  assert.match(dialog.innerHTML, /Actúe cuanto antes/);
  assert.doesNotMatch(dialog.innerHTML, /Sample broker|Bellevue|data-act="readWords"/);
  await window.send("beforeprint");
  assert.match(printer.innerHTML, /Guía de pagos/);
  assert.doesNotMatch(printer.innerHTML, /Sample broker|Bellevue|994029/);
  await window.send("afterprint");
  await track.click("paymentTask");
  assert.match(dialog.innerHTML, /Sample broker/);
  assert.doesNotMatch(dialog.innerHTML, /Coincidencia ·/);
  assert.equal(track.fields.get('[name="topic-hold"]').checked, false);
  await track.click("close");
  assert.equal(dialog.innerHTML, "");
  assert.equal(root.innerHTML, before);
  assert.equal(await window.send("beforeunload"), status);
  assert.equal(files.length, 0);
  await app.click("save");
  await app.submit(password, password);
  await app.submit();
  const sealed = Locked.inspect(new Uint8Array(await files[0].arrayBuffer()));
  assert.equal(
    serialize(await Locked.unlock(sealed, password)),
    serialize(parseBytes(new Uint8Array(sample))),
  );
});

async function privatePrinting(town = "Bellevue") {
  const h = guide();
  const original = parseBytes(
    readFileSync(new URL("../../schemas/fixtures/SeattleGuide/example.json", import.meta.url)),
  );
  const b = apply(original, "costOption", { title: "Maple truck plan", method: "rental" });
  b.bookings[1].label = "Swallowtail Cottage";
  b.profile.toCity = town;
  const data = serialize(b);
  await h.select(new File([data], "cormorant-private.json"));
  await h.submit();
  assert.ok(h.root.innerHTML.includes(town));
  const jobs = [];
  let event;
  h.window.print = () => {
    const initial = h.printer.innerHTML;
    // The real browser fires this event while print() owns the page.
    event = h.window.send("beforeprint");
    jobs.push({ initial, preview: h.printer.innerHTML });
  };
  const copy = async () => {
    await event;
    assert.equal(h.printer.innerHTML, "");
    const job = jobs.at(-1);
    assert.ok(job?.initial, "expected a print job");
    assert.equal(job.preview, job.initial, "the preview includes only the requested page");
    return job.initial;
  };
  const open = async (key, area = key) => {
    await h.click("nav", area);
    assert.ok(h.ink.current("print", key), JSON.stringify(h.ink.list()));
    await h.click("print", key);
    assert.ok(h.ink.form && h.dialog.open, h.error.textContent);
  };
  const submitReview = async (values = {}) => {
    const old = jobs.length;
    const form = h.ink.form;
    for (const key of Object.keys(values)) assert.ok(h.dialog.innerHTML.includes(`name="${key}"`));
    form.values = values;
    await h.document.send("submit", form);
    assert.equal(jobs.length, old + 1, h.error.textContent);
    assert.equal(h.dialog.open, false);
    return copy();
  };
  return { ...h, b, data, jobs, copy, open, submitReview };
}

const paperSecrets =
  /Bellevue|Swallowtail Cottage|Sample broker|No packing|Extra service|Maple truck plan|Oak table|Example truck|cormorant-private|Jan 8, 2027|HilltopAntique|Tacoma/;
async function plainShortcut(h) {
  h.printer.innerHTML = "Sample broker • previous job. HilltopAntique";
  await h.window.send("beforeprint");
  const page = h.printer.innerHTML;
  assert.match(page, /Moving day · pocket checklist/);
  assert.match(page, /Files → Print plan/);
  assert.match(page, /Archivos → Imprimir el plan/);
  assert.doesNotMatch(page, paperSecrets);
  await h.window.send("beforeprint");
  assert.equal(h.printer.innerHTML, page);
  await h.window.send("afterprint");
  await h.window.send("afterprint");
  assert.equal(h.printer.innerHTML, "");
  return page;
}

test("B1885–88 · old private jobs never substitute for the browser’s general print command", async () => {
  const setup = guide();
  const publicPage = await plainShortcut(setup);
  setup.setup.values = { method: "professional", fromCity: "HilltopAntique", toCity: "Tacoma" };
  assert.equal(await plainShortcut(setup), publicPage);
  await setup.click("example");
  await setup.click("tryMove", "delivery");
  assert.match(setup.root.innerHTML, /Fictional/);
  assert.equal(await plainShortcut(setup), publicPage);
  const h = await privatePrinting();
  const before = h.root.innerHTML;
  assert.equal(await plainShortcut(h), publicPage);
  for (const [name, id, phrase] of [
    ["entry", "extra_requested", /extra charge|requested|demand/i],
    ["book", h.b.bookings[1].id, /Swallowtail Cottage/],
    ["offer", h.b.offers[0].id, /Sample broker/],
    ["questions", h.b.offers[0].id, /Questions for the mover/],
    ["calendar", "", /calendar/i],
    ["list", "", /Bring in a list/],
  ]) {
    await h.click(name, id);
    assert.ok(h.dialog.open, name);
    assert.match(h.dialog.innerHTML, phrase);
    const details = h.dialog.innerHTML,
      state = await h.window.send("beforeunload");
    assert.equal(await plainShortcut(h), publicPage);
    assert.equal(h.dialog.innerHTML, details);
    assert.equal(await h.window.send("beforeunload"), state);
    await h.click("close");
    assert.equal(h.dialog.open, false, name);
  }
  assert.equal(h.root.innerHTML, before);
  assert.deepEqual(h.jobs, []);
  assert.deepEqual(h.files, []);
});

test("B1890–94 · reproduce every explicit private sheet, reset options and preserve download status", async () => {
  const h = await privatePrinting();
  const firstStatus = await h.window.send("beforeunload");
  for (const [key, area, header, options, detail] of [
    ["plan", "plan", /Move plan/, { notes: "on" }, /Swallowtail Cottage/],
    ["movers", "movers", /Written offers/, { notes: "on" }, /No packing/],
    ["money", "money", /Move ledger/, { notes: "on" }, /Extra service/],
    ["truck", "truck", /At the truck/, { notes: "on", names: "on" }, /Oak table|Example truck/],
    ["labels", "items", /Box 01/, { detail: "on" }, /Mugs|Oak table/],
    ["costs", "costs", /Cost options/, {}, /Maple truck plan/],
  ]) {
    await h.open(key, area);
    const form = h.ink.form;
    form.values = options;
    if (key === "labels") {
      await h.window.send("beforeprint");
      assert.match(h.printer.innerHTML, /Box 01/);
      assert.doesNotMatch(h.printer.innerHTML, paperSecrets);
    } else await plainShortcut(h);
    assert.equal(h.ink.form, form);
    const full = await h.submitReview(options);
    assert.match(full, header);
    assert.match(full, detail);
    if (key === "truck") {
      assert.match(full, /Example truck/);
      assert.match(full, /Oak table/);
    }
    assert.doesNotMatch(full, /cormorant-private|<input|<form|data-act=/);
    await plainShortcut(h);
    await h.open(key, area);
    assert.doesNotMatch(h.dialog.innerHTML, /type="checkbox" checked/);
    const minimal = await h.submitReview();
    assert.match(minimal, header);
    if (key === "costs") assert.equal(minimal, full);
    else assert.doesNotMatch(minimal, detail);
    assert.equal(await h.window.send("beforeunload"), firstStatus);
  }
  assert.equal(h.jobs.length, 12);
  await h.click("questions", h.b.offers[0].id);
  assert.ok(h.ink.draft && h.ink.current("print", "draft"));
  h.ink.draft.value = "HilltopAntique <span>Review my terms</span>";
  const original = h.ink.draft;
  await plainShortcut(h);
  await h.click("print", "draft");
  const draft = await h.copy();
  assert.match(draft, /Draft for review/);
  assert.match(draft, /HilltopAntique &lt;span&gt;Review my terms/);
  assert.doesNotMatch(draft, /Bellevue|Sample broker|Swallowtail Cottage/);
  assert.equal(h.ink.draft, original);
  assert.equal(h.dialog.open, true);
  await h.click("close");
  await h.click("save");
  await h.click("plainCopy");
  await h.submit();
  assert.equal(h.files.length, 1);
  assert.equal(serialize(parseBytes(new Uint8Array(await h.files[0].arrayBuffer()))), h.data);
});

test("B1893–95 · an old button, declined review or covered confirmation cannot choose a printout", async () => {
  const h = await privatePrinting();
  const { root, dialog, window, document, jobs, printer, ink, click } = h;
  const oldButton = ink.current("print", "plan");
  assert.ok(oldButton);
  await h.open("plan");
  const first = ink.form;
  first.values = { notes: "on" };
  const state = await window.send("beforeunload");
  await dialog.send("input", { form: first, type: "checkbox", name: "notes", checked: true });
  assert.equal(await window.send("beforeunload"), state);
  await dialog.send("cancel");
  assert.equal(dialog.open, false);
  await document.send("submit", first);
  assert.equal(jobs.length, 0);
  const start = root.innerHTML;
  const press = (button) => document.send("click", { closest: () => button });
  oldButton.isConnected = true;
  const contains = root.contains;
  root.contains = (node) => node === oldButton || contains(node);
  await press(oldButton);
  assert.equal(dialog.open, false);
  const button = ink.current("print", "plan");
  button.dataset.id = "money";
  await press(button);
  button.dataset.id = "unrecognized";
  await press(button);
  button.dataset.id = "plan";
  button.hidden = true;
  await press(button);
  button.hidden = false;
  button.disabled = true;
  await press(button);
  button.disabled = false;
  assert.equal(dialog.open, false);
  await press(button);
  const second = ink.form;
  assert.ok(second && second !== first);
  const current = dialog.innerHTML;
  await document.send("submit", first);
  await document.send("submit", { id: "modal", values: { notes: "on" } });
  assert.equal(dialog.innerHTML, current);
  const overlay = document.querySelector("#truck-help");
  const track = aidAdapter(overlay);
  await click("contacts", "es");
  assert.ok(overlay.open);
  await document.send("submit", second);
  await window.send("beforeprint");
  assert.match(printer.innerHTML, /Póngase a salvo/);
  assert.doesNotMatch(printer.innerHTML, paperSecrets);
  await track.tap("close");
  for (const name of ["#loss-help", "#quote-math"]) {
    const panel = document.querySelector(name);
    panel.open = true;
    await document.send("submit", second);
    printer.innerHTML = "HilltopAntique";
    await window.send("beforeprint");
    assert.match(printer.innerHTML, /pocket checklist/);
    assert.doesNotMatch(printer.innerHTML, paperSecrets);
    panel.open = false;
  }
  assert.equal(jobs.length, 0);
  assert.equal(dialog.innerHTML, current);
  assert.equal(root.innerHTML, start);
  const copy = await h.submitReview();
  assert.match(copy, /Bellevue/);
  assert.doesNotMatch(copy, /Swallowtail Cottage/);
  await document.send("submit", second);
  assert.equal(jobs.length, 1);
});

test("B1887, B1895, B1899 · switch file language and households without inheriting a print job", async () => {
  const h = await privatePrinting();
  await h.open("plan");
  const earlier = h.ink.form;
  earlier.values = { notes: "on" };
  const old = await h.submitReview(earlier.values);
  assert.match(old, /Bellevue/);
  await h.click("files");
  const english = h.fileUI.find("print", "plan");
  await h.click("fileLanguage");
  assert.ok(h.dialog.innerHTML.includes("Imprimir el plan"));
  assert.ok(h.dialog.innerHTML.includes("lista en blanco"));
  await h.document.send("click", { closest: () => english });
  assert.equal(h.dialog.lang, "es");
  await h.click("print", "plan");
  assert.match(h.dialog.innerHTML, /Move plan/);
  const form = h.ink.form;
  assert.ok(form);
  await h.click("close");
  const second = parseBytes(new TextEncoder().encode(h.data));
  second.profile.toCity = "Tacoma";
  second.bookings[1].label = "HilltopAntique";
  await h.click("files");
  await h.click("open");
  await h.select(new File([serialize(second)], "another.json"));
  assert.match(h.dialog.innerHTML, /Tacoma/);
  await h.submit();
  assert.match(h.root.innerHTML, /Tacoma/);
  h.printer.innerHTML = old;
  await plainShortcut(h);
  await h.click("files");
  await h.click("print", "plan");
  await h.document.send("submit", earlier);
  await h.document.send("submit", form);
  assert.equal(h.jobs.length, 1);
  const sheet = await h.submitReview({ notes: "on" });
  assert.match(sheet, /HilltopAntique/);
  assert.match(sheet, /Tacoma/);
  assert.doesNotMatch(sheet, /Swallowtail Cottage|Bellevue/);
  await h.click("files");
  await h.click("blank");
  assert.doesNotMatch(await h.copy(), paperSecrets);
  assert.match(h.jobs.at(-1).preview, /pocket checklist/);
});

test("B1894, B1896–97 · a refusal, missing events or a thrown print leaves the move unchanged", async () => {
  const h = await privatePrinting();
  const { window, root, printer, ink, document } = h;
  await h.open("money");
  const status = await window.send("beforeunload");
  const saved = root.innerHTML;
  let attempted = 0;
  window.print = () => {
    assert.match(printer.innerHTML, /Extra service/);
    attempted++;
    throw new Error("No printer available.");
  };
  ink.form.values = { notes: "on" };
  await document.send("submit", ink.form);
  assert.equal(attempted, 1);
  assert.equal(printer.innerHTML, "");
  assert.equal(root.innerHTML, saved);
  assert.equal(await window.send("beforeunload"), status);
  await plainShortcut(h);
  await h.open("money");
  window.print = () => {
    attempted++;
  };
  await document.send("submit", ink.form);
  assert.equal(attempted, 2);
  assert.equal(printer.innerHTML, "");
  await plainShortcut(h);
  await h.click("questions", h.b.offers[0].id);
  const draft = ink.draft;
  draft.value = "";
  await h.click("print", "draft");
  assert.equal(h.dialog.open, true);
  assert.equal(attempted, 2);
  assert.equal(printer.innerHTML, "");
  draft.value = "New words to keep on screen";
  await h.dialog.send("input", draft);
  assert.ok(await window.send("beforeunload"));
  await plainShortcut(h);
  assert.equal(ink.draft, draft);
  assert.equal(draft.value, "New words to keep on screen");
  assert.ok(await window.send("beforeunload"));
  assert.equal(h.files.length, 0);
});

test("B1885–86 · the disputed call and a closed move both leave the printed checklist blank", async () => {
  const h = await privatePrinting();
  const track = paymentAdapter(h, surface);
  await track.open();
  assert.match(h.dialog.innerHTML, /Sample broker/);
  const link = track.button("concern");
  assert.ok(link);
  await track.press(link);
  assert.match(h.dialog.innerHTML, /disputed the offer or payee/);
  assert.match(h.dialog.innerHTML, /data-act="concernCheck"/);
  await plainShortcut(h);
  await h.click("close");
  const next = guide();
  h.b.stage = "closed";
  await next.select(new File([serialize(h.b)], "list.json"));
  await next.submit();
  assert.match(next.root.innerHTML, /Bellevue/);
  assert.match(next.root.innerHTML, /closed|reopen/i);
  await plainShortcut(next);
});

test("B1951–1965, B1977–1982 • packaged rental check, a covered visit and one deliberate print", async () => {
  const app = depositAdapter(rentalGuide(), surface);
  const {
    window,
    root,
    setup,
    printer,
    dialog,
    document,
    files,
    answer,
    click,
    turn,
    input,
    press,
    field,
    pick,
    active,
    letter,
    respond,
  } = app;
  setup.values.fromCity = "Private town";
  const before = root.innerHTML;
  await click("walkHome", "en");
  await turn("home", "leaving");
  await input("region", "seattle");
  await input("checklist", "lost");
  await app.launch();
  const first = dialog.innerHTML;
  assert.match(first, /Your rental deposit/);
  assert.doesNotMatch(first, /Private town|<form|type="submit"|value="seattle" checked/);
  await answer("place-seattle");
  await answer("kind-refundable");
  await answer("paid", "$1,800");
  const old = field("paid");
  await answer("statement-breakdown");
  assert.equal(old.value, "");
  old.value = "997531.68";
  await dialog.send("input", old);
  assert.equal(field("paid").value, "$1,800");
  await answer("kind-0", "carpet");
  await answer("value-0", "160");
  await press("add");
  assert.equal(active(), "deposit-kind-1");
  await answer("kind-1", "damage");
  await answer("value-1", "120");
  await press("add");
  await answer("kind-2", "utility");
  await answer("value-2", "95");
  await answer("written", "1375");
  await answer("returned-received");
  await answer("amount", "1275");
  await answer("complete", true);
  assert.equal(await window.send("beforeunload"), true);
  const filled = dialog.innerHTML;
  await press("", "", "contacts");
  assert.ok(app.urgent.open);
  assert.doesNotMatch(app.urgent.innerHTML, /1375|Private town|1,800/);
  await press("review");
  assert.equal(dialog.innerHTML, filled);
  await app.aid("close");
  await press("review");
  assert.match(dialog.innerHTML, /\$375\.00[\s\S]*\$1,425\.00[\s\S]*\$1,375\.00[\s\S]*\$1,275\.00/);
  assert.match(dialog.innerHTML, /\$50\.00[\s\S]*\$100\.00/);
  assert.match(dialog.innerHTML, /206-684-5700/);
  assert.doesNotMatch(dialog.innerHTML, /Private town|997,531|\$150\.00/);
  await press("preview");
  assert.match(letter(), /damage[\s\S]*carpet[\s\S]*utility bill/i);
  assert.doesNotMatch(letter(), /\$|Private town|Seattle|RCW|206-/);
  const original = letter();
  const privateConsent = field("include");
  const oldPrint = pick("print");
  await answer("include", true);
  const authorized = letter();
  assert.match(authorized, /\$1,800\.00[\s\S]*\$375\.00[\s\S]*\$1,275\.00/);
  assert.doesNotMatch(authorized, /\$50\.00|\$100\.00/);
  const approved = pick("print");
  const jobs = [];
  window.print = () => {
    window.send("beforeprint");
    jobs.push(printer.innerHTML);
  };
  await app.submit(oldPrint);
  await document.send("submit", { id: "modal" });
  await dialog.send("keydown", field("letter"), { key: "Enter" });
  assert.deepEqual(jobs, []);
  await window.send("beforeprint");
  assert.doesNotMatch(
    printer.innerHTML,
    /1,275|letter|reviewing the security deposit|Private town/i,
  );
  await window.send("afterprint");
  await press("print");
  assert.equal(jobs.length, 1);
  assert.match(jobs[0], /\$1,800\.00[\s\S]*\$1,275\.00/);
  assert.doesNotMatch(jobs[0], /Seattle|RCW|Private town|data-act=|206-|tel:|https:/);
  assert.equal(printer.innerHTML, "");
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /1,275|reviewing the security deposit/);
  await window.send("afterprint");
  await press("language");
  assert.equal(dialog.lang, "es");
  assert.doesNotMatch(letter(), /\$|Seattle|RCW/);
  assert.match(letter(), /alfombra/);
  await app.submit(approved);
  privateConsent.checked = true;
  await dialog.send("change", privateConsent);
  assert.equal(field("include").checked, false);
  assert.equal(jobs.length, 1);
  await answer("include", true);
  await press("back");
  await press("preview");
  assert.doesNotMatch(letter(), /\$/);
  await press("language");
  assert.equal(letter(), original);
  const letterNode = field("letter");
  letterNode.textContent += "Changed";
  await press("print");
  assert.equal(jobs.length, 1);
  respond(false);
  await dialog.send("cancel");
  assert.match(dialog.innerHTML, /Review your request/);
  respond(true);
  await press("", "", "close");
  assert.equal(letterNode.textContent, "");
  assert.ok(dialog.open);
  assert.equal(active(), "deposit-open");
  assert.match(dialog.innerHTML, /206-684-5700/);
  assert.match(dialog.innerHTML, /value="lost" selected/);
  assert.doesNotMatch(dialog.innerHTML, /1,275|reviewing the security deposit/);
  await app.launch();
  assert.equal(dialog.innerHTML, first);
  await dialog.send("cancel");
  respond(false);
  await dialog.send("cancel");
  assert.ok(dialog.open);
  respond(true);
  await dialog.send("cancel");
  assert.equal(dialog.open, false);
  assert.equal(setup.values.fromCity, "Private town");
  assert.equal(root.innerHTML, before);
  assert.equal(files.length, 0);
});

test("B1966–1970, B1977–1985 • edit long deductions, reject pasted rows, forget calculations on exit", async () => {
  const app = depositAdapter(rentalGuide(), surface);
  const { window, dialog, answer, click, press, field, active, letter, respond } = app;
  await click("walkHome", "es");
  await app.launch();
  await answer("kind-refundable");
  await answer("paid", "1000,50");
  await answer("statement-breakdown");
  await press("review");
  assert.equal(active(), "deposit-kind-0");
  await press("remove", "0");
  assert.equal(active(), "deposit-lines");
  await press("review");
  assert.equal(active(), "deposit-lines");
  for (let i = 0; i < 20; i++) {
    await press("add");
    assert.equal(active(), `deposit-kind-${i}`);
    await answer(`kind-${i}`, "damage");
    await answer(`value-${i}`, i === 8 ? "\n1\n2" : String(i + 1));
  }
  await answer("complete", true);
  assert.doesNotMatch(dialog.innerHTML, /data-id="add"/);
  await press("review");
  assert.equal(active(), "deposit-value-8");
  assert.equal(field("value-8").value, "\n1\n2");
  assert.match(dialog.innerHTML, /Usa un máximo/);
  await answer("value-8", "2,00");
  assert.equal(field("complete").checked, false);
  assert.match(field("repeat").innerHTML, /2, 9/);
  await press("review");
  assert.equal(active(), "deposit-complete");
  respond(false);
  await press("remove", "0");
  assert.equal(field("value-0").value, "1");
  await press("restart");
  assert.equal(field("value-19").value, "20");
  respond(true);
  await press("remove", "19");
  assert.equal(active(), "deposit-kind-18");
  await answer("complete", true);
  await press("review");
  assert.match(dialog.innerHTML, /\$183\.00[\s\S]*\$817\.50/);
  await press("preview");
  assert.doesNotMatch(letter(), /\$/);
  await answer("include", true);
  await press("back");
  await press("edit");
  assert.equal(field("value-8").value, "2,00");
  await answer("kind-alternative");
  await press("review");
  assert.doesNotMatch(dialog.innerHTML, /\$|183\.00|817\.50/);
  await press("preview");
  assert.doesNotMatch(letter(), /\$|183\.00|817\.50|alfombra/);
  assert.match(letter(), /cuota/);
  assert.equal(field("include"), undefined);
  await press("restart");
  assert.equal(field("kind-unsure").checked, true);
  await answer("kind-refundable");
  await answer("paid", '</textarea><button data-act="reset">');
  await press("review");
  assert.doesNotMatch(dialog.innerHTML, /data-act="reset"/);
  assert.equal(active(), "deposit-paid");
  const previous = field("paid");
  await window.send("pagehide");
  assert.equal(previous.value, "");
  assert.equal(previous.defaultValue, "");
  assert.equal(dialog.innerHTML, "");
  assert.equal(dialog.open, false);
  assert.equal(app.files.length, 0);
});
test("B1953, B1954, B1976–B1980 • no-paper request from Spanish search leaves setup untouched", async () => {
  const h = helpAdapter(guide({ crypto: {} }), surface);
  const app = depositAdapter(h, surface);
  const { answer, press, letter } = app;
  const first = h.root.innerHTML;
  await h.open("es");
  await h.type("mi casero no me devuelve el deposito");
  assert.equal(h.controlsByKey()[0], "refund");
  await h.tap("topic", "refund");
  assert.equal(h.layer.innerHTML, "");
  await answer("place-county");
  await answer("kind-refundable");
  await answer("statement-missing");
  await press("review");
  assert.match(h.dialog.innerHTML, /206-443-9603/);
  assert.doesNotMatch(h.dialog.innerHTML, /206-684-5700/);
  await press("preview");
  assert.match(letter(), /Solicito un desglose/);
  assert.doesNotMatch(letter(), /\$|mi casero|206-|King County/);
  h.window.confirm = () => true;
  await press("", "", "close");
  assert.equal(h.dialog.open, false);
  assert.equal(h.root.innerHTML, first);
  assert.equal(await h.window.send("beforeunload"), false);
});

test("B2342–2343, B2350 · the temporary check spells out the data day in both languages and leaves nothing in print", async () => {
  const g = recordedGuide();
  const { form, dialog, click, window, save, paste, find, printer } = g;
  await click("checkMover");
  g.start();
  for (const [name, value] of [
    ["route", "us"],
    ["role", "carrier"],
  ])
    await dialog.send("input", { name, value, type: "radio", checked: true, form });
  await save();
  const preview = find("listing-preview");
  const show = async (text) => {
    find("listing-control").open = true;
    assert.equal(await paste(text, "paste", find("listing-paste")), true);
    return preview.innerHTML;
  };
  const base = sampleRecords.us;
  assert.match(
    await show(base.replace("12/12/2026", "3/4/2026")),
    /Date on copied data[\s\S]+March 4, 2026/,
  );
  assert.match(preview.innerHTML, /may have changed/);
  assert.match(preview.innerHTML, /name="useListing"/);
  await click("verifyLanguage");
  assert.match(dialog.innerHTML, /Fecha de los datos copiados[\s\S]+4 de marzo de 2026/);
  assert.match(dialog.innerHTML, /El registro puede haber cambiado/);
  await window.send("beforeprint");
  assert.doesNotMatch(printer.innerHTML, /marzo|March 4|0007341|555-0138|RÍO|3\/4\/2026/);
  await window.send("afterprint");
  const partial = base.replace("The data is from 12/12/2026\n", "");
  assert.match(await show(partial), /no incluye la fecha/);
  assert.doesNotMatch(preview.innerHTML, /marzo|2026/);
  await click("verifyLanguage");
  assert.match(dialog.innerHTML, /no date for the data/);
  assert.match(await show(base.replace("12/12/2026", "1/1/9999")), /later than today/);
  await click("verifyLanguage");
  assert.match(dialog.innerHTML, /posterior al día de hoy/);
  assert.match(dialog.innerHTML, /1 de enero de 9999/);
  const impossible = base
    .replace("12/12/2026", "2/29/2025")
    .replace(
      "authorized by FMCSA to transport",
      "NOT authorized by FMCSA to transport or arrange the transportation of",
    );
  assert.match(await show(impossible), /no existe en el calendario/);
  assert.match(preview.innerHTML, /restricción o falta de autorización/);
  assert.doesNotMatch(preview.innerHTML, /name="useListing"|9999|2\/29\/2025/);
  await click("verifyLanguage");
  assert.match(dialog.innerHTML, /not a calendar day/);
  assert.match(dialog.innerHTML, /restriction or lack of authority/);
  assert.doesNotMatch(dialog.innerHTML, /name="useListing"/);
  await save();
  assert.match(dialog.innerHTML, /not a calendar day/);
  assert.match(dialog.innerHTML, /restriction or lack of authority/);
  await click("verifyBack");
  await click("verifyRemove");
  assert.equal(preview.innerHTML, "");
  await click("verifyLanguage");
  assert.doesNotMatch(dialog.innerHTML, /9999|marzo|calendario|0007341|555-0138|RÍO/);
  await dialog.send("cancel");
  assert.equal(g.files.length, 0);
});
test("B2344–2346, B2350 · a separate carrier needs its own review even with a date on the record", async () => {
  const g = recordedGuide();
  const { form, root, dialog, opened, find, offer, press, type, save, preview, verdict } = g;
  await opened("bids", "a028d99d-9532-41f0-a3aa-000000000008", "carrier", {
    carrierPaper: "US DOT-0000004",
    phoneOffered: "206.555.0138",
  });
  const initial = root.innerHTML;
  const bad = carrierUS.replace("12/12/2026", "2/29/2025");
  for (const [text, other] of [
    [bad, null],
    [
      bad.replace("to transport Household Goods", "to arrange transportation of Household Goods"),
      /role you entered differ/,
    ],
    [
      bad.replace(
        "authorized by FMCSA to transport",
        "NOT authorized by FMCSA to transport or arrange the transportation of",
      ),
      /restriction or lack of authority/,
    ],
  ]) {
    const key = await offer(text);
    assert.match(verdict(), /not a calendar day/);
    if (other) assert.match(verdict(), other);
    assert.doesNotMatch(
      preview() + verdict(),
      /directory-phone|useListingFields|Fill [123]|2\/29\/2025/,
    );
    find("directory-phone").checked = true;
    await press("useListingFields", key);
    await save();
    assert.equal(form.values.phoneListed, "");
    assert.equal(form.values.registeredName, "");
    assert.equal(form.values.registration, "");
    assert.equal(root.innerHTML, initial);
    assert.equal(dialog.open, true);
    assert.match(find("directory-status").textContent, /before saving/);
    await press("removeListingFields", key);
    assert.equal(preview(), "");
  }
  await type("phoneOffered", "206-555-0131");
  const latest = await offer(carrierUS.replace("12/12/2026", "2/29/2000"));
  assert.match(preview(), /February 29, 2000/);
  assert.match(preview(), /may have changed/);
  assert.match(verdict(), /phone on the offer differs/i);
  await type("carrierPaper", "USDOT 20");
  assert.match(verdict(), /paperwork differs/);
  await press("useListingFields", latest);
  assert.equal(form.values.registration, "");
  await type("carrierPaper", "US DOT-0000004");
  await press("useListingFields", latest);
  assert.equal(preview(), "");
  assert.equal(form.values.registration, "USDOT 0000004");
  assert.equal(form.values.authority, "unclear");
  assert.equal(form.values.callback, "unanswered");
  assert.equal(form.values.result, "unresolved");
  assert.doesNotMatch(JSON.stringify(form.values), /2000|stamp/);
  await dialog.send("cancel");
  assert.equal(root.innerHTML, initial);
  assert.equal(g.files.length, 0);
});

test("B10 · taking the family example to a second tab keeps the first tab and both sample markers", async () => {
  const phrase = "Fictional chair rehearsal only 28";
  const first = guide();
  await first.click("example");
  await first.click("tryMove", "family");
  for (const pattern of [/Fictional example/, /4 of 7 received/, /Dining chairs/])
    assert.match(first.root.innerHTML, pattern);
  await first.click("save");
  await first.submit(phrase, phrase);
  assert.equal(first.files.length, 0);
  await first.submit();
  assert.equal(first.files.length, 1);
  const [download] = first.files;
  assert.equal(download.name, "Homer-example-protected.json");
  assert.doesNotMatch(
    await download.text(),
    /Fictional chair|Dining chairs|Cookbooks|Trace and repair/,
  );
  await first.verify(download);
  assert.match(first.dialog.innerHTML, /Download matches/);
  await first.click("close");
  const kept = first.root.innerHTML;

  const second = guide();
  await second.select(download);
  assert.doesNotMatch(second.dialog.innerHTML, /Dining chairs|Cookbooks/);
  await second.submit(phrase);
  assert.match(second.dialog.innerHTML, /fictional example/i);
  await second.submit();
  assert.ok(!second.dialog.open, second.error.textContent);
  await second.click("nav", "truck");
  assert.match(second.root.innerHTML, /Fictional example/);
  assert.match(second.root.innerHTML, /4 of 7 received/);
  assert.match(second.root.innerHTML, /1 unchecked, 2 missing, 1 damaged/);
  await second.click("reset");
  await second.click("copyNext");
  assert.match(second.root.innerHTML, /Your Seattle move/);
  assert.equal(first.root.innerHTML, kept);
  assert.equal(second.files.length, 0);
});

test("B2489–2500 · a website, an arriving rental and my own rental reach different tools", async () => {
  for (const [text, lang, first, concern, expected] of [
    ["Their website has no address", "en", "company", null, /Warning signs before you pay/],
    ["Cotización solo por teléfono", "es", "company", null, /Señales de alerta antes de pagar/],
    ["The driver brought a rental truck", "en", "urgent", "crew", /name of the company to be paid/],
    ["Llegaron en un camión alquilado", "es", "urgent", "crew", /empresa que recibirá el pago/],
    ["They want a large deposit", "en", "urgent", "pressure", /Pause the transfer/],
    ["Ya pagué el anticipo grande", "es", "urgent", "sent", /Sospecha una estafa/],
    ["No me dejan salir", "es", "urgent", null, /Peligro inmediato/],
    ["My rental truck arrived", "en", "trips", null, /id="drive-result"/],
    ["Llegué en mi camión de alquiler", "es", "trips", null, /id="drive-result"/],
  ]) {
    const h = helpAdapter(guide({ crypto: {} }), surface);
    const controls = aidAdapter(h.urgent);
    h.setup.values = { fromCity: "Practice Marigold", method: "professional" };
    const snapshot = h.root.innerHTML;
    await h.open(lang);
    await h.type(`Lupine247 ${text}`);
    assert.equal(h.controlsByKey()[0], first, text);
    const field = h.field();
    await h.tap("topic", first);
    assert.equal(field.value, "");
    assert.equal(h.layer.innerHTML, "");
    const panel = first === "urgent" ? h.urgent : h.dialog;
    assert.equal(panel.open, true);
    assert.equal(panel.lang, lang);
    assert.match(panel.innerHTML, expected, text);
    assert.doesNotMatch(panel.innerHTML, /Lupine247|Marigold/);
    if (concern) assert.equal(controls.topic(concern).open, true);
    if (first === "urgent") await controls.tap("close");
    else await h.click("close");
    assert.equal(panel.open, false);
    assert.equal(h.setup.values.fromCity, "Practice Marigold");
    assert.equal(h.root.innerHTML, snapshot);
    assert.deepEqual(h.files, []);
  }
});

test("B2498 · a translation keeps the open warning signs, a new check clears them", async () => {
  const h = guide();
  const original = h.dialog.querySelector;
  let markup = "";
  let signs;
  Object.defineProperty(h.dialog, "innerHTML", {
    get: () => markup,
    set: (text) => {
      markup = text;
      signs = text.includes('class="verify-signs"')
        ? { open: /<details[^>]*\bopen\b[^>]*><summary>/.test(text) }
        : null;
    },
  });
  h.dialog.querySelector = (key) => (key === ".verify-signs" ? signs : original(key));
  await h.click("checkMover");
  assert.equal(signs.open, false);
  signs.open = true;
  const first = signs;
  await h.click("verifyLanguage");
  assert.notEqual(first, signs);
  assert.equal(signs.open, true);
  assert.match(markup, /No firmes en blanco/);
  signs.open = false;
  await h.click("verifyLanguage");
  assert.equal(signs.open, false);
  signs.open = true;
  await h.click("close");
  assert.equal(signs, null);
  await h.click("checkMover");
  assert.equal(signs.open, false);
  assert.deepEqual(h.files, []);
});

function pastePractice() {
  const app = openingGuide();
  const { dialog, document, crewForm, scratch, error } = app;
  let step = null,
    fix = null;
  const query = dialog.querySelector,
    contains = dialog.contains,
    create = document.createElement;
  dialog.querySelector = (selector) => {
    if (selector === "#modal" && dialog.innerHTML.includes('name="pieces1"')) {
      if (!step) {
        step = { ...surface(), id: "modal", values: {} };
        scratch.add(step);
      }
      return step;
    }
    if (selector === "#modal" && dialog.innerHTML.includes('name="lines"')) {
      if (step) step.isConnected = false;
      step = null;
      return crewForm;
    }
    return query(selector);
  };
  document.createElement = (name) => Object.assign(create(name), { dataset: {} });
  error.append = (_, el) => {
    fix = el;
  };
  dialog.contains = (element) =>
    contains(element) || (!!element.form && element.form === dialog.querySelector("#modal"));
  const start = async (lang, lines) => {
    await app.click("quickList");
    crewForm.values = { lines, room: "Study", type: "item", format: "auto" };
    assert.ok(dialog.innerHTML.includes(`data-act="checkCopied" data-id="${lang}"`));
    await app.click("checkCopied", lang, "", crewForm);
    return step;
  };
  return { ...app, start, fix: () => fix };
}

test("B3053 · a copied selection reaches the shipped inventory only after two deliberate reviews", async () => {
  for (const lang of ["en", "es"]) {
    const { start, dialog, document, crewForm, save, copy, error, fix } = pastePractice();
    const es = lang === "es";
    const chair = es ? "Sillas" : "Chairs";
    const lamp = es ? "Lámparas" : "Lamps";
    const step = await start(lang, `77 ${chair}\n4 ${lamp}\nMirror`);
    assert.ok(step, error.textContent);
    assert.equal(dialog.lang, lang);
    assert.match(dialog.innerHTML, /name="pieces2"/);
    assert.doesNotMatch(dialog.innerHTML, /name="checkedList"/);
    await document.send("submit", crewForm);
    assert.match(dialog.innerHTML, /name="pieces2"/);
    step.values = {
      room: "Study",
      name1: chair,
      pieces1: "4",
      name2: lamp,
      pieces2: "",
      skip3: "on",
    };
    await document.send("submit", step);
    assert.match(error.textContent, es ? /Línea 2/ : /Line 2/);
    assert.equal(fix().dataset.id, "pieces2");
    step.values.pieces2 = "2";
    document.hidden = true;
    await document.send("submit", step);
    document.hidden = false;
    assert.match(dialog.innerHTML, /name="pieces2"/);
    await document.send("submit", step);
    assert.equal(dialog.lang, "en");
    assert.match(dialog.innerHTML, /6 loose/);
    assert.doesNotMatch(dialog.innerHTML, /77 |Mirror/);
    const before = dialog.innerHTML;
    await document.send("submit", step);
    assert.equal(dialog.innerHTML, before);
    crewForm.values = { checkedList: "on" };
    await dialog.send("input", { form: crewForm, name: "checkedList", checked: true });
    await save(crewForm.values);
    assert.equal(dialog.open, false, error.textContent);
    const b = await copy();
    assert.deepEqual(
      b.items.map((r) => r.label),
      [chair, lamp],
    );
    assert.deepEqual(
      b.planning.groups.map((r) => r.quantity),
      [4, 2],
    );
  }
});

test("B3054 · back and a delayed submit cannot silently replace a copied list", async () => {
  const { start, dialog, window, click, document, crewForm } = pastePractice();
  const step = await start("es", "77 Sillas");
  assert.ok(step);
  step.values = { room: "Sala", name1: "Silla", pieces1: "3" };
  await dialog.send("input", { form: step, name: "pieces1" });
  window.confirm = () => false;
  await click("close");
  assert.match(dialog.innerHTML, /name="pieces1"/);
  window.confirm = () => true;
  await click("close");
  assert.match(dialog.innerHTML, /77 Sillas/);
  assert.equal(dialog.lang, "en");
  const edit = dialog.innerHTML;
  await document.send("submit", step);
  assert.equal(dialog.innerHTML, edit);
  await click("checkCopied", "en", "", step);
  assert.equal(dialog.innerHTML, edit);
  crewForm.values = { lines: "3 Lamps", room: "Hall" };
  await click("checkCopied", "en", "", crewForm);
  assert.match(dialog.innerHTML, /3 Lamps/);
  await document.send("submit", step);
  assert.match(dialog.innerHTML, /3 Lamps/);
  assert.doesNotMatch(dialog.innerHTML, /Sillas|name="checkedList"/);
});
