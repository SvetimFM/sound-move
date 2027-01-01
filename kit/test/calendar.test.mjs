import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Cal from "../src/calendar.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as T from "../src/transport.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, guide, reopen, sheet } from "./helpers.mjs";

const civil = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/calendar-ranges.json", import.meta.url), "utf8"),
);
const first = "2027-03-13",
  last = "2027-03-15",
  today = "2027-03-14",
  delivery = "2027-03-16",
  end = "2027-03-19";
const at = (date) => new Date(`${date}T00:05:09`);
const markup = (book, day = today) => U.content(F.sheet(Cal.panel(book, day)));
function windowOffer(start = first, finish = last, arrive = delivery, through = end) {
  const b = E.example();
  b.profile.pickupOn = null;
  b.profile.deliveryOn = null;
  const t = E.chosen(b).terms;
  t.pickup = E.windowOf(start, finish);
  t.delivery = E.windowOf(arrive, through);
  t.cancellationOn = null;
  b.bookings = [];
  b.done = [];
  return E.validate(b);
}
function fileRows(ics) {
  assert.ok(ics.endsWith("END:VCALENDAR\r\n"));
  const ids = new Set();
  return ics
    .split("BEGIN:VEVENT\r\n")
    .slice(1)
    .map((block) => {
      const lines = block.split("END:VEVENT\r\n")[0].trimEnd().split("\r\n");
      const fields = Object.fromEntries(
        lines.map((l) => [l.slice(0, l.indexOf(":")), l.slice(l.indexOf(":") + 1)]),
      );
      assert.equal(lines.length, 7);
      assert.equal(fields.CLASS, "PRIVATE");
      assert.equal(fields.TRANSP, "TRANSPARENT");
      assert.match(fields.UID, /^[0-9a-f-]{36}@homer\.invalid$/);
      assert.ok(!ids.has(fields.UID));
      ids.add(fields.UID);
      assert.match(fields.DTSTAMP, /^\d{8}T\d{6}Z$/);
      const day = fields["DTSTART;VALUE=DATE"],
        until = fields["DTEND;VALUE=DATE"];
      assert.ok(day < until);
      return { day, until, title: fields.SUMMARY };
    });
}
const compact = (day) => day.replaceAll("-", "");
function matchReview(b, day = today, all = false, review = new E.CalendarReview(b, day)) {
  const bytes = review.export(b, all, at(day));
  const entries = fileRows(bytes);
  const expected = [...review.plan.upcoming, ...(all ? review.plan.earlier : [])];
  assert.equal(review.count(all), entries.length);
  assert.deepEqual(
    entries,
    expected.map((row) => ({
      day: compact(row.day),
      until: compact(E.shiftDay(row.last, 1)),
      title: row.title,
    })),
  );
  assert.ok(
    !/(?<!\r)\n|\r(?!\n)|ATTENDEE:|METHOD:|ORGANIZER:|LOCATION:|TRIGGER:|VALARM|RRULE:|TZID|DESCRIPTION:|^URL:/m.test(
      bytes,
    ),
  );
  for (const l of bytes.split("\r\n")) assert.ok(Buffer.byteLength(l) <= 75, l);
  return entries;
}

test("the same fourteen civil boundaries govern both clients, from an active pickup to the end of 2199", () => {
  assert.equal(civil.length, 14);
  for (const c of civil) {
    const b = windowOffer(c.first, c.last, null, null);
    const before = E.serialize(b);
    const review = new E.CalendarReview(b, c.today);
    const pickup = (x) => x.title === "Check load at pickup";
    const shown = review.plan.upcoming.find(pickup);
    assert.equal(!!shown, c.visible, c.first);
    assert.deepEqual(shown ?? review.plan.earlier.find(pickup), {
      title: "Check load at pickup",
      day: c.first,
      last: c.last,
    });
    assert.equal(review.plan.undated, E.tasks(b).filter((t) => !t.done && !t.day).length);
    const all = matchReview(b, c.today, true, review);
    assert.deepEqual(all.find(pickup), {
      day: compact(c.first),
      until: c.dtend,
      title: "Check load at pickup",
    });
    if (review.count())
      assert.equal(matchReview(b, c.today, false, review).some(pickup), c.visible);
    else assert.throws(() => review.export(b, false, at(c.today)), /date/);
    const html = markup(b, c.today);
    assert.equal(html.includes(E.when(c.first, c.last)), c.visible);
    assert.equal(E.serialize(b), before);
  }
});

test("one explicit day replaces only the corresponding end of the offer and can be cleared", () => {
  const b = windowOffer();
  const expected = [
    { day: first, last, title: "Check load at pickup" },
    { day: delivery, last: end, title: "Check delivery" },
    { day: end, last: end, title: "Check receipts" },
  ];
  assert.deepEqual(new E.CalendarReview(b, today).plan.upcoming, expected);
  const review = (day) =>
    new E.CalendarReview(
      E.update(b, (n) => {
        n.profile.pickupOn = day;
      }),
      today,
    ).plan;
  for (const day of [today, last, delivery]) {
    const r = review(day);
    assert.equal(r.conflicts, day === delivery);
    assert.deepEqual(
      r.upcoming.find((t) => t.title.endsWith("at pickup")),
      { day, last: day, title: "Check load at pickup" },
    );
    assert.ok(
      r.upcoming.some((t) => t.title === "Check delivery" && t.day === delivery && t.last === end),
    );
  }
  const early = E.update(b, (n) => {
    n.profile.pickupOn = "2027-03-01";
  });
  assert.match(markup(early), /Some dates conflict/);
  const restored = E.update(early, (n) => {
    n.profile.pickupOn = null;
  });
  assert.deepEqual(new E.CalendarReview(restored, today).plan.upcoming, expected);
  const arrival = E.update(restored, (n) => {
    n.profile.deliveryOn = end;
  });
  assert.deepEqual(
    new E.CalendarReview(arrival, today).plan.upcoming.filter((t) => t.last !== t.day),
    expected.slice(0, 1),
  );
  const done = E.update(early, (n) => {
    n.done.push("pickup");
  });
  assert.ok(!matchReview(done, today, true).some((t) => t.title === "Check load at pickup"));
  assert.equal(E.chosen(done).terms.pickup.latestOn, last);
});
test("only the current version of a lift, parking, truck, storage or labor booking appears", () => {
  const secret = "Fictional mover";
  for (const [kind, titles] of Object.entries(T.serviceNames)) {
    const old = { vendor: secret, kind, startFirst: "2027-03-12", endFirst: "2027-03-13" };
    let b = apply(E.blank(), "rental", old);
    const previous = T.current(b)[0].id;
    b = apply(
      b,
      "rental",
      {
        ...old,
        startFirst: first,
        startLast: last,
        endFirst: delivery,
        endLast: end,
        equipment: "Large dolly",
        total: "235.16",
        fromCity: "Bellevue",
        toCity: "Renton",
      },
      previous,
    );
    for (const type of [
      "elevator_origin",
      "elevator_destination",
      "parking_origin",
      "parking_destination",
    ]) {
      b = apply(b, "book", { kind: type, label: "Fictional suite", startOn: "2027-03-12" });
      b = apply(
        b,
        "book",
        {
          label: "Apt 6C\nATTENDEE:visitor@example.invalid, 555-0101",
          startOn: first,
          endOn: delivery,
        },
        b.bookings.at(-1).id,
      );
    }
    const next = reopen(b);
    const before = E.serialize(next);
    const rows = matchReview(next, today, true);
    assert.equal(rows.length, 6);
    assert.deepEqual(
      rows.find((t) => t.title === titles[0]),
      { day: "20270313", until: "20270316", title: titles[0] },
    );
    assert.deepEqual(
      rows.find((t) => t.title === titles[1]),
      { day: "20270316", until: "20270320", title: titles[1] },
    );
    assert.equal(rows.filter((t) => t.until === "20270317").length, 4);
    const review = new E.CalendarReview(next, today);
    assert.equal(review.count(), 6);
    for (const text of [
      markup(next),
      review.export(next, false, at(today)),
      JSON.stringify(review),
    ]) {
      assert.doesNotMatch(
        text,
        /Apt 6C|Fictional|Large dolly|235\.16|Renton|Bellevue|ATTENDEE|visitor|555-0101/,
      );
      for (const row of [...next.bookings, ...T.all(next)]) assert.ok(!text.includes(row.id));
    }
    assert.equal(E.serialize(next), before);
  }
});

test("a one-day booking or offer stays editable in one field. Reviewed ranges keep their ends", () => {
  const exact = { kind: "truck", vendor: "Example", startFirst: first, endFirst: delivery };
  let b = apply(E.blank(), "rental", exact);
  const old = T.current(b)[0].id;
  const form = sheet("rental", b, old);
  for (const key of ["startLast", "endLast"])
    assert.ok(form.includes(`type="hidden" name="${key}" value=""`));
  b = apply(b, "rental", { ...exact, startFirst: today, endLast: end }, old);
  const now = sheet("rental", b, T.current(b)[0].id);
  assert.ok(now.includes(`type="date" name="endLast" value="${end}"`));
  assert.deepEqual(matchReview(b)[0], {
    day: "20270314",
    until: "20270315",
    title: "Collect truck",
  });
  for (const [begin, finish] of [
    [first, first],
    [first, last],
  ]) {
    const quote = windowOffer(begin, finish);
    const html = sheet("offer", quote, quote.selected);
    assert.ok(html.includes(`name="pickup2" value="${finish === begin ? "" : finish}"`));
    assert.ok(html.includes(`name="delivery2" value="${end}"`));
  }
});
test("a closed home can have only care due and an undated shortlist only a survey", () => {
  let b = guide();
  b = apply(b, "placement", { room: "Corner by the window", careOn: "2028-02-29" }, b.items[1].id);
  b = reopen(apply(b, "stage", { stage: "closed" }));
  const rows = matchReview(b, "2028-02-29");
  assert.deepEqual(rows, [{ day: "20280229", until: "20280301", title: "Home care reminder" }]);
  assert.doesNotMatch(markup(b, "2028-02-29"), /Oak table|Corner by the window/);
  let c = apply(E.blank(), "lead", {
    name: "Fictional Surveyor",
    role: "carrier",
    origin: "referral",
    confirmed: true,
  });
  const lead = c.planning.leads[0].id;
  c = apply(c, "contact", { kind: "survey", surveyOn: today, followUpOn: last }, lead);
  assert.deepEqual(matchReview(c), [
    { title: "Prepare for a survey", day: "20270314", until: "20270315" },
    { title: "Follow up about moving services", day: "20270315", until: "20270316" },
  ]);
  assert.doesNotMatch(markup(c), /Fictional Surveyor/);
  c = apply(c, "contact", { kind: "survey", surveyOn: first, replace: true }, lead);
  assert.equal(new E.CalendarReview(c, today).count(), 0);
  assert.equal(matchReview(c, today, true).length, 1);
});
test("empty, undated, earlier-only and completed are distinct and can’t produce empty calendars", () => {
  const no = E.blank();
  const empty = new E.CalendarReview(no, today);
  assert.ok(empty.plan.undated > 0);
  assert.equal(empty.count(true), 0);
  assert.match(markup(no), /No unfinished checks with dates/);
  assert.doesNotMatch(markup(no), /Download calendar|Include earlier dates/);
  assert.throws(() => empty.export(no, true, at(today)), /date/);
  const b = apply(no, "book", { kind: "reminder", label: "Test only", startOn: first });
  const previous = markup(b);
  assert.match(previous, /Include earlier dates \(1\)/);
  assert.match(previous, /No upcoming dates/);
  assert.match(previous, /type="submit" disabled>Download calendar/);
  const review = new E.CalendarReview(b, today);
  assert.equal(review.count(), 0);
  assert.equal(review.count(true), 1);
  assert.throws(() => review.export(b, false, at(today)), /date/);
  const complete = E.update(b, (n) => {
    n.done.push(`booking-${b.bookings[0].id}`);
  });
  assert.ok(!new E.CalendarReview(complete, today).count(true));
  assert.doesNotMatch(markup(complete), /Download calendar/);
});
test("the reviewed move and local day must still match, including a tab that crosses midnight", () => {
  const b = windowOffer();
  const before = E.serialize(b);
  const { calendar: state } = Cal.panel(b, today);
  const { review } = state;
  const on = dataFor({ earlier: true }),
    off = dataFor({});
  assert.throws(() => Cal.file(b, state, on, at(today)), /earlier/);
  assert.throws(() => Cal.file(reopen(b), state, off, at(today)), /changed/);
  assert.throws(() => Cal.file(b, state, off, at(last)), /changed/);
  assert.throws(() => {
    review.plan.upcoming[0].title = "Overwritten";
  }, TypeError);
  assert.throws(() => {
    review.plan.earlier.shift();
  }, TypeError);
  const text = Cal.file(b, state, off, at(today));
  assert.equal(fileRows(text).length, review.count());
  assert.ok(
    text.includes(`DTSTAMP:${at(today).toISOString().replaceAll(/[-:]/g, "").replace(".000", "")}`),
  );
  assert.equal(E.serialize(b), before);
  b.profile.pickupOn = today;
  assert.throws(() => Cal.file(b, state, off, at(today)), /changed/);
});

test("post-delivery reminders follow the last possible day. A known date takes precedence", () => {
  const b = windowOffer();
  const dates = (n) => Object.fromEntries(E.tasks(n).map((t) => [t.key, t.day]));
  assert.equal(dates(b).receipts, end);
  for (const date of [null, delivery]) {
    let n = E.update(b, (copy) => {
      copy.profile.deliveryOn = date;
    });
    const stop = date ?? end;
    assert.equal(dates(n).receipts, stop);
    n = apply(n, "stage", { stage: "closed" });
    const atHome = dates(n);
    assert.equal(atHome.unpack, E.shiftDay(stop, 2));
    assert.equal(atHome.warranties, E.shiftDay(stop, 7));
    assert.ok(!matchReview(n, today, true).some((e) => e.title === "Check delivery"));
  }
});
test("four same-route street reminders distinguish timing, drop-off and pickup without a location", () => {
  const b = windowOffer();
  b.profile.fromCity = b.profile.toCity = "Seattle";
  b.profile.fromState = b.profile.toState = "WA";
  b.profile.pickupOn = today;
  b.profile.deliveryOn = today;
  const html = markup(b);
  assert.match(html, /class="sheet-body" role="region" tabindex="0" aria-labelledby="sheet-title"/);
  for (const method of ["rental", "container"]) {
    const n = E.blank();
    n.profile = { ...b.profile, method };
    const file = matchReview(E.validate(n), today, true);
    const street = file.filter((t) =>
      /sign timing|curb space|container notice|container permit/i.test(t.title),
    );
    assert.equal(street.length, 4);
    for (const side of ["pickup", "delivery"]) {
      const one = street.filter((e) => e.title.endsWith(`at ${side}`));
      assert.equal(one.length, 2);
      assert.notEqual(one[0].day, one[1].day);
    }
    assert.equal(new Set(street.map((e) => e.title)).size, 4);
    assert.ok(!JSON.stringify(street).includes("Seattle"));
  }
});
