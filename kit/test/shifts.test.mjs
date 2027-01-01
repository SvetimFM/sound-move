import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Crew from "../src/crew.mjs";
import * as E from "../src/engine.mjs";
import * as R from "../src/records.mjs";
import { reopen } from "./helpers.mjs";
import { withLogs } from "./shifts.mjs";

const read = (name) => readFileSync(new URL(`../../schemas/${name}.json`, import.meta.url), "utf8");
const body = read("vectors/seattle-shifts");
const start = () => Crew.stamp("work", new Date("2027-01-08T17:05:08Z"));
test("adding then removing a log recovers every earlier Seattle wire shape", () => {
  for (const path of [
    "fixtures/SeattleBook/example",
    "vectors/seattle-portable",
    "vectors/seattle-planner",
    "vectors/seattle-choices",
    "vectors/seattle-release",
  ]) {
    const original = E.parseBook(read(path));
    const book = E.startCrew(original, start());
    const copy = reopen(book);
    assert.equal(JSON.parse(E.serialize(book)).format, R.SHIFTS);
    assert.deepEqual(copy, book);
    const forgotten = E.editCrew(copy, copy.shifts[0], { type: "erase" });
    assert.deepEqual(reopen(forgotten), original);
    assert.deepEqual(JSON.parse(E.serialize(forgotten)), JSON.parse(read(path)));
  }
  const first = E.startCrew(E.quickStart(E.blank().profile).base, start());
  assert.ok(!first.worksheets && !first.planning && !first.choices && !first.deliveryReports);
  assert.deepEqual(reopen(first), first);
});

test("handoff preserves one corrected shift, one open shift and the exact chosen offer", () => {
  assert.equal(withLogs(), body);
  const b = E.parseBook(body);
  const [completed, open] = b.shifts;
  assert.deepEqual(Crew.review(completed.shift).price?.cents, [54000, 58500]);
  assert.equal(completed.shift.retired[0].activity, "end");
  assert.ok(b.selected && completed.shift.offerId === b.selected);
  assert.ok(!open.shift.offerId && !Crew.finished(open.shift));
  const v5 = E.parseBook(read("vectors/seattle-release"));
  assert.deepEqual(E.balance(b), E.balance(v5));
  assert.deepEqual(b.deliveryReports, v5.deliveryReports);
  assert.deepEqual(b.conditions, v5.conditions);
  const at = new Date("2028-02-29T14:30:11-08:00");
  const next = E.editCrew(b, open, { type: "mark", mark: Crew.stamp("end", at) }, at);
  assert.equal(Crew.review(next.shifts[1].shift).times.work, 75);
  assert.throws(() => E.editCrew(next, open, { type: "erase" }), /changed/);
  const short = E.editCrew(next, completed, { type: "erase" });
  assert.deepEqual(short.shifts, [next.shifts[1]]);
  assert.deepEqual(b.shifts, E.parseBook(body).shifts);
  const removed = E.update(b, (n) => E.forget(n, "offers", b.selected));
  for (const [i, row] of removed.shifts.entries()) {
    assert.deepEqual(row.shift, { ...b.shifts[i].shift, offerId: null });
  }
  assert.deepEqual(reopen(removed), removed);
  const minimal = E.parseBook(read("fixtures/SeattleShiftFile/seattle"));
  assert.ok(
    minimal.deliveryReports && !minimal.worksheets && !minimal.planning && !minimal.choices,
  );
  assert.deepEqual(reopen(minimal), minimal);
});

test("strict graph and transition validation before any file can be opened", () => {
  for (const change of [
    (s) => delete s.shifts,
    (s) => (s.shifts = []),
    (s) => (s.format = R.RELEASE),
    (s) => (s.format = "homer.seattle/7"),
    (s) => delete s.deliveryReports,
    (s) => (s.deliveryReports.reports = []),
    (s) => (s.shifts[0].id = s.deliveryReports.reports[0].id),
    (s) => (s.shifts[0].id = s.shifts[1].id),
    (s) => (s.shifts[0].shift.offerId = s.shifts[1].id),
    (s) => delete s.shifts[0].shift.offerId,
    (s) => s.shifts[0].shift.marks.reverse(),
    (s) => s.shifts[0].shift.marks[2].offset--,
    (s) => (s.shifts[0].shift.retired[0].enteredAt = "2028-02-30T22:10:30.000Z"),
    (s) => (s.shifts[0].shift.marks[0].enteredAt = "2028-02-29T21:10:12.000Z"),
    (s) => (s.shifts[0].shift.retired = []),
    (s) => (s.shifts[0].shift.retired[0].minute = 1),
    (s) => (s.shifts[0].shift.bill.varies = true),
    (s) => (s.shifts[0].shift.bill.increment = 15),
    (s) => (s.shifts[0].shift.bill.chargedMinutes = 210.25),
    (s) => (s.shifts[0].shift.bill.chargedAmount.currency = "EUR"),
    (s) => (s.shifts[0].shift.marks[2].note = "some private text"),
    (s) => (s.shifts[0].shift.bill.workers = 2),
    (s) => (s.shifts[0].shift.part = ["delivery"]),
    (s) => (s.shifts[0].shift.marks[2].source = ["entered"]),
    (s) => (s.shifts[0].shift.bill.wait = "__proto__"),
    (s) => (s.shifts[0].shift.bill.drive = null),
    (s) => s.shifts[0].shift.marks[0].minute++,
    (s) => (s.shifts[0].shift.marks[1].activity = "end"),
    (s) => (s.shifts[0].shift.retired = Array(65).fill(s.shifts[0].shift.retired[0])),
    (s) =>
      (s.shifts = Array.from({ length: 31 }, () => ({ ...s.shifts[1], id: crypto.randomUUID() }))),
    (s) => (s.worksheets = null),
    (s) => (s.planning = null),
    (s) => (s.shifts[0].occurredAt = ""),
  ]) {
    const record = JSON.parse(body);
    change(record);
    assert.throws(() => E.parseBook(JSON.stringify(record)), String(change));
  }
  const before = E.parseBook(body);
  const bad = body.replace('"retired":', '"retired": [], "retired":');
  assert.throws(() => E.parseBook(bad));
  assert.deepEqual(E.parseBook(body), before);
});
