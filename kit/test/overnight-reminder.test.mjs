import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import { apply, guide, reopen } from "./helpers.mjs";

function checked(b = guide()) {
  return E.update(b, (n) => n.done.push("essentials", "supplies"));
}
function dates(b, pickup, delivery, extra = {}) {
  const { fromCity, fromState, toCity, toState, method } = b.profile;
  return apply(b, "profile", {
    fromCity,
    fromState,
    toCity,
    toState,
    method,
    pickup,
    delivery,
    acceptDates: true,
    ...extra,
  });
}
function changed(b, expected = false) {
  const stored = reopen(b);
  assert.equal(E.tasks(stored).find((t) => t.key === "essentials").done, expected);
  assert.equal(E.tasks(stored).find((t) => t.key === "supplies").done, true);
  assert.equal(stored.done.includes("essentials"), expected);
  return stored;
}
test("a reminder about yesterday’s bag must not silently follow a move fifteen days later", () => {
  const start = changed(checked(), true);
  const later = changed(dates(start, "2027-01-23", "2027-01-24"));
  assert.equal(E.tasks(later).find((t) => t.key === "essentials").day, "2027-01-22");
  assert.ok(E.calendar(later).includes("Set aside essentials"));
  changed(dates(later, "2027-01-08", "2027-01-09"));
  changed(dates(start, "2027-01-08", "2027-01-12"));
});
test("both endpoints, travel arrangements and the selected windows count", () => {
  const start = changed(checked(), true);
  for (const patch of [
    { fromCity: "Everett" },
    { toCity: "Kent" },
    { method: "rental", release: true },
    { differentSites: true },
  ])
    changed(dates(start, "2027-01-08", "2027-01-09", patch));
  changed(
    E.update(start, (n) => {
      n.selected = null;
    }),
  );
  const fallback = checked(
    E.update(guide(), (n) => {
      E.changeProfile(n, { ...n.profile, pickupOn: null, deliveryOn: null }, true);
    }),
  );
  changed(
    E.update(fallback, (n) => {
      E.chosen(n).terms.delivery.latestOn = "2027-01-13";
    }),
  );
  changed(
    E.update(fallback, (n) => {
      E.chosen(n).terms.pickup.earliestOn = "2027-01-03";
    }),
  );
  changed(
    E.update(start, (n) => {
      E.changeProfile(n, { ...n.profile, pickupOn: null }, true);
    }),
  );
});
test("an appointment, reading a move again or editing an unselected company leaves the bag alone", () => {
  const b = checked();
  changed(
    E.update(b, (n) => {
      n.bookings[0].label = "Elevator at the old home";
    }),
    true,
  );
  changed(dates(b, "2027-01-08", "2027-01-09"), true);
  changed(
    E.update(b, (n) => {
      n.offers.find((r) => r.id !== n.selected).terms.delivery = E.windowOf("2027-01-12");
    }),
    true,
  );
  changed(
    E.update(b, (n) => {
      n.stage = "transit";
    }),
    true,
  );
});
