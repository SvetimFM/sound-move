import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as J from "../src/bills.mjs";
import * as N from "../src/companies.mjs";
import * as E from "../src/engine.mjs";
import * as P from "../src/pages.mjs";
import * as B from "../src/payment.mjs";
import * as Z from "../src/prices.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, reopen, sheet, show } from "./helpers.mjs";

const sample = () => E.parseBytes(readFileSync(new URL("../samples/family.json", import.meta.url)));
const match = {
  result: "matched",
  registeredName: "Example North Moving",
  registration: "HG00061",
  authority: "carrier_active",
  phoneOffered: "206-555-0169",
  phoneListed: "+1 206 555 0169",
  callback: "confirmed",
};
const close = { ...match, resolveConcerns: true };
const save = (b, data, id = b.selected) => apply(b, "check", data, id, "company");
const alerts = (b) => E.handoff(b).concerns.join(" ");
const denial = /office you called disputed/;
const mismatch = /phone differs/;

test("only targeted reviews display the linked warning. A labor request, a general draft and an outgoing estimate contain no accusations", () => {
  let b = sample();
  const [lead, helper] = b.planning.leads;
  for (const text of [
    show(b, "companies"),
    sheet("estimateRequest", b, lead.id),
    sheet("contact", b, lead.id),
  ]) {
    assert.match(text, denial);
    assert.match(text, mismatch);
    assert.match(text, /Example North Moving/);
    assert.match(text, /before sharing details/);
  }
  for (const id of [helper.id, ""]) assert.doesNotMatch(sheet("estimateRequest", b, id), denial);
  const draft = N.request(b, lead.id, dataFor({ cities: true, count: true }));
  assert.match(draft, /Seattle/);
  assert.match(draft, /6 loose/);
  assert.doesNotMatch(
    U.content(P.paper(b, "draft", draft)),
    /North Moving|disputed|phone differs|B003|[Cc]hairs|1,893/,
  );
  b = apply(b, "contact", { kind: "declined", replace: true }, lead.id);
  assert.match(show(b, "companies"), denial);
  assert.throws(() => N.request(b, lead.id), /Resume/);
  b = apply(b, "contact", { kind: "reopen" }, lead.id);
  assert.match(sheet("estimateRequest", b, lead.id), denial);
  assert.equal(N.request(b, lead.id, dataFor({ cities: true, count: true })), draft);
});

test("a disagreement remains after incomplete or unacknowledged calls. The private decision applies only in this tab", () => {
  let b = sample();
  const offer = E.chosen(b);
  assert.match(sheet("check", b, offer.id, "company"), denial);
  for (const delta of [
    { result: "unresolved" },
    { registration: "HG00062" },
    { registeredName: "Someone else" },
    { authority: "broker_active" },
    { authority: "restricted" },
    { authority: "unclear" },
    { phoneOffered: "", phoneListed: "" },
    { phoneListed: "206-555-0168" },
    { callback: "unanswered" },
    { callback: "denied" },
  ])
    assert.throws(() => save(b, { ...close, ...delta }), /close earlier/);
  b = save(b, { ...match, callback: "unanswered" });
  b = save(b, match);
  assert.match(alerts(b), denial);
  assert.match(alerts(b), mismatch);
  assert.equal(E.authority(b, offer, "company").current, false);
  const clean = save(b, close);
  assert.match(alerts(b), denial);
  assert.deepEqual(E.handoff(clean), { concerns: [], gaps: [] });
  assert.equal(E.hasResolvedCheck(clean), true);
  assert.doesNotMatch(sheet("check", clean, offer.id, "company"), /resolveConcerns/);
  const encoded = E.serialize(clean);
  assert.doesNotMatch(encoded, /555[^a-zA-Z0-9]{0,2}0169|resolveConcerns|resolvedCheckIds/);
  const tampered = JSON.parse(encoded);
  tampered.move.checks.at(-1).resolvedCheckIds = [b.checks[0].id];
  assert.throws(() => E.parseBook(JSON.stringify(tampered)), /Unexpected/);
  const again = E.update(clean, (n) => {
    n.stage = "pickup";
  });
  assert.deepEqual(E.handoff(again), { concerns: [], gaps: [] });
  assert.match(alerts(reopen(again)), denial);
  const otherRoute = E.update(again, (n) => {
    n.profile.toState = "OR";
  });
  assert.match(alerts(otherRoute), denial);
  const removed = apply(clean, "remove", {}, clean.checks.at(-1).id, "checks");
  assert.equal(E.hasResolvedCheck(removed), false);
  assert.match(alerts(removed), denial);
  const newCall = save(clean, { ...match, authority: "restricted" });
  assert.doesNotMatch(alerts(newCall), denial);
  assert.match(alerts(newCall), /restricted/);
  assert.match(alerts(reopen(newCall)), denial);
});

test("a new offer can't clear earlier warnings by assigning another carrier. Block the bill and cost comparison and leave unrelated bids alone", () => {
  let b = sample();
  const first = b.selected;
  const newer = E.make({
    kind: "agreed",
    baselineId: first,
    terms: {
      ...E.chosen(b).terms,
      vendor: "Example Other",
      identifier: "HG99333",
      quoteType: "nonbinding",
    },
  });
  const other = E.make({ kind: newer.kind, terms: newer.terms, baselineId: null });
  b = E.update(b, (n) => {
    n.offers.push(newer, other);
    n.selected = newer.id;
  });
  const later = { ...match, registeredName: "Example Other", registration: "HG99333" };
  b = save(b, later);
  assert.match(alerts(b), /Earlier offer · Example North Moving/);
  assert.match(alerts(b), denial);
  assert.doesNotMatch(sheet("check", b, newer.id, "company"), /resolveConcerns/);
  const ledger = show(b, "money");
  assert.match(ledger, denial);
  assert.match(ledger, /One earlier receipt was left out/);
  assert.ok(ledger.search(denial) < ledger.indexOf("One earlier receipt was left out"));
  assert.equal(E.receipts(b).linkedCents, 0);
  assert.equal(E.balance(b).paid, 22855);
  assert.match(show(b, "truck"), denial);
  assert.equal(J.obstacle(b), "company");
  assert.deepEqual(E.handoff(b, other).concerns, []);
  b = apply(b, "costOption", { title: "New offer", method: "professional", offerId: newer.id });
  assert.match(Z.review(b, b.planning.costs.at(-1)).gaps.join(" "), denial);
  b = save(b, close, first);
  assert.doesNotMatch(alerts(b), denial);
  assert.match(alerts(b), /name differs/);
  assert.equal(E.receipts(b).held, 1);
});

test("a carrier note stays visible even if the printed carrier and seller match", () => {
  let b = sample();
  const id = b.selected;
  b = E.update(b, (n) => {
    const t = E.chosen(n).terms;
    t.carrier = t.vendor;
  });
  b = save(b, close);
  assert.equal(E.reviewsCarrier(b, E.chosen(b)), false);
  b = apply(b, "check", { ...match, callback: "denied" }, id, "carrier");
  assert.equal(E.reviewsCarrier(b, E.chosen(b)), true);
  b = save(b, match);
  assert.match(alerts(b), denial);
  assert.match(show(b, "movers"), /Carrier · Check the discrepancy/);
  assert.match(show(b, "movers"), /Still open across your checks/);
  b = apply(b, "check", close, id, "carrier");
  assert.deepEqual(E.handoff(b), { concerns: [], gaps: [] });
  assert.match(alerts(reopen(b)), denial);
});

const substitute = (b) => {
  const current = E.make({
    kind: "agreed",
    baselineId: b.selected,
    terms: { ...E.chosen(b).terms, vendor: "Example Other", identifier: "HG99333" },
  });
  return E.update(b, (n) => {
    n.offers.push(current);
    n.selected = current.id;
  });
};
test("a reported office denial comes before the new name on the shortlist at all handoff stages", () => {
  const b = substitute(sample());
  for (const stage of Object.keys(E.STAGES)) {
    b.stage = stage;
    const { flags, section } = E.priority(b);
    assert.ok(flags.length <= 3);
    assert.equal(section, stage === "closed" ? "items" : stage === "planning" ? "issues" : "truck");
    assert.equal(
      flags.filter((r) => denial.test(r.detail)).length,
      stage === "closed" ? 0 : 1,
      stage,
    );
  }
  assert.match(E.handoff(b).concerns[0], denial);
});

function target(b, a = E.handoff(b).alert) {
  const html = U.content(B.concernButton(b, a));
  const match = html.match(/data-id="([^"]+)" data-extra="([^"]+)"/);
  assert.ok(match);
  return match.slice(1);
}
test("source follows version and party, even when the last call sounded reassuring", () => {
  let b = sample();
  const original = b.selected;
  const denied = b.checks.find(
    (c) => c.offerId === original && E.inquiry(b, c)?.callback === "denied",
  );
  const alert = E.handoff(b).alert;
  assert.equal(alert.checkId, denied.id);
  assert.equal(alert.imported, true);
  b = save(b, match);
  b = substitute(b);
  const current = b.selected;
  // An unresolved restriction on the new company cannot hide the reported denial.
  b = save(b, {
    ...match,
    result: "unresolved",
    authority: "restricted",
    phoneListed: "2065550177",
    callback: "unanswered",
  });
  const [id, key] = target(b);
  assert.equal(id, current);
  assert.equal(E.handoff(b).alert.checkId, denied.id);
  assert.notEqual(b.checks.at(-1).id, denied.id);
  const before = E.serialize(b);
  const details = B.evidence(b, id, key);
  assert.equal(details.concern.offerId, original);
  assert.equal(details.concern.subject, "company");
  assert.equal(details.concern.contextId, current);
  const view = U.content(details.body);
  assert.match(view, denial);
  assert.match(view, /Imported note/);
  assert.match(view, /Washington UTC/);
  assert.match(view, /Phone numbers differ/);
  assert.match(view, /Recheck this company/);
  assert.match(view, /Later · Offer #2/);
  assert.doesNotMatch(view, /206-555-|206555|Dinner|chairs|235\.99|undefined|null/);
  for (const place of ["plan", "truck", "money", "movers"]) {
    const screen = show(b, place);
    assert.ok(screen.includes(key), place);
    assert.match(screen, /From Offer #2/);
  }
  assert.ok(U.content(B.payment(b).body).includes(key));
  assert.equal(E.serialize(b), before);
  assert.doesNotMatch(
    E.offerReview(b, E.chosen(b)).questions,
    /Example North|payee.*disputed|206-|HG000/,
  );
  // A higher priority question on the current version cannot reuse the old pointer.
  let changed = save(b, { ...match, result: "unresolved", callback: "denied" });
  assert.throws(() => B.evidence(changed, id, key), /changed/);
  changed = E.update(b, (n) => E.forget(n, "checks", denied.id));
  assert.throws(() => B.evidence(changed, id, key), /changed/);
  assert.throws(() => B.evidence(b, original, `${key}extra`), /changed/);
  b = save(b, close, original);
  assert.throws(() => B.evidence(b, id, key), /changed/);
  assert.match(E.handoff(b).concerns[0], /restricted/);
  assert.match(E.handoff(b).concerns[1], mismatch);
  assert.equal(E.handoff(b).alert.offerId, current);
  assert.equal(E.handoff(b).alert.imported, false);
  const opened = reopen(b);
  assert.match(E.handoff(opened).concerns[0], denial);
  assert.equal(E.handoff(opened).alert.checkId, denied.id);
});
test("shortlist conflicts have their own path, and cannot start a new phone resolution", () => {
  let b = substitute(save(sample(), close));
  const [id, key] = target(b);
  const sheet = B.evidence(b, id, key);
  assert.deepEqual(sheet.concern.leadIds, [b.planning.leads[0].id]);
  assert.equal(sheet.concern.subject, undefined);
  const text = U.content(sheet.body);
  assert.match(text, /Example Other/);
  assert.match(text, /Example North Moving/);
  assert.match(text, /HG99333/);
  assert.match(text, /HG00061/);
  assert.match(text, /data-act="concernLead"/);
  assert.doesNotMatch(
    text,
    /concernCheck|resolveConcerns|Recheck this company|206-|undefined|null/,
  );
  b = E.update(b, (n) => {
    n.planning.leads[0].offerIds = [];
  });
  assert.throws(() => B.evidence(b, id, key), /changed/);
  assert.equal(E.handoff(b).alert, undefined);
});
test("one open question survives pending release, an unfinished count and charges without replacing the phase", () => {
  const b = substitute(sample());
  const amounts = E.balance(b);
  const delivery = E.cargo(b);
  const issues = apply(b, "release", { kind: "no_reply" });
  for (const stage of ["planning", "pickup", "transit", "delivery", "closed"]) {
    issues.stage = stage;
    const { section, flags } = E.priority(issues);
    assert.ok(flags.length <= 3);
    assert.equal(section, stage === "closed" ? "items" : "issues");
    if (stage === "pickup" || stage === "delivery") assert.equal(flags[0].section, "truck");
    assert.equal(flags.filter((f) => f.alert).length, stage === "closed" ? 0 : 1);
    assert.equal(
      (show(issues, "plan").match(/data-act="concern"/g) || []).length,
      stage === "closed" ? 0 : 1,
    );
  }
  assert.deepEqual(E.balance(issues), amounts);
  assert.equal(E.cargo(issues).received, delivery.received);
  assert.equal(E.cargo(issues).unchecked, delivery.unchecked);
  b.stage = "planning";
  b.profile.method = "rental";
  b.selected = null;
  assert.ok(!E.priority(b).flags.some((f) => f.alert));
  b.profile.method = "professional";
  b.stage = "pickup";
  assert.ok(!E.priority(b).flags.some((f) => f.alert));
});
test("names and related credentials cannot change a carrier question into the seller's question", () => {
  let b = sample();
  const id = b.selected;
  b = E.update(b, (n) => {
    const t = E.chosen(n).terms;
    t.carrier = t.vendor;
  });
  b = save(b, close);
  b = apply(b, "check", { ...match, callback: "denied" }, id, "carrier");
  const alert = E.handoff(b).alert;
  assert.equal(alert.subject, "carrier");
  assert.equal(alert.name, E.chosen(b).terms.vendor);
  assert.equal(alert.checkId, b.checks.at(-1).id);
  const page = B.evidence(b, ...target(b));
  assert.match(U.content(page.body), /Recheck this carrier/);
  assert.match(page.title, /Review carrier check · Offer #1/);
  assert.equal(page.concern.subject, "carrier");
  const other = save(b, match);
  assert.match(E.handoff(other).concerns[0], denial);
  assert.equal(E.handoff(other).alert.checkId, alert.checkId);
});
