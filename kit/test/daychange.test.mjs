import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-daychange.mjs";
import * as D from "../src/bookings.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as T from "../src/transport.mjs";
import * as U from "../src/ui.mjs";
import { dataFor, guide, reopen, show } from "./helpers.mjs";

const examples = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/date-requests.json", import.meta.url)),
);
const sample = "We need to change pickup from Friday to Saturday.";
const on = (day) => ({ pickupOn: day });
test("calendar requests share a grammar but never choose a week automatically", () => {
  assert.equal(source(), readFileSync(destination, "utf8"));
  assert.ok(examples.length >= 90);
  for (const { text, kind, prior, choices, requested, inferred } of examples) {
    const b = E.blank();
    b.profile[`${kind}On`] = prior;
    const before = E.serialize(b);
    if (!choices.length) assert.throws(() => E.dateRequest(b, text), text);
    else {
      const results = E.dateRequest(b, text);
      assert.equal(results.length, 1, text);
      const [got] = results;
      assert.equal(got.kind, kind, text);
      assert.deepEqual(got.choices, choices, text);
      assert.equal(got.requested, requested, text);
      assert.equal(got.inferred, inferred, text);
      if (requested || inferred) assert.throws(() => E.proposeDates(b, text));
    }
    assert.equal(E.serialize(b), before);
  }
});

test("a reminder based on an offer does not establish an exact prior day", () => {
  const b = guide();
  b.profile.pickupOn = null;
  assert.equal(E.dates(b).pickup, "2027-01-08");
  assert.throws(() => E.dateRequest(b, sample), /earlier day/);
  const old = E.chosen(b);
  old.terms.pickup.latestOn = "2027-01-10";
  assert.throws(() => E.dateRequest(b, "Move pickup from Jan 8 to Jan 9"));
  const change = E.previewProfile(b, { ...b.profile, ...on("2027-01-09") });
  assert.doesNotMatch(change.reply, /from Jan 8/);
  assert.ok(change.messages.some((m) => m.includes("throughout")));
  assert.match(U.content(D.currentDays(b)), /Reminders start Jan 8, 2027/);
  for (const input of [
    "\n".repeat(11) + sample,
    " ".repeat(1025) + sample,
    `${sample}\n1234 secret`,
    "Move pickup from January 8, 2027 to January 9, 2027.\nOr January 11",
    `${sample}\nGate code 1234`,
    `${sample}\u2028`,
    `${sample}\u0000`,
    `${sample}\u200B`,
  ]) {
    assert.throws(() => E.dateRequest(b, input));
  }
});

test("each adjacent day explains its effects, including an elevator that was already in conflict", () => {
  const b = guide(),
    before = E.serialize(b);
  const choices = E.dateRequest(b, sample);
  const [q] = choices;
  assert.equal(q.line, 1);
  const [earlier, later] = q.choices.map((day) => E.choiceImpact(b, q, day));
  assert.deepEqual(q.choices, ["2027-01-02", "2027-01-09"]);
  assert.ok(
    later.continuing.some((t) => t.includes("Elevator confirmed") && t.includes("on Jan 9, 2027")),
  );
  assert.ok(
    earlier.continuing.some(
      (t) => t.includes("Elevator confirmed") && t.includes("on Jan 2, 2027"),
    ),
  );
  assert.ok(earlier.added.some((t) => t.includes("offer’s window")));
  assert.ok(later.added.some((t) => t.includes("Helpers are booked")));
  assert.ok(!earlier.added.some((t) => t.includes("Helpers are booked")));
  assert.throws(() => E.choiceImpact(b, q, "2027-01-16"));
  const ask = D.weekQuestion(choices);
  assert.match(ask, /Which Saturday.*pickup/);
  assert.match(ask, /unchanged/);
  const html = U.content(D.suggested(b, sample));
  assert.match(html, /Saturday · Jan 2, 2027/);
  assert.match(html, /Saturday · Jan 9, 2027/);
  assert.match(html, /Earlier than Jan 8/);
  assert.match(html, /Later than Jan 8/);
  assert.match(html, /Ask which date/);
  for (const draft of [ask, E.previewProfile(b, { ...b.profile, ...on(q.choices[1]) }).reply]) {
    assert.doesNotMatch(
      draft,
      /Elevator|Sample|We need|[0-9]{3}-[0-9]{4}|Seattle|Bellevue|Oak table|000719|delivery/i,
    );
  }
  assert.equal(E.serialize(b), before);
  assert.ok(show(b, "plan").includes("Review a date change"));
});

test("choose only pickup, keep appointments, withdraw after changed evidence and preserve manual work", () => {
  const b = guide(),
    before = E.serialize(b),
    raw = `${sample}\nDelivery: 2027-01-10`;
  const form = F.record("profile", b, "dates");
  const html = U.content(F.sheet(form));
  assert.match(html, /name="acceptDates"/);
  assert.doesNotMatch(html, /name="method"|name="fromCity"|name="differentSites"/);
  const d = form.dayReview,
    next = { ...b.profile };
  const day = "2027-01-09";
  assert.throws(() => d.choose(b, raw, next, "pickup", "2027-01-10"));
  next.pickupOn = d.choose(b, raw, next, "pickup", day);
  const fd = dataFor({
    pickup: day,
    delivery: b.profile.deliveryOn,
    proposedDates: raw,
    acceptDates: true,
  });
  const commit = (book = b, info = fd) => reopen(E.update(book, (n) => form.apply(n, info)));
  assert.throws(() => commit(), /Review/);
  d.approve(b, next, true);
  assert.equal(E.serialize(b), before);
  const saved = commit();
  assert.deepEqual(saved.profile, next);
  assert.deepEqual(saved.bookings, b.bookings);
  assert.deepEqual(saved.done, b.done);
  assert.deepEqual(saved.offers, b.offers);
  assert.equal(T.previous(saved).at(-1).previousOn, b.profile.pickupOn);
  assert.equal(E.serialize(saved).includes(sample), false);
  assert.match(E.calendar(saved), /DTSTART;VALUE=DATE:20270109/);
  assert.doesNotMatch(E.calendar(saved), /Saturday|Elevator confirmed|Sample help/);
  const modified = structuredClone(b);
  modified.bookings[0].startOn = "2027-01-05";
  assert.throws(() => commit(modified), /schedule changed/);
  const swapped = structuredClone(b);
  swapped.selected = null;
  assert.throws(() => commit(swapped), /schedule changed/);
  const stale = dataFor(Object.fromEntries(fd));
  stale.set("proposedDates", "Delivery: 2027-01-22");
  assert.throws(() => commit(b, stale), /message changed/);
  assert.deepEqual(d.change("proposedDates", next), { pickup: "2027-01-08" });
  assert.throws(() => commit(), /Review/);
  const manual = { ...next, ...on("2027-01-07") };
  const selected = { ...manual, pickupOn: d.choose(b, raw, manual, "pickup", day) };
  assert.equal(d.undo("pickup", selected.pickupOn), manual.pickupOn);
  d.choose(b, raw, manual, "pickup", day);
  d.change("pickup", manual);
  assert.deepEqual(d.change("proposedDates", manual), {});
  assert.deepEqual(d.used, {});
  assert.equal(E.serialize(b), before);
});
test("proposal crossing delivery can be previewed and corrected but never accepted in reverse", () => {
  const b = guide(),
    text = "Shift pickup from Friday to Sunday\nChange delivery from Saturday to Tuesday";
  const [pickup, delivery] = E.dateRequest(b, text);
  const next = E.choiceImpact(b, pickup, "2027-01-10");
  assert.ok(next.invalid && next.messages.some((t) => t.includes("before pickup")));
  const form = F.record("profile", b, "dates"),
    d = form.dayReview,
    profile = { ...b.profile };
  profile.pickupOn = d.choose(b, text, profile, "pickup", "2027-01-10");
  assert.throws(() => d.approve(b, profile, true), /before pickup/);
  assert.ok(!E.choiceImpact(b, delivery, "2027-01-12", profile).invalid);
  profile.deliveryOn = d.choose(b, text, profile, "delivery", "2027-01-12");
  d.approve(b, profile, true);
  const fd = dataFor({
    pickup: profile.pickupOn,
    delivery: profile.deliveryOn,
    acceptDates: true,
    proposedDates: text,
  });
  const updated = E.update(b, (n) => form.apply(n, fd));
  assert.deepEqual(updated.profile, profile);
  assert.equal(T.previous(updated).length, T.previous(b).length + 2);
  assert.deepEqual(d.change("proposedDates", profile), {
    pickup: b.profile.pickupOn,
    delivery: b.profile.deliveryOn,
  });
});

test("clearing one date or using an offer at the other stop still checks effective order", () => {
  const b = guide();
  const terms = E.chosen(b).terms;
  b.profile.deliveryOn = null;
  terms.delivery.latestOn = "2027-01-11";
  const previous = E.serialize(b);
  const request = E.dateRequest(b, "Pickup: 2027-01-12")[0];
  const invalid = E.choiceImpact(b, request, "2027-01-12");
  assert.ok(invalid.invalid);
  assert.ok(invalid.messages.some((m) => m.includes("before pickup")));
  const next = { ...b.profile, pickupOn: "2027-01-12" };
  const view = F.record("profile", b, "dates");
  assert.throws(() => E.previewProfile(b, next), /before pickup/);
  assert.throws(() => view.dayReview.approve(b, next, true), /before pickup/);
  assert.throws(() => E.changeProfile(b, next), /before pickup/);
  assert.equal(E.serialize(b), previous);
  const overlap = E.previewProfile(b, { ...next, pickupOn: "2027-01-10" });
  assert.ok(overlap.added.some((m) => m.includes("opens before pickup")));
  assert.equal(overlap.after.delivery, "2027-01-09");
  assert.equal(E.serialize(b), previous);
  const later = guide();
  later.profile.pickupOn = "2027-01-14";
  later.profile.deliveryOn = "2027-01-15";
  assert.throws(
    () => E.changeProfile(later, { ...later.profile, deliveryOn: null }, true),
    /before pickup/,
  );
  const symmetric = guide();
  symmetric.profile.pickupOn = null;
  assert.throws(
    () => E.previewProfile(symmetric, { ...symmetric.profile, deliveryOn: "2027-01-07" }),
    /before pickup/,
  );
});
