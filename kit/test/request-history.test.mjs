import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as FileView from "../src/fileview.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { guide } from "./guide-runtime.mjs";
import { apply, reopen, show } from "./helpers.mjs";

const add = (b, kind, amount, reason) =>
  apply(b, "entry", { kind, amount, reason, time: "2027-02-05T10:15" }, kind);
const extra = (b, reason) => add(b, "extra_requested", "2400", reason);
const note = (b, id, state) =>
  apply(b, "issue", { state, remedy: "Private response", amount: "17.03" }, id);
const requests = (b) => b.entries.filter((r) => r.kind === "extra_requested").map((r) => r.id);
const page = (b) => show(b, "money");
const preview = (b) => U.content(P.openPreview(b, false, false));
const paper = (b, options = {}) => U.content(P.paper(b, "money", options));
const original = () =>
  extra(
    add(extra(E.blank(), "Private shuttle"), "payment", "149.22", "Private receipt"),
    "Private stair",
  );
const oneLeft = () => {
  const b = original();
  return reopen(note(b, requests(b)[0], "resolved"));
};
function record(h, id) {
  const row = h.split(`id="entry-${id}"`);
  assert.equal(row.length, 2);
  return row[1].split("</li>")[0];
}

test("B2481–82 · equal requests remain history, with a separate count beside the total", () => {
  const b = oneLeft(),
    [first, second] = requests(b);
  const input = E.serialize(b),
    money = page(b);
  assert.equal(b.entries[0].occurredAt, b.entries[2].occurredAt);
  assert.deepEqual([E.balance(b).extras, E.balance(b).paid], [480000, 14922]);
  const top = money.split('data-act="seeLedger"')[0];
  for (const s of [
    "$4,800.00",
    "$149.22",
    "Requests needing follow-up",
    "1 of 2",
    "Charge 2",
    "what you owe",
  ])
    assert.ok(top.includes(s), s);
  assert.doesNotMatch(top, /Charge 1\b|amount due|balance due|\$17\.03|\$2,400\.00/i);
  assert.ok(money.indexOf(`entry-${second}`) < money.indexOf(`entry-${first}`));
  assert.match(record(money, first), /Charge 1 · Resolved/);
  assert.match(record(money, second), /Charge 2 · Open/);
  assert.doesNotMatch(record(money, first), /Request a breakdown/);
  assert.match(record(money, second), /Review charge 2/);
  assert.doesNotMatch(record(money, b.entries[1].id), /Charge [12]/);
  assert.doesNotMatch(money, /Private response/);
  assert.match(show(b, "issues"), /Charge 1 · Resolved/);
  assert.match(show(b, "issues"), /Charge 2 · Open/);
  assert.equal(E.serialize(b), input);
});

test("B2483, B2487 · the latest recorded outcome alone changes follow-up and never pays a request", () => {
  let b = oneLeft();
  const [first, second] = requests(b);
  b = note(b, second, "submitted");
  b = add(b, "refund", "9.22", "Private refund");
  b = add(b, "expense", "78.98", "Private tape");
  const before = E.balance(b);
  assert.deepEqual([before.paid, before.extras, before.expenses], [14000, 480000, 7898]);
  assert.match(page(b), /1 of 2 · Charge 2/);
  assert.match(record(page(b), second), /Charge 2 · Submitted/);
  b = note(b, second, "resolved");
  assert.match(page(b), /Requests needing follow-up[^$]*0 of 2/);
  assert.doesNotMatch(page(b), /Request a breakdown/);
  b = note(b, first, "open");
  // Device clocks can be wrong. A later edit wins even when dated earlier.
  b.updates.at(-1).occurredAt = "2021-06-01T10:00:00.000Z";
  b = reopen(b);
  assert.match(page(b), /1 of 2 · Charge 1/);
  assert.equal(E.issues(b).find((i) => i.id === first).state, "open");
  E.forget(b, "updates", b.updates[0].id);
  assert.match(page(b), /1 of 2 · Charge 1/);
  E.forget(b, "updates", b.updates.find((u) => u.state === "resolved").id);
  assert.match(record(page(b), second), /Charge 2 · Submitted/);
  assert.deepEqual(E.balance(b), before);
  E.forget(b, "entries", first);
  b = reopen(b);
  assert.match(record(page(b), second), /Charge 1 · Submitted/);
  assert.match(page(b), /1 of 1 · Charge 1/);
  assert.equal(E.balance(b).extras, 240000);
  E.forget(b, "entries", second);
  assert.doesNotMatch(
    page(b) + preview(b) + paper(b),
    /Requests needing follow-up|Charge [12]|Request status omitted/,
  );
  assert.equal(E.balance(b).paid, 14000);
});

test("B2484 · copied requests with the same totals, times and counts can still differ", () => {
  const b = original(),
    [first, second] = requests(b);
  const left = reopen(note(b, first, "resolved")),
    right = reopen(note(b, second, "resolved"));
  assert.deepEqual(E.balance(left), E.balance(right));
  const main = preview(left);
  assert.match(main, /Extra requested[\s\S]*\$4,800\.00/);
  assert.match(main, /1 of 2 · Charge 2/);
  assert.match(main, /what you owe/);
  assert.match(main, /Net paid after refunds[\s\S]*\$149\.22/);
  for (const [lang, title, numbers, note] of [
    [
      "en",
      "Requests needing follow-up",
      ["1 of 2 · Charge 1", "1 of 2 · Charge 2"],
      "what you owe",
    ],
    ["es", "Solicitudes por revisar", ["1 de 2 · Cargo 1", "1 de 2 · Cargo 2"], "cuánto debes"],
  ]) {
    const result = U.content(FileView.comparison(left, right, lang));
    const change = result.split('data-compare="followUp"')[1]?.split("</dl>")[0];
    assert.ok(change?.includes(title), lang);
    for (const n of numbers) assert.ok(change.includes(n), n);
    assert.ok(result.includes(note));
    assert.doesNotMatch(result, /Private|\$17\.03|data-compare="extra"/);
    const alone = U.content(FileView.comparison(left, null, lang));
    assert.ok(alone.includes(numbers[1]) && alone.includes(note));
    assert.doesNotMatch(alone, /Private/);
  }
});

test("B2485 · anonymous ledger rows keep their numbers while status and notes require separate choices", () => {
  const b = oneLeft();
  const minimal = paper(b);
  assert.match(minimal, /Charge 1[\s\S]*\$2,400\.00[\s\S]*Charge 2[\s\S]*\$2,400\.00/);
  assert.match(minimal, /Request status omitted/);
  assert.match(minimal, /what you owe/);
  assert.doesNotMatch(minimal, /Private|· Resolved|· Open|\$17\.03/);
  const details = paper(b, { notes: true });
  assert.match(details, /Private shuttle/);
  assert.doesNotMatch(details, /Private response|· Resolved|· Open|\$17\.03/);
  const status = paper(b, { requestStatus: true });
  assert.match(status, /Charge 1 · Resolved/);
  assert.match(status, /Charge 2 · Open/);
  assert.doesNotMatch(status, /Private|status omitted|\$17\.03/);
  assert.doesNotMatch(paper(b, { requestStatus: true, notes: true }), /Private response|\$17\.03/);
  assert.equal(paper(b), minimal);
});

test("B2485, B2488 · a print status choice lasts only for one job in the built guide", async () => {
  const h = guide(),
    b = oneLeft();
  await h.select(new File([E.serialize(b)], "Example.json"));
  assert.match(h.dialog.innerHTML, /1 of 2 · Charge 2/);
  await h.submit();
  await h.click("nav", "money");
  assert.match(h.root.innerHTML, /Charge 1 · Resolved/);
  const jobs = [];
  let event;
  h.window.print = () => {
    event = h.window.send("beforeprint");
    jobs.push(h.printer.innerHTML);
  };
  for (const values of [{ requestStatus: "on" }, {}, { notes: "on" }]) {
    await h.click("print", "money");
    assert.match(h.dialog.innerHTML, /name="requestStatus"/);
    assert.doesNotMatch(h.dialog.innerHTML, /type="checkbox" checked/);
    h.ink.form.values = values;
    await h.document.send("submit", h.ink.form);
    await event;
    assert.equal(h.dialog.open, false);
    assert.equal(h.printer.innerHTML, "");
    await h.window.send("beforeprint");
    assert.doesNotMatch(h.printer.innerHTML, /Private|Charge 1|Charge 2|\$2,400\.00/);
    await h.window.send("afterprint");
  }
  assert.equal(jobs.length, 3);
  assert.match(jobs[0], /Charge 1 · Resolved/);
  assert.match(jobs[0], /Charge 2 · Open/);
  assert.doesNotMatch(jobs[0] + jobs[1], /Private/);
  assert.doesNotMatch(jobs[1] + jobs[2], /· Resolved|· Open/);
  assert.match(jobs[2], /Private stair/);
  assert.doesNotMatch(jobs.join(""), /Private response/);
  assert.equal(h.files.length, 0);
});

test("B2487 · before the ledger the follow-up list stays short even after many entries", () => {
  let b = oneLeft();
  for (let i = 0; i < 16; i++) b = extra(b, "More work");
  const top = page(b).split('data-act="seeLedger"')[0];
  assert.match(top, /17 of 18 · Charge 2, Charge 3, Charge 4, …/);
  assert.doesNotMatch(top, /Charge 5/);
  assert.match(record(page(b), requests(b).at(-1)), /Charge 18 · Open/);
  assert.doesNotMatch(
    page(E.blank()) + preview(E.blank()),
    /Requests needing follow-up|what you owe/,
  );
});

test("B2484 · see the first changed request beyond the three shown, including submitted status", () => {
  let b = original();
  for (let n = 3; n <= 18; n++) b = extra(b, "Private work");
  const ids = requests(b);
  const current = note(b, ids[13], "resolved");
  const next = note(b, ids[15], "resolved");
  const marked = note(b, ids[13], "submitted");
  const updated = structuredClone(b);
  const extras = updated.entries.filter((r) => r.kind === "extra_requested");
  extras[13].amount.amountCents -= 1;
  extras[15].amount.amountCents += 1;
  assert.deepEqual(E.balance(reopen(updated)), E.balance(b));
  for (const [lang, label, open, submitted, resolved] of [
    ["en", "Charge 14", "Open", "Submitted", "Resolved"],
    ["es", "Cargo 14", "Pendiente", "Presentado", "Resuelto"],
  ]) {
    for (const [a, z, state, price] of [
      [current, next, resolved, "$2,400.00"],
      [b, marked, submitted, "$2,400.00"],
      [updated, b, open, "$2,399.99"],
    ]) {
      const result = U.content(FileView.comparison(reopen(a), reopen(z), lang));
      assert.doesNotMatch(result, /data-compare="followUp"|data-compare="extra"|Private|\$17\.03/);
      const part = result.split('data-compare="requestDifference"')[1]?.split("</dl>")[0];
      assert.ok(part, lang);
      for (const s of [label, open, state, price, "$2,400.00"]) assert.ok(part.includes(s), s);
      assert.ok(!part.includes(label.replace("14", "16")));
    }
    const same = U.content(FileView.comparison(b, reopen(b), lang));
    assert.doesNotMatch(same, /data-compare="requestDifference"/);
  }
});

test("B2484 · a request present in only one file gets a dash in the other", () => {
  const b = oneLeft();
  const altered = reopen(b);
  E.forget(altered, "entries", requests(altered)[1]);
  const result = U.content(FileView.comparison(b, altered, "en"));
  const part = result.split('data-compare="requestDifference"')[1]?.split("</dl>")[0];
  assert.ok(part);
  assert.match(part, /—[\s\S]*Charge 2 · Open · \$2,400\.00/);
  assert.doesNotMatch(part, /Private|Charge 1/);
});
