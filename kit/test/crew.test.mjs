import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Crew from "../src/crew.mjs";

const { walls, durations, bills } = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/crew-time.json", import.meta.url)),
);
const jan = JSON.parse(
  readFileSync(new URL("../../schemas/fixtures/CrewShift/seattle.json", import.meta.url)),
);
const now = (minute) => new Date(1800000000000 + minute * 60000 + 59999);
const tap = (minute, kind) => Crew.stamp(kind, now(minute));
const later = (minute, kind, at = 500, source = "entered") =>
  Crew.stamp(kind, now(at), tap(minute, kind), source);
const mark = (log, value) => Crew.change(log, { type: "mark", mark: value });

test("strict dates, explicit repeated hours and real time across time zones", () => {
  assert.equal(walls.length, 119);
  for (const { local, zone, minute, offset } of walls) {
    if (minute === undefined) assert.throws(() => Crew.wall(local, zone), `${local} ${zone}`);
    else {
      const m = Crew.wall(local, zone);
      assert.deepEqual(m, { minute, offset });
      const reading = Crew.reading(m);
      assert.equal(reading.local, local);
      assert.deepEqual(Crew.wall(local, reading.offset), m);
    }
  }
  for (const [a, b, c, d] of [
    ["2027-03-14 01:55", "seattle", "2027-03-14 03:15", "seattle"],
    ["2027-11-07 01:55", "earlier", "2027-11-07 01:15", "later"],
    ["2028-02-29 23:55", "-08:00", "2028-03-01 01:15", "-07:00"],
  ]) {
    const at = new Date(1900000000000);
    const shift = Crew.start(Crew.stamp("work", at, Crew.wall(a, b)));
    const ended = mark(shift, Crew.stamp("end", at, Crew.wall(c, d)));
    assert.equal(Crew.review(ended).times.work, 20);
  }
});

test("exact duration fields (minutes, H:MM and explicit decimal hours)", () => {
  assert.equal(durations.length, 49);
  for (const { text, minutes } of durations) {
    if (minutes === undefined) assert.throws(() => Crew.duration(text), text);
    else assert.equal(Crew.duration(text), minutes, text);
  }
});

test("independent shifts, incomplete observations, extra travel, headcounts, exact cents and differences", () => {
  assert.equal(bills.length, 157);
  for (const row of bills) {
    const marks = [];
    let minute = 0;
    for (const [kind, n] of Object.entries(row.times))
      if (n > 0) {
        marks.push(tap(minute, kind));
        minute += n;
      }
    marks.push(tap(minute, row.complete ? "end" : "work"));
    const value = Crew.review({
      part: "whole_move",
      offerId: null,
      marks,
      retired: [],
      bill: row.bill,
    });
    assert.deepEqual(value.times, row.times);
    assert.equal(value.elapsed, minute);
    assert.deepEqual(value.time?.total ?? null, row.total, row.name);
    assert.deepEqual(value.time?.billed ?? null, row.minutes, row.name);
    assert.deepEqual(value.price?.cents ?? null, row.cents, row.name);
    assert.deepEqual(value.timeDiff, row.timeDiff, row.name);
    assert.deepEqual(value.priceDiff, row.priceDiff, row.name);
    if (!row.cents) assert.ok(value.questions.length > 0, row.name);
  }
});

test("January clock records, add the missed restart, correct the finish and remove it again", () => {
  let log = Crew.start(jan.marks[0]);
  for (const index of [1, 3, 2, 4, 5]) log = mark(log, jan.marks[index]);
  const old = jan.retired[0],
    replacement = jan.marks.at(-1);
  log = mark(log, old);
  log = Crew.change(log, { type: "details", part: "whole_move", offerId: null, bill: jan.bill });
  assert.equal(Crew.review(log).times.work, 151);
  const fixed = Crew.change(log, { type: "correct", old, mark: replacement });
  assert.deepEqual(fixed, jan);
  const value = Crew.review(fixed);
  assert.deepEqual(value.times, { work: 153, drive: 25, pause: 15, wait: 12, unseen: 0 });
  assert.equal(value.elapsed, 205);
  assert.equal(Crew.direction(value.timeDiff), "15–30 min above this comparison");
  assert.equal(Crew.direction(value.priceDiff, true), "$45.00–$90.00 above this comparison");
  assert.equal(Crew.reading(fixed.marks[2]).full, "2027-01-08 10:37 UTC-08:00");
  assert.throws(() => Crew.change(fixed, { type: "remove", old }), /changed/);
  const open = Crew.change(fixed, { type: "remove", old: replacement });
  assert.equal(Crew.finished(open), false);
  assert.deepEqual(open.retired, [old, replacement]);
  const review = Crew.review(open);
  assert.equal(review.elapsed, 159);
  for (const key of ["price", "time", "priceDiff", "timeDiff"]) assert.equal(review[key], null);
});

test("reject impossible times, stale edits, hidden inputs and unknown terms without modifying the log", () => {
  const start = Crew.start(tap(0, "work"));
  const frozen = structuredClone(start);
  for (const next of [
    tap(0, "drive"),
    tap(-5, "drive"),
    tap(1, "work"),
    tap(1440, "pause"),
    tap(1441, "end"),
  ]) {
    assert.throws(() => mark(start, next));
  }
  assert.deepEqual(start, frozen);
  assert.equal(Crew.review(mark(start, tap(1440, "end"))).times.work, 1440);
  assert.throws(() => Crew.start(tap(2, "pause")));
  assert.throws(() => Crew.start(later(0, "work", 3, "corrected")));
  assert.throws(() => Crew.change(start, { type: "remove", old: start.marks[0] }));
  assert.throws(() => mark(mark(start, tap(2, "end")), tap(3, "work")), /Finish/);
  assert.throws(() => later(3, "drive", 2));
  assert.throws(() => later(3, "drive", 4, "clock"));
  assert.throws(() => Crew.reading({ minute: Number.MAX_SAFE_INTEGER, offset: 0 }));
  assert.throws(() => Crew.reading({ minute: 30000000, offset: 6 }));
  for (const patch of [
    { offset: null },
    { offset: -750 },
    { activity: "profit" },
    { source: "manual" },
    { enteredAt: "" },
    { note: "hidden" },
  ]) {
    assert.throws(() => Crew.start({ ...start.marks[0], ...patch }));
  }
  for (const patch of [
    { unknown: 1 },
    { recording: "up", increment: 1 },
    { recording: "up", increment: 15, minimum: 61 },
    { increment: 15 },
    { recording: "minute", increment: 1 },
    { basis: "contract" },
    { workers: 5 },
    { basis: "worker", workers: 4, varies: true },
    { basis: "worker", workers: 101 },
    { basis: "worker", workers: 0 },
    { outside: 1441 },
    { minimum: -1 },
    { minimum: 10081 },
    { drive: "yes" },
    { wait: 1 },
    { chargedMinutes: 300.25 },
    { rate: { currency: "CAD", amountCents: 1 } },
    { chargedAmount: { currency: "USD", amountCents: 1.1 } },
  ]) {
    assert.throws(
      () => Crew.review({ ...jan, bill: { ...jan.bill, ...patch } }),
      JSON.stringify(patch),
    );
  }
});

test("leave room for a finish and cap correction history", () => {
  let log = Crew.start(tap(0, "work"));
  for (let i = 1; i <= 62; i++) log = mark(log, tap(i, i % 2 ? "wait" : "work"));
  assert.throws(() => mark(log, tap(63, "drive")));
  assert.equal(mark(log, tap(63, "end")).marks.length, 64);
  const edited = { ...log, retired: Array.from({ length: 64 }, (_, i) => tap(100 + i, "end")) };
  assert.throws(() => Crew.change(edited, { type: "remove", old: log.marks.at(-1) }));
});
