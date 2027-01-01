import assert from "node:assert/strict";
import test from "node:test";
import * as N from "../src/companies.mjs";
import * as E from "../src/engine.mjs";
import * as P from "../src/pages.mjs";
import * as X from "../src/planning.mjs";
import * as Z from "../src/prices.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, reopen, sheet, show } from "./helpers.mjs";

const profile = {
  fromCity: "Seattle",
  fromState: "WA",
  toCity: "Bellevue",
  toState: "WA",
  method: "professional",
  pickup: "2027-02-21",
  delivery: "2027-02-22",
};
const start = () => apply(E.blank(), "profile", profile);
const carrier = {
  name: "Sample Star Movers LLC",
  tradeName: "Star Demo",
  role: "carrier",
  origin: "state_directory",
  permit: "hg01234",
  utcId: "481",
  usdot: "0123456",
  confirmed: true,
};
const broker = {
  name: "Demo Desk",
  role: "broker",
  origin: "incoming",
  mc: "00123",
  confirmed: true,
};
const helper = { name: "Sample Help", role: "labor", origin: "referral", confirmed: true };
const quote = {
  vendor: "Star Demo",
  kind: "estimate",
  role: "carrier",
  identifier: "HG01234",
  quoteType: "binding",
  valuation: "unknown",
  total: "1299.88",
};
const lead = (p = carrier, b = start()) => apply(b, "lead", p);
const first = (b) => X.leads(b)[0].id;
const survey = { kind: "survey", surveyOn: "2027-02-11", followUpOn: "2027-02-12" };
test("start before any bid. Preserve public roles, UTC ID, permits and federal numbers separately", () => {
  let b = lead();
  assert.equal(b.offers.length, 0);
  assert.equal(b.checks.length, 0);
  assert.match(show(b, "movers"), /Shortlist/);
  const wa = show(b, "companies");
  for (const text of [
    "Sample Star Movers LLC",
    "Star Demo",
    "UTC ID 481",
    "HG01234",
    "USDOT 0123456",
    "Washington UTC directory",
    E.LINKS.waDirectory.replaceAll("&", "&amp;"),
  ])
    assert.ok(wa.includes(text), text);
  const seed = sheet("leadOffer", b, first(b));
  assert.match(seed, /value="HG01234"/);
  assert.doesNotMatch(seed, /USDOT 0123456|value="0123456"/);
  for (const change of [
    { name: "" },
    { name: "Call 206 555 0199" },
    { name: "Test Movers, Suite B" },
    { name: "Office@demo.invalid" },
    { name: "12 Cedar Dr" },
    { tradeName: "PIN 2121" },
    { tradeName: "demo.com" },
    { tradeName: "Gate code 4421" },
    { name: "Hidden\u202edd" },
    { usdot: "USDOT00123" },
    { utcId: "001" },
    { mc: "0000" },
    { permit: "207" },
    { permit: "HG123 x" },
    { permit: "HG0123456789012" },
    { origin: "https://www.example.org" },
    { role: "licensed" },
    { confirmed: false },
  ])
    assert.throws(() => lead({ ...carrier, ...change }), JSON.stringify(change));
  b = lead(broker, b);
  b = reopen(lead(helper, b));
  assert.equal(X.leads(b).length, 3);
  const labor = X.leads(b)[2];
  assert.throws(() => sheet("leadOffer", b, labor.id), /helper/);
  b = apply(b, "profile", { ...profile, toCity: "Portland", toState: "OR" });
  assert.match(show(b, "companies"), /fmcsa\.dot\.gov/);
  assert.match(sheet("leadOffer", b, first(b)), /value="USDOT 0123456"/);
  assert.match(sheet("leadOffer", b, X.leads(b)[1].id), /value="MC 00123"/);
  assert.equal(b.checks.length, 0);
});

test("a duplicate name, trade name or registration prompts review and never silently merges firms", () => {
  let b = lead();
  for (const change of [
    { name: "Sample-Star Movers, Inc." },
    { name: "STAR DEMO" },
    { tradeName: "Star Demo" },
    { permit: "HG01234" },
    { usdot: "0123456" },
    { utcId: "481" },
  ])
    assert.throws(() => lead({ ...broker, ...change }, b), /overlaps/);
  b = lead({ ...broker, name: "Star Demo", separate: true }, b);
  assert.notEqual(first(b), X.leads(b)[1].id);
  assert.match(show(b, "companies"), /overlaps another entry/);
  assert.throws(() => apply(b, "lead", carrier, first(b)), /overlaps/);
  b = apply(b, "lead", { ...carrier, tradeName: "Star Limited" }, first(b));
  assert.doesNotMatch(show(b, "companies"), /overlaps another entry/);
  assert.equal(X.leads(b).length, 2);
});

test("survey and follow-up are private dated reminders. Replacing or pausing expires the previous export here", () => {
  let b = lead();
  const id = first(b);
  const log = (values) => apply(b, "contact", values, id);
  for (const values of [
    { kind: "survey" },
    { ...survey, kind: "called" },
    { ...survey, followUpOn: "2027-02-10" },
    { kind: "declined", followUpOn: "2027-02-11" },
    { ...survey, surveyOn: "2027-02-29" },
  ])
    assert.throws(() => log(values));
  b = reopen(log(survey));
  assert.equal(X.contacts(b, id).length, 1);
  assert.equal(X.schedule(b).length, 2);
  assert.match(show(b, "plan"), /Company dates/);
  const ics = E.calendar(b, new Date("2026-12-26T12:00:00.000Z"));
  for (const token of [
    "SUMMARY:Prepare for a survey",
    "SUMMARY:Follow up about moving services",
    "DTSTART;VALUE=DATE:20270211",
    "DTSTART;VALUE=DATE:20270212",
  ])
    assert.ok(ics.includes(token), token);
  // "481" is also a possible part of a random UUID. Check each
  // calendar ID separately and check every other byte for disclosures.
  const ids = new Set();
  const payload = ics
    .split("\r\n")
    .filter((line) => {
      if (!line.startsWith("UID:")) return true;
      const uid = line.slice(4).split("@")[0];
      assert.match(uid, E.ID);
      assert.equal(line, `UID:${uid}@homer.invalid`);
      assert.equal(ids.has(uid), false);
      assert.equal(E.serialize(b).includes(uid), false);
      ids.add(uid);
      return false;
    })
    .join("\r\n");
  assert.equal(ids.size, E.calendarRows(b).length);
  assert.doesNotMatch(payload, /Star|481|Bellevue|0123456|HG01234/);
  assert.doesNotMatch(U.content(P.paper(b, "plan")), /Star Demo|Sample Star Movers/);
  assert.throws(() => log({ kind: "called" }), /replacing/);
  b = log({ kind: "survey", surveyOn: "2027-02-21", replace: true });
  assert.match(show(b, "companies"), /on or after/);
  assert.doesNotMatch(E.calendar(b), /SUMMARY:Follow up/);
  b = apply(b, "profile", { ...profile, toState: "OR", toCity: "Portland" });
  assert.match(show(b, "companies"), /route has changed/);
  b = reopen(log({ kind: "declined", replace: true }));
  assert.equal(X.schedule(b).length, 0);
  assert.equal(X.contacts(b, id).at(-1).route, "interstate");
  assert.throws(() => sheet("estimateRequest", b, id), /Resume/);
  assert.doesNotMatch(E.calendar(b), /SUMMARY:Prepare for a survey/);
  assert.match(show(b, "companies"), /Paused contacts/);
  b = log({ kind: "reopen", followUpOn: "2027-02-18" });
  assert.equal(X.schedule(b).length, 1);
  assert.equal(X.contacts(b, id).length, 4);
  b = log({ kind: "unavailable", replace: true });
  assert.equal(X.schedule(b).length, 0);
  assert.equal(b.entries.length, 0);
  assert.equal(b.checks.length, 0);
});

test("draft includes only opted-in groups and sums loose pieces. Labor quote covers chosen ends only", () => {
  let b = lead(helper, lead(carrier, E.example("2026-12-26")));
  const id = first(b),
    help = X.leads(b)[1].id;
  b = apply(b, "contact", survey, id);
  b = apply(b, "access", { originStairs: "2", destinationElevator: "yes", "need-assembly": true });
  b = apply(b, "item", {
    number: 5,
    label: "Secret drawer",
    type: "item",
    quantity: 6,
    room: "Studio",
    disposition: "move",
  });
  b = apply(b, "costOption", { title: "My price", method: "rental" });
  const original = E.serialize(b);
  const initial = N.request(b, id);
  assert.doesNotMatch(initial, /Seattle|Bellevue|2027|stairs|8 loose|Star Demo/);
  const requested = N.request(
    b,
    id,
    dataFor({ cities: true, windows: true, access: true, count: true }),
  );
  for (const token of [
    "Seattle, WA",
    "Bellevue, WA",
    "2027-01-07",
    "2 flights of stairs",
    "elevator needed",
    "8 loose pieces",
    "2 numbered cartons",
  ])
    assert.ok(requested.includes(token), token);
  assert.doesNotMatch(
    requested,
    /Secret|Studio|table|Maple|Harbor|025|481|Star Demo|Sample|My price|2027-02-11|Kitchen|0123456|\$/,
  );
  assert.match(sheet("estimateRequest", b, help), /Loading at pickup/);
  const work = N.request(b, help, dataFor({ loading: true, unloading: true, access: true }));
  assert.match(work, /loading at pickup and unloading at delivery/);
  assert.match(work, /without transportation/);
  assert.doesNotMatch(work, /custody|Star|Seattle|2027/);
  assert.doesNotMatch(N.request(b, help, dataFor({ loading: true })), /unloading/);
  assert.equal(E.serialize(b), original);
  const fields = { ...profile, fromCity: "Northeast Main Street", toCity: "Demo.com" };
  assert.throws(() => apply(b, "profile", fields), /city names/);
  // Outbound templates must also handle an older record before validation.
  const bad = { ...b, profile: { ...b.profile, ...fields } };
  assert.doesNotMatch(N.request(bad, id, dataFor({ cities: true })), /Northeast|Demo.com/);
});

test("link details follow revisions and protect handoff. Erasing a company leaves its independent offers", () => {
  let b = lead();
  const id = first(b);
  b = apply(b, "contact", survey, id);
  b = apply(b, "leadOffer", quote, id);
  const firstOffer = b.offers[0];
  assert.equal(b.selected, null);
  assert.deepEqual(E.handoff(b, firstOffer).concerns, []);
  assert.ok(E.handoff(b, firstOffer).gaps.length);
  assert.deepEqual(X.leads(b)[0].offerIds, [firstOffer.id]);
  b = apply(
    b,
    "offer",
    {
      ...quote,
      vendor: "Different company",
      role: "broker",
      kind: "agreed",
      identifier: "MC 0321",
    },
    firstOffer.id,
  );
  const revised = b.offers[1];
  assert.equal(X.related(b, revised).length, 1);
  assert.throws(() => sheet("linkLead", b, revised.id));
  b = apply(b, "choose", {}, revised.id);
  b = apply(b, "costOption", { title: "Moving crew", method: "professional", offerId: revised.id });
  b = reopen(b);
  const messages = E.handoff(b).concerns.join(" ");
  for (const text of ["name differs", "role changed", "registration differs"])
    assert.ok(messages.includes(text), text);
  for (const tab of ["money", "truck", "movers", "companies"])
    assert.match(show(b, tab), /role changed/);
  const option = b.planning.costs[0];
  assert.match(Z.review(b, option).gaps.join(" "), /role changed/);
  assert.throws(() => apply(b, "lead", helper, id), /transport quote/);
  b = apply(b, "eraseLead", {}, id);
  assert.equal(X.leads(b).length, 0);
  assert.equal(X.schedule(b).length, 0);
  assert.equal(b.planning.contacts.length, 0);
  assert.equal(E.chosen(b).terms.vendor, "Different company");
  assert.equal(b.offers.length, 2);
  assert.doesNotMatch(E.serialize(b), /Sample Star Movers|"0123456"|2027-02-11/);
  assert.equal(Z.row(b, option.id).changed.includes("sources"), true);
  assert.ok(E.handoff(b).gaps.length);
});

test("attach an existing quote, detach a mistaken link and erase the quote without deleting the contact", () => {
  let b = lead(helper, lead());
  b = apply(b, "offer", quote);
  const id = b.offers[0].id;
  const link = (lead, confirmed = true) => apply(b, "linkLead", { lead, confirmed }, id);
  assert.throws(() => link(X.leads(b)[1].id), /transport company/);
  assert.throws(() => link(first(b), false));
  b = link(first(b));
  assert.equal(X.related(b, b.offers[0]).length, 1);
  b = link("");
  assert.equal(X.related(b, b.offers[0]).length, 0);
  b = link(first(b));
  b = reopen(apply(b, "remove", {}, id, "offers"));
  assert.equal(b.offers.length, 0);
  assert.equal(X.leads(b).length, 2);
  assert.deepEqual(X.leads(b)[0].offerIds, []);
});
