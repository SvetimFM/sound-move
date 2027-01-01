import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-call-words.mjs";
import * as A from "../src/agency.mjs";
import * as AgencyView from "../src/agencyview.mjs";
import * as Aid from "../src/assistance.mjs";
import * as CallWords from "../src/callwords.mjs";
import * as E from "../src/engine.mjs";
import * as Pages from "../src/pages.mjs";
import { content } from "../src/ui.mjs";
import * as Urgent from "../src/urgent.mjs";
import { apply, reopen, show } from "./helpers.mjs";
import { delivery } from "./releases.mjs";

const rows = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/agency-call.json", import.meta.url)),
);
const amount = (amountCents) => (amountCents === null ? null : { currency: "USD", amountCents });
function privateCall(entry) {
  const [demanded, offered, paid] = entry.cents.map(amount);
  return new A.Call({
    report: {
      kind: entry.kind,
      basis: entry.basis,
      demanded,
      offered,
      paid,
      company: "Private company",
      note: "Private note",
    },
    status: entry.status,
    updates: new Set(entry.updates),
    wholeTrip: entry.route,
    mover: entry.mover,
    broker: entry.broker,
  });
}

test("B2353–2358 · the public opening assumes no money, and both languages distinguish when the incident occurred", () => {
  assert.equal(readFileSync(destination, "utf8"), source());
  for (const [, pair] of Object.entries(CallWords.words)) {
    assert.ok(pair[0].trim() && pair[1].trim());
    assert.notEqual(pair[0], pair[1]);
  }
  for (const [i, lang] of ["en", "es"].entries()) {
    assert.doesNotMatch(Aid.words.call[i], /asking for|exige|won’t|refusal|negativa/i);
    const sheet = content(Urgent.sheet(lang));
    for (const page of [
      sheet,
      content(Urgent.paper(lang)),
      content(Urgent.fallback({ EN: "", ES: "" })),
    ]) {
      for (const key of [
        "call",
        "incidentDay",
        "billNumber",
        "waFacts",
        "nextContact",
        "missing",
        "interpret",
      ])
        assert.ok(page.includes(Aid.words[key][i]), key);
      assert.ok(page.indexOf("tel:1-888-333-9882") < page.indexOf(Aid.words.billNumber[i]));
      assert.doesNotMatch(
        page,
        /agencyFigures|data-paper|agencyClear|agencyLanguage|deliveryReports/,
      );
    }
  }
  assert.match(Aid.words.incidentDay[0], /approximate/);
  assert.match(Aid.words.incidentDay[1], /aproximada/);
  assert.match(Aid.words.billNumber[0], /Other complaint/);
  assert.match(Aid.words.billNumber[1], /Otras quejas/);
});
test("B2359–2376, B2385 · 28 cases share decisions with the iPhone. Ticks and money are independent and disposable", () => {
  assert.ok(rows.length >= 28);
  for (const row of rows) {
    const call = privateCall(row);
    const expected = row.expected;
    for (const key of ["route", "parties", "notes", "papers"])
      assert.deepEqual(call[key], expected[key], row.title);
    assert.equal(call.hasAmounts, expected.figures.length > 0);
    assert.equal(call.refusalQuestions, call.papers.includes("afterPayment"));
    assert.deepEqual(call.figures, []);
    assert.doesNotMatch(JSON.stringify(call), /Private|cents|company|updates|\d/);
    call.showAmounts("yes");
    assert.equal(call.disclosed, false);
    call.mark("title", true);
    assert.equal(call.checked("title"), false);
    call.showAmounts(true);
    assert.equal(call.disclosed, call.hasAmounts);
    assert.deepEqual(
      call.figures.map(({ label, cents }) => `${label}:${cents}`),
      expected.figures,
      row.title,
    );
    for (const key of call.papers) {
      assert.equal(call.checked(key), false);
      call.mark(key, true);
      call.mark(key, true);
      assert.equal(call.checked(key), true);
    }
    call.mark(call.papers[0], false);
    assert.equal(call.checked(call.papers[0]), false);
    call.clearPapers();
    assert.ok(call.papers.every((k) => !call.checked(k)));
    assert.equal(call.disclosed, call.hasAmounts);
    call.mark(call.papers[0], true);
    call.showAmounts(false);
    assert.equal(call.checked(call.papers[0]), true);
    assert.deepEqual(call.figures, []);
    call.showAmounts(true);
    call.conceal();
    assert.ok(call.papers.every((k) => !call.checked(k)));
    assert.equal(call.disclosed, false);
  }
});
test("B2361–2367, B2380–2381 · select only the chosen history and never mark an actual report", () => {
  const start = apply(E.blank(), "release", {
    kind: "both_refused",
    company: "Private company",
    demand: "440.01",
    basis: "due_now",
    note: "Private note",
  });
  const first = start.deliveryReports.reports[0].id;
  const pair = apply(start, "release", { kind: "late", company: "Private company" });
  const second = pair.deliveryReports.reports[1].id;
  const b = reopen(
    apply(pair, "releaseContact", { kind: "correction", detail: "Private change" }, second),
  );
  const snapshot = JSON.stringify(b);
  const prior = A.fromReport(b, first);
  assert.ok(prior.hasAmounts);
  assert.deepEqual(prior.notes, ["noBoth"]);
  assert.deepEqual(A.fromReport(b, second).notes, ["reviewChanges"]);
  assert.equal(A.fromReport(null, first), null);
  assert.equal(A.fromReport(b, "missing"), null);
  prior.mark(prior.papers[0], true);
  prior.showAmounts(true);
  assert.deepEqual(prior.figures, [{ label: "atTime", cents: 44001 }]);
  assert.doesNotMatch(JSON.stringify(prior), /44001|Private/i);
  assert.equal(JSON.stringify(b), snapshot);
  const again = A.fromReport(reopen(b), first);
  assert.ok(!again.disclosed && !again.checked(again.papers[0]));
  const lost = apply(b, "removeRelease", {}, first);
  assert.equal(A.fromReport(lost, first), null);
  assert.deepEqual(A.fromReport(lost, second).notes, ["reviewChanges"]);
});
test("Defense in depth · never display invalid currency or an arbitrary event label", () => {
  const call = new A.Call({
    report: {
      kind: "constructor",
      basis: "secret",
      demanded: amount(-1),
      offered: amount(1e9),
      paid: { amountCents: 1, currency: "GBP" },
    },
    updates: new Set(),
    wholeTrip: "unknown",
    status: "open",
  });
  call.showAmounts(true);
  assert.equal(call.disclosed, false);
  assert.deepEqual(call.notes, ["noDetail"]);
  assert.doesNotMatch(JSON.stringify(call), /secret|constructor/);
});

test("B2356–2377 · only confirmed service categories have published lines, hours and references", () => {
  for (const entry of rows) {
    const call = privateCall(entry);
    const { line, question, links } = A.contact(call);
    const fed = entry.expected.route === "federalRoute";
    const wa = entry.expected.route === "utcRoute";
    assert.equal(line, wa ? "washington" : fed ? "interstate" : null);
    assert.equal(question, wa ? "waFacts" : fed ? "billNumber" : "route");
    assert.equal(links.includes("waHelp"), wa);
    assert.equal(links.includes("federalHelp"), fed);
    assert.equal(links.includes("federalRefusal"), call.refusalQuestions);
    if (!line) assert.equal(Urgent.phoneFor("es", line), null);
    else
      assert.match(content(Urgent.phoneFor("es", line)), fed ? /1-888-368-7238/ : /1-888-333-9882/);
    for (const key of links)
      assert.match(
        Aid.sites[key],
        /^https:\/\/(?:www\.utc\.wa\.gov|(?:www|complaint)\.fmcsa\.dot\.gov)\//,
      );
  }
  assert.deepEqual(CallWords.links, {
    federalQuestions: "https://www.fmcsa.dot.gov/complaint-center/FAQs",
  });
});

test("B2378–2381 · a changed owner, trip, offer or report invalidates the displayed review", () => {
  const base = E.parseBook(delivery());
  const id = base.deliveryReports.reports[0].id;
  const view = AgencyView.open(base, id, "es");
  const call = view.agency.session.call;
  assert.deepEqual(call.notes, ["checkPieces", "checkFiled"]);
  assert.equal(call.disclosed, false);
  const screen = content(view.body);
  assert.match(screen, /1-888-333-9882/);
  assert.doesNotMatch(
    screen,
    /1-888-368-7238|7,250|agencyFigures|El supervisor|Private|Example Dispatch|2028/,
  );
  assert.ok(screen.includes(Aid.words.waFacts[1]));
  assert.equal(AgencyView.open(base, "missing"), null);
  const trigger = { dataset: { act: "agencyLanguage" }, type: "button" };
  const host = { querySelectorAll: () => [trigger], contains: (el) => el === trigger };
  const controls = new AgencyView.Controls();
  controls.attach(host, base, view);
  assert.ok(controls.current(host, base, view, trigger));
  assert.equal(controls.current(host, structuredClone(base), view, trigger), false);
  for (const change of [
    (b) => {
      b.profile.toState = "OR";
    },
    (b) => {
      b.profile.method = "rental";
    },
    (b) => {
      b.offers = [];
    },
    (b) => {
      b.offers[0].terms.role = "broker";
    },
    (b) => {
      b.deliveryReports.contacts.pop();
    },
    (b) => {
      b.deliveryReports.contacts[0].contact.kind = "correction";
    },
    (b) => {
      b.deliveryReports.outcomes[0].state = "resolved";
    },
    (b) => {
      b.deliveryReports.reports[0].report.paid.amountCents = 1;
    },
    (b) => {
      b.deliveryReports.reports[0].report.kind = "late";
    },
    (b) => {
      delete b.deliveryReports;
    },
  ]) {
    const b = structuredClone(base);
    const current = AgencyView.open(b, id);
    controls.attach(host, b, current);
    assert.ok(controls.current(host, b, current, trigger));
    change(b);
    assert.equal(controls.current(host, b, current, trigger), false, String(change));
    assert.equal(AgencyView.conceal(current.agency, b), null);
  }
  const next = structuredClone(base);
  next.offers[0].terms.role = "broker";
  const fromBroker = A.fromReport(next, id);
  assert.equal(fromBroker.parties, "broker");
  next.offers = [];
  assert.equal(A.fromReport(next, id).parties, "desk");
  const missing = structuredClone(base);
  missing.profile.method = "rental";
  const independent = content(AgencyView.open(missing, id).body);
  assert.doesNotMatch(independent, /href="tel:|href="https:|FMCSA|888|Washington UTC/);
});

test("B2384 · a hundred reports have an entry point each and no hidden conversations", () => {
  const b = E.blank();
  const source = apply(b, "release", { kind: "late", company: "Example" });
  const reports = source.deliveryReports.reports;
  const first = reports[0];
  for (let i = 1; i < 100; i++) reports.push({ ...first, id: crypto.randomUUID() });
  const book = reopen(source);
  const issues = show(book, "issues");
  assert.doesNotMatch(issues, /data-act="agencyOpen"/);
  for (const [i, r] of book.deliveryReports.reports.entries()) {
    const opened = content(Pages.view(book, "issues", "delivery", false, null, false, null, r.id));
    const buttons = opened.match(/data-act="agencyOpen"[^>]*>.*?<\/button>/gs);
    assert.equal(buttons?.length, 1);
    assert.ok(buttons[0].includes(r.id));
    assert.ok(buttons[0].includes(`<span class="sr"> · Report ${i + 1}</span>`));
    assert.ok(opened.includes(`Report ${i + 1} · Open · Recorded `));
    assert.doesNotMatch(opened, /agency-call|data-paper=|agencyFigures|agencyLanguage/);
  }
  assert.doesNotMatch(issues, /agency-call|data-paper=|agencyFigures|agencyLanguage/);
  const sheet = content(AgencyView.open(book, first.id).body);
  assert.equal(sheet.match(/class="agency-call"/g).length, 1);
  assert.doesNotMatch(sheet, /Example|tel:|\d{4}-\d{2}-\d{2}/);
  assert.ok(sheet.length < 12000);
});
