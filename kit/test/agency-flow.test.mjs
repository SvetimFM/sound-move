import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as Locked from "../src/locked.mjs";
import * as P from "../src/pages.mjs";
import * as Release from "../src/releases.mjs";
import { content } from "../src/ui.mjs";
import { calls } from "./call-adapter.mjs";
import { apply } from "./helpers.mjs";

const base = () =>
  E.update(E.blank(), (n) => {
    n.profile.fromState = "WA";
    n.profile.toState = "OR";
  });
const account = {
  kind: "location_refused",
  company: "Fictional Transit",
  basis: "due_now",
  demand: "7250.01",
  offered: "5335.02",
  paid: "200.03",
  note: "Private statement 8840",
};
const start = () => apply(base(), "release", account);
const privateData = /Fictional Transit|Private statement|8840|Private contact|2028-02|2026-12/;
const numbers = /7,250\.01|5,335\.02|200\.03/;
test("B2353–2363, B2368–2379 · spell out the uncertainty, reveal figures once, keep the checklist private", async () => {
  const g = await calls(start());
  const { root, tap, read, mark, paper, button, dialog, focus, window, document } = g;
  const first = button("agencyOpen");
  const before = root.innerHTML;
  assert.doesNotMatch(before, /agency-call|agencyFigures|data-paper/);
  await tap("agencyOpen");
  assert.equal(dialog.open, true);
  assert.equal(dialog.lang, "en");
  assert.equal(focus.at(-1)[0], "sheet-title");
  assert.ok(read().indexOf("911") < read().indexOf('data-paper="'));
  assert.match(read(), /tel:1-888-368-7238/);
  assert.doesNotMatch(read(), /1-888-333|<form|name="|download|clipboard|street address/i);
  assert.match(read(), /refusal to say where/);
  assert.match(read(), /date is approximate/);
  assert.match(read(), /bill of lading number/);
  assert.match(read(), /after payment/);
  assert.match(read(), /Other complaint types/);
  assert.doesNotMatch(read(), privateData);
  assert.doesNotMatch(read(), numbers);
  assert.equal(button("agencyClear").disabled, true);
  assert.match(read(), /aria-expanded="false"/);
  await mark(paper("bill"), true);
  await mark(paper("proof"), true);
  assert.equal(button("agencyClear").disabled, false);
  await tap("agencyFigures");
  assert.match(read(), /aria-expanded="true"/);
  assert.match(
    read(),
    /Requested at the time[\s\S]*7,250\.01[\s\S]*You offered[\s\S]*5,335\.02[\s\S]*You paid[\s\S]*200\.03/,
  );
  assert.equal(focus.at(-1)[0], "agency-toggle");
  await tap("agencyLanguage");
  assert.equal(dialog.lang, "es");
  assert.match(read(), /I need a Spanish interpreter/);
  assert.match(read(), /fecha es aproximada/);
  assert.match(read(), /número del documento/);
  assert.match(read(), /importes/i);
  assert.match(read(), /Pagó[\s\S]*200\.03/);
  assert.ok(paper("bill").checked && paper("proof").checked);
  await mark(paper("bill"), false);
  await tap("agencyClear");
  assert.equal(focus.at(-1)[0], "agency-estimate");
  assert.ok(!paper("proof").checked && !paper("bill").checked);
  await mark(paper("proof"), true);
  await window.send("beforeprint");
  assert.doesNotMatch(g.printer.innerHTML, privateData);
  assert.doesNotMatch(g.printer.innerHTML, numbers);
  assert.doesNotMatch(g.printer.innerHTML, /agency-|data-paper|importe solicitado/i);
  await window.send("afterprint");
  document.hidden = true;
  await document.send("visibilitychange");
  assert.doesNotMatch(read(), numbers);
  assert.equal(paper("proof").checked, false);
  await tap("agencyFigures");
  assert.doesNotMatch(read(), numbers);
  document.hidden = false;
  await document.send("visibilitychange");
  assert.equal(dialog.lang, "es");
  await tap("close");
  assert.equal(dialog.open, false);
  assert.equal(read(), "");
  assert.equal(focus.at(-1)[1], first.dataset.id);
  assert.equal(root.innerHTML, before);
  await tap("agencyOpen");
  assert.equal(dialog.lang, "en");
  assert.doesNotMatch(read(), numbers);
  assert.equal(paper("bill").checked, false);
  await window.send("pagehide");
  assert.equal(read(), "");
  assert.equal(g.files.length, 0);
});
test("B2361, B2379–2381 · ignore earlier, altered, background and covered controls", async () => {
  const before = start();
  const b = apply(before, "release", { ...account, kind: "delivery_refused", demand: "321" });
  const earlier = before.deliveryReports.reports[0].id;
  const other = Release.pending(b).id;
  const g = await calls(b);
  const { hit, tap, read, button, mark, paper, math, dialog, document } = g;
  const source = button("agencyOpen", earlier);
  source.dataset.id = other;
  await hit(source);
  assert.equal(dialog.open, false);
  source.dataset.id = earlier;
  await hit({ ...source });
  assert.equal(dialog.open, false);
  await hit(source);
  assert.match(read(), /refusal to say where/);
  const old = button("agencyFigures"),
    item = paper("proof");
  await tap("agencyLanguage");
  await hit(old);
  assert.doesNotMatch(read(), numbers);
  await mark(item, true);
  assert.equal(paper("proof").checked, false);
  await tap("close");
  await tap("agencyOpen", other);
  assert.match(read(), /refusal to deliver/);
  await hit(source);
  await hit(old);
  await mark(item, true);
  assert.equal(paper("proof").checked, false);
  assert.doesNotMatch(read(), /321\.00/);
  for (const overlay of [math, document.querySelector("#loss-help")]) {
    overlay.open = true;
    await tap("agencyFigures");
    assert.doesNotMatch(read(), /321\.00/);
    overlay.open = false;
  }
  const cost = button("agencyFigures");
  cost.disabled = true;
  await hit(cost);
  cost.disabled = false;
  assert.doesNotMatch(read(), /321\.00/);
  const dismiss = button("close");
  dismiss.dataset.act = "agencyFigures";
  await hit(dismiss);
  assert.doesNotMatch(read(), /321\.00/);
  // The first matching action now belongs to the deliberately altered
  // close button. Use the original, still visible amount control.
  await hit(cost);
  assert.match(read(), /\$321\.00/);
  assert.doesNotMatch(read(), /7,250\.01/);
  await tap("agencyFigures");
  assert.doesNotMatch(read(), /\$321\.00/);
  await dialog.send("cancel");
  assert.equal(read(), "");
});
test("B2364–2366, B2386 · enter a report, add a correction, protect it, reopen and keep only the actual observations", async () => {
  const g = await calls(base());
  await g.edit("release", account);
  const opener = g.button("agencyOpen"),
    id = opener.dataset.id;
  await g.tap("agencyOpen", id);
  const money = g.button("agencyFigures");
  await g.mark(g.paper("proof"), true);
  await g.tap("agencyFigures");
  assert.match(g.read(), numbers);
  await g.tap("close");
  await g.edit("releaseContact", { kind: "correction", detail: "Private contact corrected" }, id);
  await g.hit(opener);
  assert.equal(g.dialog.open, false);
  await g.tap("agencyOpen", id);
  await g.hit(money);
  assert.match(g.read(), /A correction was recorded/);
  assert.doesNotMatch(
    g.read(),
    /refusal to say|agencyFigures|after payment|data-paper="demand"|<form/,
  );
  assert.doesNotMatch(g.read(), numbers);
  assert.doesNotMatch(g.read(), privateData);
  assert.equal(g.paper("proof").checked, false);
  await g.mark(g.paper("contract"), true);
  await g.tap("close");
  const pass = "Fictional guide only 89 café";
  await g.click("save");
  await g.submit(pass, pass);
  await g.submit();
  assert.equal(g.files.length, 1);
  const bytes = new Uint8Array(await g.files[0].arrayBuffer());
  const book = await Locked.unlock(Locked.inspect(bytes), pass);
  assert.equal(Release.pending(book).id, id);
  assert.equal(Release.contacts(book, id)[0].contact.kind, "correction");
  assert.equal(Release.pending(book).report.demanded.amountCents, 725001);
  assert.doesNotMatch(
    E.serialize(book),
    /agencyFigures|callPrep|afterPayment|agencyLanguage|"checked"|"disclosed"|Check the original/,
  );
  const clean = await calls(book);
  await clean.tap("agencyOpen", id);
  assert.equal(clean.paper("contract").checked, false);
  assert.match(clean.read(), /A correction was recorded/);
  assert.doesNotMatch(clean.read(), numbers);
  assert.doesNotMatch(clean.read(), privateData);
});

test("B2390–2399, B2404 · reopening, a later call and another report leave a correction in effect", async () => {
  const g = await calls(start());
  const id = g.button("agencyOpen").dataset.id;
  const initial = /They declined to give the location/;
  assert.match(g.root.innerHTML, initial);
  await g.edit(
    "releaseContact",
    { kind: "correction", detail: "Location known. First note mistaken." },
    id,
  );
  await g.edit("releaseContact", { kind: "office", detail: "Private contact called back." }, id);
  await g.edit("issue", { state: "submitted" }, id);
  assert.match(g.root.innerHTML, /Review the delivery correction/);
  assert.match(
    g.root.innerHTML,
    /<details><summary>Original report before correction<\/summary>[\s\S]*They declined to give the location/,
  );
  assert.doesNotMatch(g.root.innerHTML, /FMCSA document list/);
  await g.click("nav", "plan");
  assert.match(g.root.innerHTML, /Review the delivery correction/);
  assert.doesNotMatch(g.root.innerHTML, initial);
  assert.doesNotMatch(g.root.innerHTML, privateData);
  await g.click("nav", "issues");
  await g.edit("release", { kind: "late" });
  const second = g.button("agencyOpen").dataset.id;
  assert.notEqual(second, id);
  await g.click("nav", "plan");
  assert.match(g.root.innerHTML, /The delivery window passed/);
  assert.match(g.root.innerHTML, /Review the delivery correction/);
  assert.doesNotMatch(g.root.innerHTML, initial);
  await g.click("nav", "issues");
  await g.tap("agencyOpen", id);
  assert.match(g.read(), /A correction was recorded/);
  assert.doesNotMatch(g.read(), numbers);
  await g.tap("close");
  await g.edit("issue", { state: "resolved" }, second);
  await g.click("nav", "plan");
  assert.match(g.root.innerHTML, /Review the delivery correction/);
  assert.doesNotMatch(g.root.innerHTML, initial);
});

const pair = () => {
  const first = start();
  const earlier = Release.pending(first).id;
  const book = apply(first, "release", {
    ...account,
    company: "Second Company",
    note: "Independent second case",
  });
  const later = Release.pending(book).id;
  book.deliveryReports.reports[1].occurredAt = book.deliveryReports.reports[0].occurredAt;
  return { book, earlier, later };
};

test("B2405–2412, B2416 · the older reminder opens the right account and owns every update", async () => {
  const { book, earlier, later } = pair();
  const g = await calls(book);
  await g.click("nav", "plan");
  assert.equal((g.root.innerHTML.match(/They declined to give the location/g) ?? []).length, 2);
  assert.match(g.root.innerHTML, /Open report 2[\s\S]*Open report 1/);
  assert.doesNotMatch(g.root.innerHTML, /Independent second|Fictional Transit/);
  const old = g.button("incidentOpen", earlier);
  await g.tap("incidentOpen", later);
  assert.match(g.root.innerHTML, /Independent second case/);
  assert.doesNotMatch(g.root.innerHTML, /Fictional Transit/);
  await g.hit(old);
  assert.doesNotMatch(g.root.innerHTML, /Fictional Transit/);
  await g.tap("incidentAll");
  assert.equal(g.focus.at(-1)[0], `issue-${later}`);
  await g.click("nav", "plan");
  await g.tap("incidentOpen", earlier);
  assert.match(g.root.innerHTML, /Report 1/);
  assert.match(g.root.innerHTML, /Fictional Transit/);
  assert.doesNotMatch(g.root.innerHTML, /Independent second|Second Company/);
  assert.equal(g.button("agencyOpen").dataset.id, earlier);
  await g.edit("releaseContact", { kind: "correction", detail: "Location confirmed." }, earlier);
  assert.match(g.root.innerHTML, /Review the delivery correction/);
  assert.equal(g.focus.at(-1)[0], `issue-${earlier}`);
  await g.tap("agencyOpen", earlier);
  assert.match(g.read(), /A correction was recorded/);
  await g.tap("close");
  await g.edit("issue", { state: "resolved" }, earlier);
  assert.match(g.root.innerHTML, /Report 1 · Resolved/);
  assert.doesNotMatch(g.root.innerHTML, /Second Company|data-act="draft"/);
  await g.edit("issue", { state: "open" }, earlier);
  assert.match(g.root.innerHTML, /Report 1 · Open/);
  await g.tap("incidentAll");
  assert.equal(g.focus.at(-1)[0], `issue-${earlier}`);
  assert.match(g.root.innerHTML, /Independent second case/);
  await g.tap("agencyOpen", later);
  assert.doesNotMatch(g.read(), /A correction was recorded/);
  await g.tap("close");
  await g.click("nav", "plan");
  await g.tap("incidentOpen", earlier);
  await g.edit("removeRelease", {}, earlier);
  assert.match(g.root.innerHTML, /report is no longer available/);
  assert.doesNotMatch(
    g.root.innerHTML,
    /data-act="(?:agencyOpen|removeRelease|draft|issue)"|Fictional Transit|Second Company/,
  );
  assert.equal(g.focus.at(-1)[0], "incident-work");
  await g.tap("incidentAll");
  assert.match(g.root.innerHTML, /Independent second case/);
  assert.doesNotMatch(g.root.innerHTML, /Fictional Transit|Location confirmed/);
});

test("B2413–2417 · only an active reminder from the current file can open its incident", async () => {
  const { book, earlier, later } = pair();
  const g = await calls(book);
  await g.click("nav", "plan");
  const el = g.button("incidentOpen", earlier);
  const before = g.root.innerHTML;
  el.dataset.id = later;
  await g.hit(el);
  assert.equal(g.root.innerHTML, before);
  el.dataset.id = earlier;
  for (const prop of ["hidden", "disabled", "inert"]) {
    el[prop] = true;
    await g.hit(el);
    assert.equal(g.root.innerHTML, before);
    el[prop] = false;
  }
  await g.click("profile");
  assert.ok(g.dialog.open);
  const editor = g.read();
  await g.hit(el);
  assert.equal(g.read(), editor);
  assert.equal(g.root.innerHTML, before);
  await g.click("close");
  await g.hit(el);
  assert.match(g.root.innerHTML, /Fictional Transit/);
  const prior = g.button("incidentAll");
  const again = structuredClone(book);
  again.deliveryReports.reports[0].report.company = "New Household";
  await g.select(new File([E.serialize(again)], "New guide.json"));
  await g.submit();
  const after = g.root.innerHTML;
  assert.doesNotMatch(after, /Fictional Transit|New Household/);
  await g.hit(el);
  await g.hit(prior);
  assert.equal(g.root.innerHTML, after);
  await g.tap("incidentOpen", earlier);
  assert.match(g.root.innerHTML, /New Household/);
  assert.doesNotMatch(g.root.innerHTML, /Fictional Transit/);
});

test("B2409, B2413, B2417 · the other issue can be an extra charge or a missing box", async () => {
  const charge = apply(
    start(),
    "entry",
    {
      kind: "extra_requested",
      amount: "129.88",
      reason: "Extra waiting time",
      time: "2026-12-12T11:01",
    },
    "extra_requested",
  );
  const loss = E.update(start(), (b) => {
    const box = E.make({
      type: "box",
      label: "Red carton",
      disposition: "move",
      number: 18,
      room: "Kitchen",
      packed: true,
      fragile: false,
    });
    b.items.push(box);
    b.conditions.push(
      E.make({ subjectId: box.id, status: "missing", detail: "Check by window", offerId: null }),
    );
  });
  for (const b of [loss, charge]) {
    const g = await calls(b);
    const issue = E.issues(b).find((i) => i.kind !== "release");
    const earlier = g.root.innerHTML;
    await g.click("nav", "plan");
    await g.tap("incidentOpen", issue.id);
    const selected = g.root.innerHTML;
    assert.ok(selected.includes(`id="issue-${issue.id}"`));
    assert.match(selected, b === charge ? /Extra waiting time/ : /Red carton/);
    assert.match(selected, b === charge ? /Request a breakdown/ : /Record loss values/);
    assert.doesNotMatch(selected, /Fictional Transit|agencyOpen|unsaved changes/);
    await g.tap("incidentAll");
    assert.equal(g.root.innerHTML, earlier);
    assert.equal(g.focus.at(-1)[0], `issue-${issue.id}`);
  }
  const now = E.update(loss, (b) => {
    b.conditions.push(
      E.make({ subjectId: b.items[0].id, status: "received", detail: "Arrived", offerId: null }),
    );
  });
  const stale = content(
    P.view(now, "issues", "delivery", false, null, false, null, loss.conditions[0].id),
  );
  assert.match(stale, /report is no longer available/);
  assert.doesNotMatch(stale, /Red carton|Check by window|Fictional Transit|agencyOpen/);
});

test("B2406, B2408, B2418 · a closed move keeps each link when both times point backwards", async () => {
  const { book, earlier, later } = pair();
  const b = E.update(book, (n) => {
    n.stage = "closed";
    n.deliveryReports.reports[0].occurredAt = "2028-02-04T12:36:00.000Z";
    n.deliveryReports.reports[1].occurredAt = "2027-02-04T12:36:00.000Z";
  });
  const g = await calls(b);
  for (const id of [earlier, later]) {
    await g.click("nav", "plan");
    await g.tap("incidentOpen", id);
    assert.equal(g.button("agencyOpen").dataset.id, id);
    assert.equal(g.main().filter((x) => x.dataset.act === "agencyOpen").length, 1);
    assert.doesNotMatch(g.root.innerHTML, /unsaved changes/);
    assert.equal(g.files.length, 0);
  }
});
