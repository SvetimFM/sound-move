import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Clock from "../src/clockbook.mjs";
import * as Crew from "../src/crew.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { dataFor, show } from "./helpers.mjs";

const file = () =>
  E.parseBytes(readFileSync(new URL("../../schemas/vectors/seattle-shifts.json", import.meta.url)));
const view = (panel) => U.content(F.sheet(panel));
const now = new Date("2028-02-29T21:15:11.989Z");
const fd = (values) => dataFor(values);
test("cold start without a route leaves a single mark, persists through navigation and rejects same minute", () => {
  const setup = E.quickStart({
    ...E.blank().profile,
    fromCity: "742 Evergreen Road",
    fromState: "WA",
    toState: "WA",
  });
  const { panel } = Clock.step(null, null, "start", "", null, now, setup);
  assert.match(view(panel), /needs review/);
  assert.doesNotMatch(view(panel), /Evergreen/);
  const session = Clock.step(null, panel, "work", "", fd({ part: "pickup" }), now);
  const book = session.next;
  assert.equal(book.shifts.length, 1);
  assert.equal(book.shifts[0].shift.marks[0].source, "clock");
  assert.equal(book.shifts[0].shift.part, "pickup");
  const body = view(session.panel);
  assert.match(body, /Working/);
  assert.doesNotMatch(body, /data-extra="work"/);
  for (const tab of Object.keys(U.TABS)) assert.match(show(book, tab), /Continue crew log/);
  assert.throws(
    () => Clock.step(book, session.panel, "mark", "end", fd({}), now),
    /already a mark/,
  );
  assert.ok(!Crew.finished(book.shifts[0].shift));
  const stop = Clock.step(book, session.panel, "mark", "end", fd({}), new Date(+now + 61000));
  assert.equal(Crew.review(stop.next.shifts[0].shift).times.work, 1);
  assert.throws(() => Clock.step(stop.next, session.panel, "mark", "pause", null, now), /latest/);
  assert.doesNotMatch(show(stop.next, "truck"), /Continue crew log/);
  assert.equal(
    stop.next.journal.length + stop.next.entries.length + stop.next.conditions.length,
    0,
  );
});

test("typed start retains stage, repeated time choice and prior values without guessing", () => {
  const setup = E.quickStart(E.blank().profile);
  const start = Clock.start(setup, true);
  const { panel } = Clock.step(null, start, "earlier", "", fd({ part: "unpacking" }), now);
  const opening = { day: "2027-11-07", time: "01:55", activity: "drive", zone: "seattle" };
  assert.throws(() => Clock.step(null, panel, "save", "", fd(opening), now), /twice/);
  const first = Clock.step(null, panel, "save", "", fd({ ...opening, zone: "earlier" }), now);
  const log = first.next.shifts[0].shift;
  assert.equal(log.part, "unpacking");
  assert.equal(log.marks[0].offset, -420);
  assert.equal(log.marks[0].source, "entered");
  assert.equal(log.marks[0].activity, "drive");
  const missed = Clock.editor(first.next.shifts[0]);
  const second = Clock.step(
    first.next,
    missed,
    "save",
    "",
    fd({ ...opening, zone: "later", time: "01:10", activity: "work" }),
    now,
  );
  assert.match(view(second.panel), /15 min driving/);
  assert.equal(second.next.shifts[0].shift.marks[1].offset, -480);
});
test("work resumes after an accidental break only by explicit review of both marks", () => {
  const book = file(),
    row = book.shifts[0],
    log = row.shift;
  const [start, pause, restart, drive] = log.marks;
  const { panel } = Clock.step(book, Clock.details(book, row), "omit", "1", null, now);
  assert.equal(panel.restart, restart);
  const prompt = view(panel);
  assert.match(prompt, /Exclude both marks/);
  assert.match(prompt, /15 min between them as Working/);
  assert.match(prompt, /10:22/);
  assert.match(prompt, /10:37/);
  assert.throws(() => Crew.change(log, { type: "remove", old: pause }), /already in progress/);
  assert.throws(() => Crew.change(log, { type: "join", old: pause, restart: drive }), /changed/);
  assert.equal(Crew.restartAfterExcluding(log, start), null);
  assert.equal(Crew.restartAfterExcluding(log, restart), null);
  const result = Clock.step(book, panel, "save", "", fd({}), now);
  const revised = E.byId(result.next.shifts, row.id).shift;
  assert.equal(Crew.review(log).times.work, 153);
  assert.equal(Crew.review(revised).times.work, 168);
  assert.deepEqual(revised.retired.slice(-2), [pause, restart]);
  assert.throws(() => Clock.step(result.next, panel, "save", "", fd({}), now), /latest/);
});
test("message selection never includes private times, edits, identifiers, personal names or a second log", () => {
  const book = file();
  const row = book.shifts[0];
  const log = Crew.review(row.shift);
  for (const observed of [true, false])
    for (const billed of [true, false])
      for (const comparison of [true, false]) {
        const message = Clock.requestText(log, { observed, billed, comparison });
        assert.equal(E.shareText(message), message);
        assert.equal(message.includes("153 min"), observed);
        assert.equal(message.includes("$630.00"), billed);
        assert.equal(message.includes("210 min"), billed);
        assert.equal(message.includes("$540.00"), comparison);
        assert.equal(message.includes("$180.00"), comparison);
        assert.equal(message.includes("I get 180–195 min."), comparison);
        assert.doesNotMatch(message, /billed min/);
        assert.doesNotMatch(
          message,
          /09:05|12:28|2028|Tacoma|Earlier|unpacking|13:15|Example|[0-9a-f]{8}-/,
        );
      }
  assert.doesNotMatch(Clock.requestText(log), /\d/);
  const printout = U.content(Clock.paper(row));
  assert.match(printout, /Earlier 1/);
  assert.match(printout, /Corrected/);
  assert.match(printout, /12:28/);
  assert.match(printout, /12:30/);
  assert.doesNotMatch(
    printout,
    /13:15|Tacoma|Example|El supervisor|Café|7,250.01|data-act|<button/,
  );
  for (const key of ["truck", "money", "plan", "movers", "costs"]) {
    const unrelated = U.content(P.paper(book, key));
    assert.doesNotMatch(unrelated, /12:28|09:05|205 min|630\.00/);
  }
});
test("a partial bill cannot silently charge a minimum or use a rate for the wrong crew", () => {
  const book = file();
  const row = book.shifts[0];
  const panel = Clock.terms(book, row);
  const patch = {
    part: "delivery",
    offerId: book.selected,
    recording: "minute",
    outside: 0,
    basis: "worker",
    workers: 2,
    drive: "exclude",
    wait: "exclude",
    rate: "35.50",
    chargedMinutes: "3.5 h",
    chargedAmount: "200",
  };
  const read = (values) =>
    Crew.review(Clock.step(book, panel, "save", "", fd(values), now).next.shifts[0].shift);
  const missing = read(patch);
  assert.ok(!missing.time && !missing.price);
  const complete = read({ ...patch, minimum: 0 });
  assert.deepEqual(complete.price.cents, [18105, 18105]);
  assert.deepEqual(complete.timeDiff.delta, [57, 57]);
  assert.deepEqual(complete.priceDiff.delta, [1895, 1895]);
  const change = read({ ...patch, minimum: 0, workers: null, varies: true });
  assert.equal(change.price, null);
  assert.deepEqual(change.time.billed, [153, 153]);
  for (const values of [
    { workers: "3.5" },
    { basis: "crew" },
    { rate: "9.021" },
    { increment: "1" },
    { chargedMinutes: "3.5" },
    { chargedMinutes: "2:75" },
    { workers: "4e0" },
  ]) {
    assert.throws(() => read({ ...patch, ...values }));
  }
  assert.equal(book.shifts[0].shift.bill.chargedAmount.amountCents, 63000);
  assert.match(view(Clock.request(row)), /Include in this request/);
});
