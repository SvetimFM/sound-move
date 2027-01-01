import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as Locked from "../src/locked.mjs";
import { calls } from "./call-adapter.mjs";
import { useRandomBytesForIDs } from "./guide-runtime.mjs";

// Exercise the compiled page, with independent assertions on the saved
// move. No handler receives an object edited behind the resident's back.
const password = "Practice only 🌲 · Mudanza del café";
const invalidForDraft =
  /7,250\.01|5,335\.02|200\.03|Private dispatch|Correction from|Llamada|old remedy|2,400\.00/;
const buttons = (g, act) => g.main().filter((row) => row.dataset.act === act);
async function open(data) {
  const g = await calls();
  await g.select(new File([data], "Practice copy.json"));
  await g.submit(password);
  assert.match(g.dialog.innerHTML, /Open this move/);
  assert.match(g.dialog.innerHTML, /Tacoma/);
  await g.submit();
  assert.equal(g.dialog.open, false, g.error.textContent);
  return g;
}

async function money(g) {
  await g.click("nav", "money");
  const enter = (kind, amount, reason, time) =>
    g.edit("entry", { kind, amount, reason, time }, kind);
  await enter("payment", "149.22", "Practice deposit", "2027-02-05T09:02");
  await enter("extra_requested", "2400", "Earlier shuttle", "2027-02-05T10:15");
  const first = g.button("incidentOpen").dataset.id;
  await enter("extra_requested", "2400", "Later stair request", "2027-02-05T10:15");
  assert.equal(buttons(g, "incidentOpen").length, 2);
  const second = buttons(g, "incidentOpen").find((b) => b.dataset.id !== first).dataset.id;
  await g.tap("incidentOpen", first);
  assert.match(g.root.innerHTML, /Earlier shuttle/);
  assert.doesNotMatch(g.root.innerHTML, /Later stair request/);
  await g.edit("issue", { state: "resolved", remedy: "Cancelled shuttle" }, first);
  await g.tap("incidentAll");
  return [first, second];
}

async function delivery(g) {
  const ids = [];
  for (let n = 1; n <= 11; n++) {
    const row =
      n === 1
        ? {
            kind: "both_refused",
            basis: "due_now",
            demand: "7250.01",
            offered: "5335.02",
            paid: "200.03",
            note: "Private dispatch",
          }
        : { kind: n === 2 ? "both_refused" : "late", note: `Private shipment ${n}` };
    await g.edit("release", row);
    const next = buttons(g, "agencyOpen").filter((b) => !ids.includes(b.dataset.id));
    assert.equal(next.length, 1);
    ids.push(next[0].dataset.id);
    if (n > 2) await g.tap("incidentAll");
  }
  assert.equal(new Set(ids).size, 11);
  assert.equal(buttons(g, "incidentOpen").length, 12);
  assert.match(g.root.innerHTML, /13 reports in all/);
  await g.tap("incidentTurn", "1");
  assert.equal(buttons(g, "incidentOpen").length, 1);
  await g.search("report 2");
  await g.tap("incidentOpen", ids[1]);
  assert.match(g.root.innerHTML, /Private shipment 2/);
  await g.edit("issue", { state: "resolved", remedy: "Received the other load" }, ids[1]);
  await g.tap("incidentAll");

  const one = ids[0];
  await g.search("Report 1");
  assert.equal(buttons(g, "incidentOpen").length, 1);
  await g.tap("incidentOpen", one);
  assert.match(g.root.innerHTML, /Private dispatch/);
  await g.edit("issue", { state: "open", remedy: "An old remedy", amount: "184.55" }, one);
  await g.edit(
    "releaseContact",
    { kind: "correction", detail: "Correction from resident. First report mistaken." },
    one,
  );
  for (let n = 1; n <= 9; n++)
    await g.edit("releaseContact", { kind: "office", detail: `Llamada ${n} · recepción` }, one);
  await g.edit("issue", { state: "submitted", remedy: "Confirm the date", amount: "0" }, one);
  assert.match(g.root.innerHTML, /Review the delivery correction/);
  assert.match(g.root.innerHTML, /Go to latest correction/);
  assert.doesNotMatch(g.root.innerHTML, /Correction from resident/);
  const older = buttons(g, "incidentHistory").find((b) => b.dataset.extra === "contacts-1");
  assert.ok(older);
  await g.hit(older);
  assert.match(g.root.innerHTML, /Correction from resident/);
  await g.tap("incidentAll");
  await g.search("Private search never saved");
  assert.match(g.root.innerHTML, /No matching reports/);
  return ids;
}

function checkDelivery(b) {
  const ledger = E.balance(b);
  assert.deepEqual([ledger.paid, ledger.extras], [14922, 480000]);
  assert.equal(b.entries.length, 3);
  assert.equal(E.cargo(b).loaded, 0);
  assert.equal(E.cargo(b).received, 0);
  assert.equal(E.cargo(b).unchecked, 8);
  assert.equal(E.cargo(b).missing, 0);
  assert.equal(b.items[0].disposition, "donate");
  assert.equal(b.items[3].label, "Phone carton 1 · Café");
  const issues = E.issues(b);
  assert.equal(issues.length, 13);
  assert.equal(issues.filter((r) => r.state === "resolved").length, 2);
  const { reports, contacts, outcomes } = b.deliveryReports;
  assert.equal(reports.length, 11);
  assert.equal(contacts.length, 10);
  assert.equal(outcomes.length, 3);
  const id = reports[0].id;
  assert.ok(contacts.every((c) => c.reportId === id));
  assert.equal(contacts.at(-1).contact.detail, "Llamada 9 · recepción");
  assert.equal(contacts[0].contact.kind, "correction");
  assert.equal(reports[0].report.demanded.amountCents, 725001);
  assert.equal(reports[0].report.offered.amountCents, 533502);
  assert.equal(reports[0].report.paid.amountCents, 20003);
  assert.equal(issues[0].id, reports.at(-1).id);
  assert.equal(issues.find((r) => r.id === reports[1].id).state, "resolved");
  const first = issues.find((r) => r.id === id);
  assert.equal(first.state, "submitted");
  assert.equal(first.update.amount.amountCents, 0);
  const text = E.draft(b, first).text;
  assert.match(text, /Confirm the date/);
  assert.doesNotMatch(text, invalidForDraft);
  assert.doesNotMatch(E.serialize(b), /Private search never saved/);
}

async function returnDelivery(bytesOnly) {
  const directory = process.env.HOMER_TEST_LIST_DIRECTORY;
  const source = directory
    ? join(directory, bytesOnly ? "practice-guide-bytes.json" : "practice-guide.json")
    : new URL("../../schemas/vectors/phone-list-book.json", import.meta.url);
  const resident = readFileSync(source);
  const g = await open(resident);
  const checkIDs = bytesOnly ? useRandomBytesForIDs(g) : null;
  const [a, b] = await money(g);
  const ids = await delivery(g);
  checkIDs?.();
  assert.equal(await g.window.send("beforeunload"), true);
  await g.click("save");
  await g.submit(password, password);
  assert.match(g.dialog.innerHTML, /Download protected copy/);
  await g.submit();
  assert.equal(g.files.length, 1);
  await g.verify(g.files[0]);
  assert.match(g.dialog.innerHTML, /Download matches/);
  assert.equal(await g.window.send("beforeunload"), false);
  const bytes = new Uint8Array(await g.files[0].arrayBuffer());
  const saved = await Locked.unlock(Locked.inspect(bytes), password);
  checkDelivery(saved);
  assert.deepEqual(
    saved.deliveryReports.reports.map((r) => r.id),
    ids,
  );
  const list = E.issues(saved);
  assert.equal(list.find((r) => r.id === a).state, "resolved");
  assert.equal(list.find((r) => r.id === b).state, "open");
  assert.deepEqual(readFileSync(source), resident);
  const earlier = await Locked.unlock(Locked.inspect(resident), password);
  assert.deepEqual(earlier.items, saved.items);
  assert.equal(earlier.entries.length, 0);
  assert.equal(E.issues(earlier).length, 0);

  const next = await open(bytes);
  await next.click("nav", "issues");
  assert.equal(buttons(next, "incidentOpen").length, 12);
  assert.doesNotMatch(
    next.root.innerHTML,
    /Private search|Private dispatch|7,250\.01|Private shipment/,
  );
  await next.search("Report 1");
  await next.tap("incidentOpen", ids[0]);
  assert.match(next.root.innerHTML, /Review the delivery correction/);
  assert.match(next.root.innerHTML, /Llamada 9 · recepción/);
  const name = bytesOnly ? "practice-delivery-bytes.json" : "practice-delivery.json";
  if (directory) writeFileSync(join(directory, name), bytes, { flag: "wx" });
}

test("B2465–2471 · the phone list returns with two equal charges, a late correction and every contact", () =>
  returnDelivery(false));
test("B2465–2471 · both requests and the correction also survive without randomUUID", () =>
  returnDelivery(true));

test("B2480 · the fixed return example still reads as the same household outcome", async () => {
  const url = new URL("../../schemas/vectors/phone-delivery-book.json", import.meta.url);
  const saved = await Locked.unlock(Locked.inspect(readFileSync(url)), password);
  checkDelivery(saved);
  const letters = saved.entries.filter((e) => e.kind === "extra_requested");
  const a = E.issues(saved).find((i) => i.id === letters[0].id);
  const b = E.issues(saved).find((i) => i.id === letters[1].id);
  assert.equal(a.update.remedy, "Cancelled shuttle");
  assert.equal(b.state, "open");
});
