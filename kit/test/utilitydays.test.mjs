import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as Locked from "../src/locked.mjs";
import * as R from "../src/records.mjs";
import { apply, reopen, sheet } from "./helpers.mjs";

const read = (path) => readFileSync(new URL(`../../schemas/${path}.json`, import.meta.url), "utf8");
const fixture = read("fixtures/SeattleServiceFile/seattle");
const friday = () => E.parseBook(fixture);
const task = (b, home) => E.tasks(b).find((r) => r.key === `services-${home}`);
const check = (b, key) => E.update(b, (n) => n.done.push(key));
function save(b, home, day) {
  const preview = E.reviewUtilityDay(b, home, day);
  return E.update(b, (n) => E.addUtilityDay(n, preview, b));
}
const before = [
  "fixtures/SeattleBook/example",
  "vectors/seattle-portable",
  "vectors/seattle-planner",
  "vectors/seattle-choices",
  "vectors/seattle-release",
  "vectors/seattle-shifts",
];

test("one home can have keys before delivery while the other keeps service past pickup", async () => {
  const b = friday();
  assert.deepEqual(JSON.parse(E.serialize(b)), JSON.parse(fixture));
  const encrypted = read("vectors/seattle-services-locked");
  assert.deepEqual(
    await Locked.unlock(
      Locked.inspect(new TextEncoder().encode(encrypted)),
      "Practice only 🌲 · Mudanza del café",
    ),
    b,
  );
  assert.equal(task(b, "old").done, false);
  assert.equal(task(b, "new").done, true);
  assert.equal(task(b, "old").day, "2026-12-30");
  assert.equal(task(b, "new").day, "2026-12-25");
  assert.equal(E.utilityStop(b, "old").date, "2027-01-13");
  assert.equal(E.utilityStop(b, "new").date, "2027-01-08");
  assert.equal(E.reservations(b).length, 2);
  assert.equal(E.conflicts(b).length, 0);
  assert.equal(E.tasks(b).filter((t) => t.booking).length, 2);
  const text = E.calendar(b);
  assert.match(text, /Old home · utility date/);
  assert.match(text, /New home · utility date/);
  assert.match(text, /Confirm final bills at the old home/);
  assert.doesNotMatch(
    text,
    /City Light|tenant|Seattle,|20270112|a0300000|Confirm service at the new/,
  );
  const changed = reopen(save(b, "new", "2027-01-09"));
  assert.equal(task(changed, "new").done, false);
  assert.equal(E.utilityStop(changed, "new").date, "2027-01-09");
  assert.equal(E.utilityStop(changed, "old").date, "2027-01-13");
  assert.deepEqual(changed.profile, b.profile);
  const atHome = E.update(changed, (n) => {
    n.stage = "closed";
  });
  assert.ok(task(atHome, "new") && task(atHome, "old"));
  assert.equal(E.tasks(atHome).filter((t) => t.booking).length, 2);
});

test("older moves keep their exact wire shape unless one of the new dates or checks is present", async () => {
  for (const path of before) {
    const b = E.parseBook(read(path));
    const withOne = check(b, "services-new");
    assert.equal(JSON.parse(E.serialize(withOne)).format, R.SERVICES);
    assert.deepEqual(reopen(withOne), withOne);
    const undo = E.update(withOne, (n) => {
      n.done = n.done.filter((k) => k !== "services-new");
    });
    assert.deepEqual(JSON.parse(E.serialize(undo)), JSON.parse(read(path)));
    const plan = save(b, "old", "2027-03-14");
    assert.equal(JSON.parse(E.serialize(plan)).format, R.SERVICES);
    assert.deepEqual(reopen(plan), plan);
    const key = E.utilityStop(plan, "old").bookingID;
    const removed = E.update(plan, (n) => E.forget(n, "bookings", key));
    assert.deepEqual(JSON.parse(E.serialize(removed)), JSON.parse(read(path)));
  }
  const b = check(save(E.parseBook(read(before.at(-1))), "old", "2027-03-14"), "services-new");
  const pass = "Example only for this utility handoff";
  const copy = await Locked.protect(b, pass, pass);
  assert.deepEqual(await Locked.unlock(Locked.inspect(copy), pass), b);
  assert.equal(b.shifts.length, 2);
});

test("a joint tick and an ordinary utility date never answer the new questions", () => {
  const b = E.quickStart(E.blank().profile).base;
  const n = check(
    E.update(b, (n) => {
      n.profile.pickupOn = "2027-03-14";
      n.bookings.push(
        E.make({
          kind: "utility",
          label: "Call later",
          startOn: "2027-03-13",
          endOn: "2027-03-15",
          supersedesId: null,
        }),
      );
    }),
    "utilities",
  );
  assert.ok(E.tasks(n).some((t) => t.key === "utilities" && t.done));
  const old = task(n, "old"),
    next = task(n, "new");
  assert.ok(!old.done && !next.done);
  assert.equal(old.day, "2027-02-28");
  assert.equal(next.day, null);
  assert.equal(E.utilityStop(n, "old").date, null);
  assert.equal(E.utilityStop(n, "new").date, null);
  assert.doesNotMatch(E.calendar(n), /Call later/);
  assert.doesNotMatch(sheet("book", n), /services_old|services_new/);
  assert.doesNotMatch(JSON.parse(E.serialize(n)).format, /7$/);
});

test("one home reopens when its date or city changes, unrelated notes and parking leave it alone", () => {
  const start = check(friday(), "services-old");
  const varied = E.update(start, (n) => {
    n.bookings.push(
      E.make({
        kind: "parking_destination",
        label: "Space",
        startOn: "2027-01-10",
        endOn: "2027-01-10",
        supersedesId: null,
      }),
    );
    n.journal.push(E.make({ kind: "note", detail: "Paper copy" }));
  });
  assert.ok(task(varied, "old").done && task(varied, "new").done);
  const moved = E.update(varied, (n) => {
    n.profile.deliveryOn = "2027-01-15";
  });
  assert.ok(task(moved, "old").done && !task(moved, "new").done);
  assert.equal(E.utilityStop(moved, "new").date, "2027-01-08");
  const back = E.update(moved, (n) => {
    n.profile.deliveryOn = "2027-01-10";
  });
  assert.ok(task(back, "old").done && !task(back, "new").done);
  const city = E.update(start, (n) => {
    n.profile.fromCity = "Bellevue";
  });
  assert.ok(!task(city, "old").done && task(city, "new").done);
  const address = apply(start, "profile", {
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Seattle",
    toState: "WA",
    pickup: start.profile.pickupOn,
    delivery: start.profile.deliveryOn,
    method: start.profile.method,
    differentSites: true,
  });
  assert.ok(!task(address, "old").done && !task(address, "new").done);
  const dateBack = save(save(start, "old", "2027-01-14"), "old", "2027-01-13");
  assert.ok(!task(dateBack, "old").done && task(dateBack, "new").done);
  const active = E.utilityStop(start, "old");
  const older = E.update(start, (n) => E.forget(n, "bookings", active.bookingID));
  assert.equal(E.utilityStop(older, "old").date, "2027-01-12");
  assert.ok(!task(older, "old").done && task(older, "new").done);
  assert.deepEqual(reopen(older), older);
});

test("decline a date from a stale sheet, wrong side, fake day or repeated save", () => {
  const b = friday(),
    review = E.reviewUtilityDay(b, "new", "2027-01-17");
  for (const day of ["", null, "2027-02-29", "2027-01-08", "2027-1-9", "1899-12-31", "2200-01-01"])
    assert.throws(() => E.reviewUtilityDay(b, "new", day));
  assert.throws(() => E.reviewUtilityDay(null, "new", "2027-01-09"));
  assert.throws(() => E.utilityStop(b, "other"));
  assert.throws(() => E.update(b, (n) => E.addUtilityDay(n, review, friday())));
  const after = E.update(b, (n) => E.addUtilityDay(n, review, b));
  assert.throws(() => E.update(after, (n) => E.addUtilityDay(n, review, b)));
  assert.throws(() => E.update(after, (n) => E.addUtilityDay(n, review, after)));
  assert.deepEqual(friday(), b);
});

test("no utility date or tick can be smuggled into a prior file or mislabeled as another service", () => {
  for (const change of [
    (f) => delete f.choices,
    (f) => delete f.shifts,
    (f) => (f.shifts = null),
    (f) => (f.shifts = ""),
    (f) => (f.format = R.SHIFTS),
    (f) => (f.provider = "contact"),
    (f) => (f.move.done = ["services-unknown"]),
    (f) => (f.move.done = ["services-new", "services-new"]),
    (f) => (f.move.bookings[2].supersedesId = null),
    (f) => (f.move.bookings[2].supersedesId = f.move.bookings[1].id),
    (f) => (f.move.bookings[2].endOn = "2027-01-18"),
    (f) => (f.move.bookings[0].kind = "services_both"),
    (f) => (f.move.bookings[0].label = "Untrusted callback"),
    (f) => (f.move.bookings[0].provider = "any"),
    (f) => {
      f.move.done = [];
      f.move.bookings = [];
    },
  ]) {
    const obj = JSON.parse(fixture);
    change(obj);
    assert.throws(() => E.parseBook(JSON.stringify(obj)), String(change));
  }
  assert.throws(() => E.parseBook(JSON.stringify(JSON.parse(fixture).move)));
});

test("an old day resurfacing after deletion cannot restore either green tick", () => {
  const b = friday(),
    old = E.utilityStop(b, "old"),
    atOnce = check(check(b, "services-old"), `booking-${old.bookingID}`);
  const warning = sheet("remove", atOnce, old.bookingID, "bookings");
  assert.match(warning, /Remove this utility date/);
  assert.match(warning, /No service will change/);
  assert.match(warning, /Jan 13, 2027/);
  const c = save(atOnce, "old", "2027-01-18");
  assert.deepEqual(c.done, ["services-new"]);
  const later = E.utilityStop(c, "old");
  const confirmed = check(check(c, "services-old"), `booking-${later.bookingID}`);
  const earlier = E.update(confirmed, (n) => E.forget(n, "bookings", later.bookingID));
  assert.deepEqual(E.utilityStop(earlier, "old"), old);
  assert.deepEqual(earlier.done, ["services-new"]);
  assert.deepEqual(reopen(earlier), earlier);
  const tampered = JSON.parse(E.serialize(confirmed));
  tampered.move.done.push(`booking-${old.bookingID}`);
  assert.throws(() => E.parseBook(JSON.stringify(tampered)));
  const pruned = E.update(confirmed, (n) => E.forget(n, "bookings", old.bookingID));
  assert.equal(E.utilityStop(pruned, "old").date, "2027-01-18");
  assert.deepEqual(pruned.done, ["services-new"]);
  assert.deepEqual(reopen(pruned), pruned);
  const within = apply(confirmed, "profile", {
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Seattle",
    toState: "WA",
    pickup: b.profile.pickupOn,
    delivery: b.profile.deliveryOn,
    method: b.profile.method,
    differentSites: true,
  });
  assert.deepEqual(within.done, []);
  const moved = E.update(confirmed, (n) => {
    n.profile.fromCity = "Burien";
  });
  assert.deepEqual(moved.done, ["services-new"]);
  const otherSite = E.update(confirmed, (n) => {
    n.profile.toCity = "Burien";
  });
  assert.deepEqual(otherSite.done, ["services-old", `booking-${later.bookingID}`]);
});
