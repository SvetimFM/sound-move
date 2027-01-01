import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as O from "../src/opener.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { fixtureIDs } from "./helpers.mjs";

const base = {
  ...E.blank().profile,
  fromCity: "Seattle",
  fromState: "WA",
  toCity: "Seattle",
  toState: "WA",
  method: "rental",
};
const days = ["2026-12-31", "2027-01-01", "2027-03-14", "2027-11-07", "2028-02-29"];
const html = (p) => U.content(O.form(p));

test("only a matching, valid setup day offers a second stop", () => {
  assert.doesNotMatch(html(base), /name="sameDay"/);
  assert.match(html(base), /Pickup day/);
  for (const method of Object.keys(E.METHOD))
    for (const day of days) {
      const p = { ...base, method, pickupOn: day };
      const pick = O.dates({ ...p, deliveryOn: day }, null);
      const both = O.dates(p, day);
      assert.deepEqual(pick, p);
      assert.match(O.preview(pick).summary, /Pickup only · Delivery open/);
      assert.match(html(pick), /name="sameDay"/);
      assert.doesNotMatch(html(pick), /name="sameDay"[^>]+checked/);
      assert.equal(both.deliveryOn, day);
      assert.match(html(both), /name="sameDay"[^>]+checked/);
      assert.ok(html(both).includes(`Delivery on ${E.dayName(day)} too`));
      assert.match(O.preview(both).summary, /Pickup and delivery/);
      assert.match(U.content(O.quickDates(both)), /Pickup and delivery/);
      for (const confirmed of [
        "on",
        true,
        "2028-02-30",
        "wrong",
        E.shiftDay(day, 1),
        undefined,
        null,
      ]) {
        assert.equal(O.dates(both, confirmed).deliveryOn, null);
      }
      const partial = O.dates(both, day, true);
      assert.equal(partial.deliveryOn, null);
      assert.throws(() => O.make(partial), /calendar date/);
      for (const dest of [
        ["Spokane", "WA"],
        ["Portland", "OR"],
        ["Miami", "FL"],
        ["", ""],
      ]) {
        const [toCity, toState] = dest;
        const b = O.make({ ...both, toCity, toState });
        assert.equal(b.profile.deliveryOn, day);
        assert.equal(b.profile.pickupOn, day);
        assert.equal(b.stage, "planning");
        assert.deepEqual(b.bookings, []);
        assert.ok(E.tasks(b).every((t) => !t.done));
        assert.deepEqual(E.parseBook(E.serialize(b)).profile, b.profile);
      }
    }
  for (const day of [
    "2027-02-29",
    "2028-02-30",
    "2027-02",
    "incomplete",
    "1899-12-31",
    "2200-01-01",
    null,
  ]) {
    const p = O.dates({ ...base, pickupOn: day }, day);
    assert.equal(p.deliveryOn, null);
    assert.equal(U.content(O.deliveryChoice(p)), "");
    assert.equal(O.quickDates(p), null);
    if (day) {
      assert.match(O.preview(p).summary, /Check the date/);
      const { firstStops } = O.shortcut(p);
      assert.equal(firstStops.offer, null);
      assert.deepEqual(
        [firstStops.open.profile.pickupOn, firstStops.open.profile.deliveryOn],
        [null, null],
      );
    }
  }
});

test("both calendar ends stay editable and existing profile edits retain independent days", () => {
  for (const day of days) {
    const pick = O.make({ ...base, pickupOn: day });
    const both = O.make(O.dates(pick.profile, day));
    const tasks = E.tasks(pick);
    assert.equal(tasks.length, 16);
    assert.deepEqual(
      tasks
        .filter((t) => !t.day)
        .map((t) => t.key)
        .sort(),
      ["curb-delivery", "delivery", "post-delivery", "receipts", "services-new"],
    );
    assert.equal(E.tasks(both).length, 16);
    assert.ok(E.tasks(both).every((t) => t.day));
    assert.equal(E.calendarRows(pick).length + 5, E.calendarRows(both).length);
    assert.deepEqual(
      E.calendarRows(both)
        .filter((t) => t.day === day)
        .map((t) => t.key)
        .sort(),
      ["delivery", "pickup", "receipts"],
    );
    const cal = E.calendar(both);
    assert.doesNotMatch(cal, /Seattle, WA|→|Kent|LOCATION:/);
    assert.match(cal, /Check delivery/);
    assert.match(cal, /Check load at pickup/);
    const tomorrow = E.shiftDay(day, 1);
    const edit = F.dateProfile(new Map([["delivery", tomorrow]]), both.profile);
    const move = O.make(edit);
    assert.deepEqual(E.dates(move), { pickup: day, delivery: tomorrow });
    assert.equal(E.tasks(move).find((t) => t.key === "delivery").day, tomorrow);
    const later = O.make(F.dateProfile(new Map([["pickup", tomorrow]]), move.profile));
    assert.deepEqual(E.dates(later), { pickup: tomorrow, delivery: tomorrow });
    const unconfirmed = O.make(F.dateProfile(new Map([["delivery", ""]]), later.profile));
    assert.deepEqual(E.dates(unconfirmed), { pickup: tomorrow, delivery: null });
  }
});

test("a pasted pair lets the resident choose whether to preserve both dates on a shortcut", () => {
  const pasted = {
    ...base,
    fromCity: "Seattle, WA to Portland, OR",
    fromState: "",
    toCity: "",
    toState: "",
    pickupOn: days[0],
  };
  for (const confirmation of [null, days[0]]) {
    const p = O.dates(pasted, confirmation);
    const { base: b, firstStops } = O.shortcut(p);
    assert.throws(() => O.make(p), /Use both cities/);
    assert.equal(b.profile.deliveryOn, null);
    const line = U.content(O.quickChoice(firstStops));
    assert.match(
      line,
      confirmation
        ? /Dec 31, 2026 · Pickup and delivery/
        : /Dec 31, 2026 · Pickup only · Delivery open/,
    );
    const chosen = O.chosenBase(firstStops, "pair").profile;
    assert.equal(chosen.fromCity, "Seattle");
    assert.equal(chosen.toState, "OR");
    assert.deepEqual([chosen.pickupOn, chosen.deliveryOn], [days[0], confirmation]);
    const dismissed = O.chosenBase(firstStops, "open").profile;
    assert.equal(dismissed.fromCity, "");
    assert.equal(dismissed.toCity, "");
    assert.deepEqual([dismissed.pickupOn, dismissed.deliveryOn], [null, null]);
    assert.equal(O.chosenBase(firstStops, "other"), null);
    const stale = O.shortcut({ ...p, fromState: "CA" }).firstStops;
    assert.equal(stale.offer, null);
    assert.doesNotMatch(U.content(O.quickChoice(stale)), /Portland|Pickup and delivery|2026/);
    assert.equal(stale.open.profile.deliveryOn, null);
  }
});

test("example never includes the household’s confirmed dates, printed details or cities", (t) => {
  fixtureIDs(t);
  // The compact calendar timestamp can also contain "2147".
  t.mock.timers.enable({ apis: ["Date"], now: Date.parse("2026-08-10T15:02:00Z") });
  const d = new O.Draft(),
    day = "2147-11-27";
  d.remember(O.dates({ ...base, fromCity: "Ravenna", pickupOn: day }, day));
  const example = E.example();
  for (const text of [
    U.content(P.view(example, "plan", "pickup", false, d.profile)),
    U.content(P.paper(example, "plan")),
    E.serialize(example),
    E.calendar(example),
  ])
    assert.doesNotMatch(text, /Ravenna|2147/);
  assert.match(html(d.profile), /name="sameDay"[^>]+checked/);
  assert.deepEqual(E.dates(O.make(d.profile)), { pickup: day, delivery: day });
  d.clear();
  assert.doesNotMatch(html(d.profile), /2147|name="sameDay"/);
});
