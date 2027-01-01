// Only fixed public pages and scripted fictional moves are allowed.
// No user-supplied files, URL arguments or live browser are involved.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import * as AgencyView from "../src/agencyview.mjs";
import * as Compare from "../src/compare.mjs";
import * as Rental from "../src/depositview.mjs";
import * as Words from "../src/depositwords.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as Topics from "../src/helptopics.mjs";
import * as Housing from "../src/housing.mjs";
import * as Rent from "../src/housingview.mjs";
import * as I from "../src/identity.mjs";
import * as Pages from "../src/pages.mjs";
import * as PaperWindow from "../src/paperwindow.mjs";
import * as PhotoTally from "../src/phototally.mjs";
import * as PhotoView from "../src/photoview.mjs";
import * as PhotoWords from "../src/photowords.mjs";
import * as Picks from "../src/pickroom.mjs";
import * as Roster from "../src/roster.mjs";
import * as Space from "../src/space.mjs";
import * as SpaceView from "../src/spaceview.mjs";
import * as ThreeView from "../src/threeview.mjs";
import * as U from "../src/ui.mjs";
import * as Verify from "../src/verify.mjs";
import { aidAdapter } from "./aid-adapter.mjs";
import { guide, surface } from "./guide-runtime.mjs";
import { helpAdapter } from "./help-adapter.mjs";
import * as Demo from "./helpers.mjs";
import { many } from "./issue-cases.mjs";
import { copies, displayed } from "./long-offers.mjs";
import { largeGuide } from "./piece-adapter.mjs";
import { mixed } from "./piece-lists.mjs";
import { studio } from "./space-example.mjs";

// Reassemble just the list. The adapter replaces its innerHTML just as
// a browser does, without reflecting that edit back into root.innerHTML.
async function pieceScreens() {
  const long = mixed();
  const samples = {};
  for (const tab of ["items", "truck"]) {
    const a = await largeGuide(long, tab);
    const first = a.markup();
    const initial = a.root.innerHTML;
    assert.equal(initial.split(first).length, 2);
    const page = () => initial.replace(first, () => a.markup());
    samples[`${tab}-start`] = page();
    await a.turn(16);
    samples[`${tab}-last`] = page();
    await a.search("Kitchen chairs");
    samples[`${tab}-one`] = page();
    await a.search("xyz");
    samples[`${tab}-empty`] = page();
  }
  return samples;
}

// The menu's results are mounted into a separate node by the surface.
// Reassemble the same document fragment the browser sees.
async function publicScreens(lang) {
  const open = async () => {
    const h = helpAdapter(guide({ crypto: {} }), surface);
    await h.open(lang);
    return h;
  };
  const menu = await open();
  assert.deepEqual(
    menu.controlsByKey(),
    Topics.topics.map((t) => t.key),
  );
  const samples = {
    browse: menu.layer.innerHTML.replace(
      '<div id="find-list"></div>',
      `<div id="find-list">${menu.list.innerHTML}</div>`,
    ),
  };
  assert.ok(samples.browse.includes('data-guide="refund"'));
  for (const key of menu.controlsByKey()) {
    const h = await open();
    await h.tap("topic", key);
    const dst = { urgent: h.urgent, math: h.math, coverage: h.loss }[key] ?? h.dialog;
    assert.ok(dst.open, key);
    assert.equal(dst.lang, lang, key);
    samples[`tool-${key}`] = dst.innerHTML;
  }
  const blocks = JSON.parse(
    readFileSync(new URL("../../schemas/vectors/utc-permits.json", import.meta.url)),
  );
  let mover = I.change(I.change(I.blank(), "route", "wa"), "role", "carrier");
  mover = I.change(mover, "offerNumber", "CC000719");
  mover = I.paste(mover, blocks.source + blocks.cases.find((x) => x.title === "six").end);
  assert.equal(mover.multiple.rows.length, 6);
  samples["permit-details"] = U.content(Verify.sheet(mover, lang, 1).body);
  samples["permit-recap"] = U.content(Verify.sheet(mover, lang, 3).body);
  const single = JSON.parse(
    readFileSync(new URL("../../schemas/vectors/mover-listing.json", import.meta.url)),
  ).raw.us;
  const federal = I.change(I.change(I.blank(), "route", "us"), "role", "carrier");
  samples["company-us"] = U.content(Verify.sheet(federal, lang, 0).body);
  samples["company-wa"] = U.content(Verify.sheet(mover, lang, 0).body);
  for (const [key, date] of [
    ["dated", "3/4/2026"],
    ["missing", null],
    ["future", "1/1/9999"],
    ["impossible", "2/29/2025"],
  ]) {
    const copy = date
      ? single.replace("12/12/2026", date)
      : single.replace("The data is from 12/12/2026\n", "");
    const preview = I.paste(federal, copy);
    samples[`federal-${key}`] = U.content(Verify.sheet(preview, lang, 1).body);
  }
  const h = await open();
  const truck = aidAdapter(h.urgent);
  await h.type(lang === "es" ? "no llegó el camión" : "missed pickup");
  await h.tap("topic", "urgent");
  assert.equal(truck.topic("pickup").open, true);
  await truck.tap("pickup");
  const capture = (name) => {
    assert.match(h.urgent.innerHTML, /id="pickup-question"/);
    samples[`pickup-${name}`] = h.urgent.innerHTML;
  };
  const choose = (key) => truck.tap("pickup-choose", key);
  capture("custody");
  for (const key of ["tookSome", "unclear"]) {
    await choose(key);
    capture(key);
    await truck.tap("pickup-back");
  }
  await choose("keepCare");
  capture("office");
  for (const key of ["waiting", "newWindow", "canceled", "substitute"]) {
    await choose(key);
    capture(key);
    if (key !== "substitute") await truck.tap("pickup-back");
  }
  await choose("timing");
  capture("timing");
  await truck.tap("pickup-calculate");
  capture("error");
  assert.match(h.urgent.innerHTML, /aria-invalid="true"/);
  for (const [key, value] of [
    ["left", "90"],
    ["wait", "40"],
    ["need", "60"],
  ]) {
    const el = truck.fields.get(`#pickup-${key}`);
    el.value = value;
    await h.urgent.send("input", el);
  }
  await truck.tap("pickup-calculate");
  capture("result");
  assert.match(h.urgent.innerHTML, /id="pickup-result"/);
  for (const { key } of Housing.topics)
    samples[`rent-${key}`] = U.content(F.sheet(Rent.sheet(lang, key)));
  return samples;
}
function reportPages() {
  const rows = many();
  const long = many(1, 500);
  const id = long.deliveryReports.reports[0].id;
  const show = (b, state, selected = null) =>
    U.content(Pages.view(b, "issues", "delivery", false, null, false, null, selected, state));
  const find = (query, page) => show(rows, { filter: { query, type: "all", state: "all", page } });
  return {
    first: find("", 0),
    last: find("", 8),
    one: find("report 7", 0),
    empty: find("Report 999", 0),
    latest: show(long, {}),
    earliest: show(long, { history: { id, contacts: 62, outcomes: 62 } }, id),
  };
}

function incidentScreens() {
  const sample = Demo.apply(E.blank(), "release", { kind: "late", demand: "518.44" });
  const first = sample.deliveryReports.reports[0].id;
  const later = Demo.apply(
    sample,
    "releaseContact",
    { kind: "correction", detail: "Fictional change" },
    first,
  );
  const both = Demo.apply(later, "release", { kind: "late", demand: "123.45" });
  const last = both.deliveryReports.reports[1].id;
  const show = (b, id) =>
    U.content(Pages.view(b, "issues", "delivery", false, null, false, null, id));
  const resolved = Demo.apply(both, "issue", { state: "resolved" }, first);
  const removed = Demo.apply(resolved, "removeRelease", {}, first);
  return {
    plan: Demo.show(both, "plan"),
    list: Demo.show(both, "issues"),
    earlier: show(both, first),
    later: show(both, last),
    resolved: show(resolved, first),
    removed: show(removed, first),
  };
}

function agencyScreens(lang) {
  const examples = {};
  const base = E.update(E.blank(), (n) => {
    n.profile.fromState = "WA";
    n.profile.toState = "OR";
  });
  const sample = Demo.apply(base, "release", {
    kind: "both_refused",
    basis: "due_now",
    demand: "9999999.99",
    offered: "10.27",
    paid: "0",
  });
  const id = sample.deliveryReports.reports[0].id;
  const corrected = Demo.apply(
    sample,
    "releaseContact",
    { kind: "correction", detail: "Private fictional correction" },
    id,
  );
  const state = E.update(sample, (n) => {
    n.profile.toState = "WA";
  });
  const rental = E.update(sample, (n) => {
    n.profile.method = "rental";
  });
  for (const [key, book] of [
    ["us", sample],
    ["wa", state],
    ["rental", rental],
    ["change", corrected],
  ]) {
    const panel = AgencyView.open(book, id, lang);
    examples[`agency-${key}`] = U.content(F.sheet(panel));
    if (key === "us") {
      panel.agency.session.call.mark("bill", true);
      examples["agency-money"] = U.content(
        F.sheet(AgencyView.advance(panel.agency, "agencyFigures")),
      );
    }
  }
  return examples;
}
function returnCheck(lang) {
  const a = Rental.start(lang).deposit;
  const render = () => U.content(F.sheet(Rental.page(a)));
  a.set("place", "seattle");
  a.set("kind", "refundable");
  a.set("statement", "breakdown");
  a.set("returned", "received");
  a.set("paid", "1,800");
  a.set("amount", "1275");
  a.set("written", "1375");
  for (let i = 0; i < 20; i++) {
    if (i) a.turn("add");
    a.set(`kind-${i}`, Words.lists.charges[1 + (i % 6)]);
    a.set(`value-${i}`, "17");
  }
  const full = render();
  assert.equal(a.turn("review"), "deposit-complete");
  const corrections = render();
  a.set("complete", true);
  a.turn("review");
  assert.equal(a.stage, "review");
  const result = render();
  a.turn("preview");
  a.set("include", true);
  assert.ok(a.draft.includes("$1,800.00"));
  return { full, corrections, result, request: render() };
}
// Exercise both overlays over the actual ledger, including one change
// beyond the three charge numbers in the follow-up summary.
async function ledgerScreens() {
  let b = E.blank();
  for (let n = 0; n < 18; n++)
    b = Demo.apply(
      b,
      "entry",
      {
        kind: "extra_requested",
        reason: "Practice stairs",
        amount: "2400",
        time: "2027-02-05T10:15",
      },
      "extra_requested",
    );
  const example = (index) =>
    new File(
      [
        E.serialize(
          Demo.apply(
            b,
            "issue",
            {
              state: "resolved",
              remedy: "Private practice reply",
            },
            b.entries[index].id,
          ),
        ),
      ],
      "Example.json",
    );
  const h = guide();
  await h.select(example(13));
  await h.submit();
  await h.click("nav", "money");
  const ledger = h.root.innerHTML;
  await h.click("print", "money");
  assert.ok(h.ink.form && h.dialog.open);
  const print = h.dialog.innerHTML;
  await h.click("close");
  assert.ok(!h.dialog.open);
  await h.select(example(15));
  const en = h.dialog.innerHTML;
  assert.match(en, /Charge 14 · Resolved/);
  await h.click("fileLanguage");
  const es = h.dialog.innerHTML;
  assert.match(es, /Cargo 14 · Resuelto/);
  return { ledger, print, en, es };
}

const tabs = { start: U.content(Pages.view(null, "plan", "", false, E.blank().profile, false)) };
const book = Demo.guide();
for (const tab of Object.keys(U.TABS)) tabs[tab] = Demo.show(book, tab);
const views = {};
function photoScreens(lang) {
  const b = E.blank();
  const view = Picks.page(b);
  const d = view.picks;
  Picks.suggestions(d, "dining", lang);
  const t = PhotoWords.text(lang);
  const render = (slot, panel) =>
    U.content(F.sheet(view)) +
    U.content(PhotoView.shell(t)).replace(
      new RegExp(`(<div id="tally-${slot}"[^>]*>)`),
      (part) => part.replace(" hidden", "") + panel,
    );
  const shots = { "photo-start": render("start", U.content(PhotoView.introduction(d, t, true))) };
  const sheet = U.content(F.sheet(Roster.entry(b)));
  shots["paper-reference"] = sheet
    .replace(U.content(PaperWindow.content("en")), U.content(PaperWindow.content(lang)))
    .replace('<details id="paper-reference">', '<details id="paper-reference" open>');
  const item = lang === "es" ? "Sillas" : "Chairs";
  const lines = Array.from({ length: 12 }, (_, i) => `${77 + i} ${item}`).join("\n");
  const copied = Roster.fromCopied(b, new Map([["lines", lines]]), lang);
  shots["copied-names"] = U.content(F.sheet(copied));
  const offer = copies("bids", 3);
  shots["paper-offer"] = U.content(F.sheet(Compare.scope(offer, offer.offers[0].id)))
    .replace(U.content(PaperWindow.content("en", true)), U.content(PaperWindow.content(lang, true)))
    .replace(
      '<details class="reading" id="check-paste">',
      '<details class="reading" id="check-paste" open>',
    )
    .replace('<details id="paper-reference">', '<details id="paper-reference" open>');
  for (const practice of [false, true]) {
    const tally = new PhotoTally.Tally(d, practice);
    for (const id of ["chair", "chair", "table", "carton"]) tally.add(id);
    const source = practice ? "example" : "local";
    shots[`photo-${source}`] = render(
      "edit",
      U.content(PhotoView.editor(d, t, practice)).replace(
        '<ol id="tally-list" role="list">',
        (tag) => tag + U.content(PhotoView.itemList(tally.marks, d, t)),
      ),
    );
    tally.review(b, d);
    shots[`photo-${source}-review`] = render("review", U.content(PhotoView.review(d, t, tally)));
  }
  return shots;
}
for (const lang of ["en", "es"])
  views[lang] = {
    ...(await publicScreens(lang)),
    ...returnCheck(lang),
    ...agencyScreens(lang),
    ...photoScreens(lang),
  };
const bids = copies("bids");
const history = { list: displayed(bids), expanded: displayed(bids, true) };
const choices = {
  triple: U.content(F.sheet(ThreeView.panel(copies("delivery", 3)))),
  more: U.content(F.sheet(ThreeView.panel(bids))),
};
const practice = Compare.quoteExercise();
const checked = Demo.reopen(
  E.update(practice.book, (n) =>
    practice.sheet.apply(n, Demo.dataFor({ tryChairs: "4", tryBoxes: "18", tryLamp: "ask" })),
  ),
);
const exercise = {
  menu: U.content(F.sheet({ title: "Try a fictional move", body: Pages.examples() })),
  question: U.content(F.sheet(practice.sheet)),
  answer: Demo.show(checked, "movers"),
  draft: Demo.sheet("correction", checked, checked.offers[0].id),
};
const example = studio();
const trial = new Space.Trial(example);
const renderSpace = () => U.content(F.sheet(SpaceView.panel(example, trial)));
const space = { items: Demo.show(example, "items"), trial: renderSpace() };
trial.size(0);
space.idea = renderSpace();
trial.tryProposal();
space.changes = renderSpace();
trial.review(true);
space.review = renderSpace();
for (const r of trial.chosen) trial.choose(r, "storage");
space.ready = renderSpace();
const summary = trial.summary;
space.saved = U.content(F.sheet(SpaceView.saved(trial.save(example), summary)));
process.stdout.write(
  JSON.stringify({
    views,
    tabs,
    history,
    choices,
    exercise,
    space,
    pieces: await pieceScreens(),
    incidents: incidentScreens(),
    reportPages: reportPages(),
    requests: await ledgerScreens(),
  }),
);
