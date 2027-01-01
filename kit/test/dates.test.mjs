import assert from "node:assert/strict";
import test from "node:test";
import * as D from "../src/bookings.mjs";
import * as E from "../src/engine.mjs";
import * as T from "../src/transport.mjs";
import * as U from "../src/ui.mjs";
import { apply, guide, reopen, sheet, show } from "./helpers.mjs";

const trip = (b, pickup = b.profile.pickupOn, delivery = b.profile.deliveryOn) => ({
  fromCity: b.profile.fromCity,
  fromState: b.profile.fromState,
  toCity: b.profile.toCity,
  toState: b.profile.toState,
  method: b.profile.method,
  pickup: pickup || "",
  delivery: delivery || "",
});
const pickupChange = "Move pickup from January 8, 2027 to January 9, 2027";
const rental = {
  kind: "truck",
  vendor: "Fictional rental",
  equipment: "15 ft",
  coverage: "Protection terms attached",
  fromCity: "Seattle",
  toCity: "Bellevue",
  startFirst: "2027-01-08",
  endFirst: "2027-01-09",
  total: "189.51",
};

test("date proposals are suggestions with years and labels. Old, contradictory and uncertain days stay out", () => {
  const b = guide();
  assert.deepEqual(E.proposeDates(b, `${pickupChange}\nDelivery: 2027-01-10`), {
    pickup: "2027-01-09",
    delivery: "2027-01-10",
  });
  assert.deepEqual(E.proposeDates(b, "Drop off: Feb. 1, 2027"), { delivery: "2027-02-01" });
  const text = U.content(D.suggested(b, pickupChange));
  assert.match(text, /Use pickup · Jan 9/);
  for (const bad of [
    "01/09/2027",
    "Pickup 4/5",
    "Pickup: 04/05/2027",
    "Pickup: 2027-02-29",
    "Your pickup is Tuesday",
    "Pickup: June 17",
    "Pickup: June 17–18, 2027",
    "Pickup: 2027-01-08\nPickup: 2027-01-08",
    "Pickup: 2027-01-10\nDelivery: 2027-01-08",
    "Pickup: January 8, 2027\nGate code 5555",
    "Pickup: 2027-01-08\nor 2027-01-10",
    "Move pickup from Jan 7, 2027 to Jan 8, 2027",
    "Delivery? March 9, 2027",
    "Revised pickup January 5, 2027 (maybe)",
  ])
    assert.throws(() => E.proposeDates(b, bad), bad);
  assert.equal(b.profile.pickupOn, "2027-01-08");
});

test("a pending day surfaces the elevator, labor and offer conflicts before accepting only pickup", () => {
  const b = guide(),
    unchanged = E.serialize(b);
  const proposed = { ...b.profile, pickupOn: "2027-01-09" };
  const view = E.previewProfile(b, proposed);
  assert.equal(view.changes.length, 1);
  assert.equal(view.messages.length, 3);
  assert.ok(view.messages.some((t) => t.includes("Helpers are booked")));
  assert.ok(
    view.messages.some(
      (t) =>
        t.includes("Elevator confirmed") &&
        t.includes("on Jan 9, 2027") &&
        t.includes("Jan 8, 2027"),
    ),
  );
  assert.ok(view.reply.includes("from Jan 8, 2027 to Jan 9, 2027"));
  assert.doesNotMatch(view.reply, /Sample help|Sample broker|Elevator confirmed|Oak table/);
  assert.ok(U.content(D.reviewDates(b, proposed).body).includes("Reply without accepting"));
  assert.equal(E.serialize(b), unchanged);
  const next = reopen(
    apply(b, "profile", {
      ...trip(b, "2027-01-09"),
      proposedDates: `${pickupChange}\nDelivery: 2027-01-10`,
    }),
  );
  assert.equal(next.profile.deliveryOn, b.profile.deliveryOn);
  assert.equal(next.profile.pickupOn, "2027-01-09");
  assert.equal(T.previous(next).length, 2);
  assert.equal(T.previous(next).at(-1).previousOn, "2027-01-08");
  assert.ok(!E.serialize(next).includes("Move pickup from"));
  assert.deepEqual(next.done, b.done);
  assert.equal(E.conflicts(next).length, 3);
  assert.match(show(next, "plan"), /Earlier dates/);
  assert.ok(E.tasks(next).some((t) => t.key === "access" && t.done));
  const back = apply(next, "profile", trip(b));
  assert.equal(T.previous(back).length, 3);
  assert.equal(T.previous(back).at(-1).previousOn, "2027-01-09");
  assert.throws(() => apply(back, "profile", trip(b, null)), /Confirm clearing/);
  const removed = apply(back, "profile", { ...trip(b, null), confirmed: true });
  assert.equal(T.previous(removed).length, 0);
  assert.equal(removed.profile.pickupOn, null);
  assert.equal(E.dates(removed).pickup, "2027-01-08");
  const erased = apply(next, "eraseDates", {});
  assert.equal(T.previous(erased).length, 0);
  assert.equal(erased.profile.pickupOn, "2027-01-09");
});

test("costs, private calendar and appointment warnings use current versions only, including delivery-only changes", () => {
  let b = guide();
  assert.deepEqual(T.totals(b), { known: 40000, missing: 0, count: 1 });
  b = apply(b, "rental", rental);
  const first = T.current(b).find((r) => r.terms.kind === "truck");
  assert.equal(first.terms.startWindow.flexibility, "exact");
  assert.equal(T.totals(b).known, 58951);
  const after = E.previewProfile(b, { ...b.profile, deliveryOn: "2027-01-10" });
  assert.ok(after.messages.some((s) => s.includes("due back before delivery")));
  const plan = apply(b, "profile", trip(b, b.profile.pickupOn, "2027-01-10"));
  const changed = reopen(
    apply(plan, "rental", { ...rental, endFirst: "2027-01-10", total: "220" }, first.id),
  );
  assert.ok(!E.conflicts(changed).some((s) => s.includes("due back")));
  assert.equal(T.totals(changed).known, 62000);
  assert.equal(E.balance(changed).linked, 30000);
  assert.equal(T.current(changed).length, 2);
  const row = T.current(changed).find((r) => r.terms.kind === "truck");
  assert.equal(T.earlier(changed, row.id)[0].id, first.id);
  assert.ok(D.differences(first.terms, row.terms).some((c) => c.value === "$220.00"));
  assert.match(show(changed, "transport"), /Earlier confirmations/);
  assert.match(sheet("rental", changed, row.id), /220.00/);
  const calendar = E.calendar(changed);
  assert.doesNotMatch(
    calendar,
    /Sample|Fictional rental|Protection|Seattle, WA|Oak table|Elevator confirmed/,
  );
  assert.equal(calendar.match(/SUMMARY:Return truck/g).length, 1);
  assert.equal(calendar.match(/SUMMARY:Meet helpers/g).length, 1);
  assert.match(
    calendar,
    /DTSTART;VALUE=DATE:20270110\r\nDTEND;VALUE=DATE:20270111\r\nSUMMARY:Return truck/,
  );
  const print = U.content(D.schedule(changed));
  assert.ok(print.includes("Fictional rental"));
  const missing = apply(changed, "rental", { kind: "storage", vendor: "Storage provider" });
  assert.equal(T.totals(missing).missing, 1);
  assert.equal(T.totals(missing).known, 62000);
  const reset = apply(changed, "eraseRental", {}, row.id);
  assert.equal(T.totals(reset).known, 58951);
  assert.ok(E.conflicts(reset).some((x) => x.includes("due back")));
  const remove = apply(changed, "eraseRental", {}, row.id, "all");
  assert.equal(T.totals(remove).known, 40000);
  assert.ok(!E.serialize(remove).includes("Fictional rental"));
});

test("removing one revision splices the surviving versions without duplicate bills", () => {
  let b = apply(guide(), "rental", rental);
  const one = T.current(b).at(-1);
  b = apply(b, "rental", { ...rental, total: "200" }, one.id);
  const two = T.current(b).at(-1);
  b = apply(b, "rental", { ...rental, total: "205" }, two.id);
  assert.throws(() => sheet("rental", b, one.id), /changed/);
  const edited = reopen(apply(b, "eraseRental", {}, two.id));
  assert.equal(T.current(edited).length, 2);
  assert.equal(T.current(edited).at(-1).supersedesId, one.id);
  assert.equal(T.totals(edited).known, 60500);
  assert.ok(!E.serialize(edited).includes(two.id));
});

test("cities, multi-day windows and labor details cannot be confused with addresses or service dates", () => {
  const b = guide();
  for (const invalid of [
    { workers: "1.2" },
    { hours: "-2" },
    { hours: "1.999" },
    { toCity: "12 Example Road" },
    { fromCity: "Test Avenue" },
    { coverage: "Access code 1234" },
    { endFirst: "2027-01-07" },
    { startLast: "2027-01-02" },
    { total: "3.124" },
  ]) {
    assert.throws(() => apply(b, "rental", { ...rental, ...invalid }));
  }
  const overlapping = apply(b, "rental", {
    ...rental,
    startLast: "2027-01-11",
    endLast: "2027-01-15",
  });
  assert.ok(E.conflicts(overlapping).some((w) => w.includes("overlap")));
  assert.ok(E.conflicts(overlapping).some((w) => w.includes("after loading")));
  assert.ok(T.questions(T.current(overlapping).at(-1).terms).some((t) => t.includes("mileage")));
});
