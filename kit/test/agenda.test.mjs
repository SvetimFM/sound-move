import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-agenda.mjs";
import * as A from "../src/agenda.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, reopen, show } from "./helpers.mjs";

const vectors = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/agenda.json", import.meta.url), "utf8"),
);
const today = "2027-01-06";
const base = (method = "rental", day = "2027-01-10") =>
  E.quickStart({
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Seattle",
    toState: "WA",
    method,
    pickupOn: day,
    deliveryOn: day,
  }).base;
const select = (b, when = null, window = null) =>
  E.update(b, (n) => {
    const row = E.make({
      kind: "estimate",
      baselineId: null,
      terms: {
        ...E.terms("Practice Broker"),
        role: "broker",
        written: true,
        cancellationOn: when,
        pickup: window,
      },
    });
    n.offers.push(row);
    n.selected = row.id;
  });
const toggle = (b, key) =>
  E.update(b, (n) => {
    n.done = n.done.includes(key) ? n.done.filter((k) => k !== key) : [...n.done, key];
  });
const keys = (items) => items.map((t) => t.key);
const top = (b, now = today) => keys(E.agenda(b, now).first);
const tasksOf = (list) => list.filter((t) => !t.ref);

test("the guide and iPhone use the same rules and answer the same 16 Seattle moves", () => {
  assert.equal(readFileSync(destination, "utf8"), source());
  assert.equal(vectors.length, 16);
  for (const v of vectors) {
    const b = reopen(v.done.reduce(toggle, base(v.method, v.pickup)));
    const a = E.agenda(b, v.today);
    assert.equal(a.caption, v.caption, v.today);
    assert.deepEqual(keys(a.first), v.first, v.today);
    assert.deepEqual(keys(a.done).sort(), [...v.done].sort());
    const order = keys(E.tasks(b));
    assert.deepEqual(keys([...A.display(a, true).flatMap((g) => g.rows), ...a.done]), order);
    assert.deepEqual(
      keys([...A.display(a, false).flatMap((g) => g.rows), ...a.done]).sort(),
      order.sort(),
    );
    assert.equal(b.stage, "planning");
  }
});

test("Kai has three immediate choices and all sixteen checks survive undo and date order", () => {
  const b = base();
  const list = E.tasks(b);
  const rows = E.calendarRows(b);
  const saved = E.serialize(b);
  const first = E.priority(b, today);
  assert.equal(first.task, "transport");
  assert.equal(first.section, "transport");
  assert.match(first.detail, /vehicle/);
  const a = E.agenda(b, today);
  assert.equal(a.total, 16);
  assert.deepEqual(keys(a.first), ["transport", "access", "curb-pickup"]);
  const earlier = list.filter((t) => t.day && t.day < today);
  assert.equal(earlier.length, 9);
  for (const t of earlier) {
    assert.equal(A.timing(t, today, E.when), "Start now");
    assert.match(A.timing(t, today, E.when, true), /^Suggested · Dec/);
  }
  const after = toggle(b, "transport");
  assert.deepEqual(top(after), ["access", "curb-pickup", "supplies"]);
  assert.deepEqual(top(reopen(toggle(after, "transport"))), keys(a.first));
  assert.deepEqual(E.tasks(b), list);
  assert.deepEqual(E.calendarRows(b), rows);
  assert.equal(E.serialize(b), saved);
  assert.ok(!keys(list).some((k) => k.includes("check-") || k === "compare"));
  const day = E.shiftDay(E.dayLocal(), 4);
  const now = base("rental", day);
  const page = show(now, "plan");
  const chronological = U.content(P.view(now, "plan", "pickup", false, null, true));
  for (const html of [page, chronological]) {
    assert.equal(html.match(/ data-task="/g).length, 16);
    for (const t of E.tasks(now)) {
      assert.equal(html.split(`id="task-${t.key}"`).length, 2);
      assert.ok(html.includes(`aria-describedby="when-${t.key}"`));
    }
    assert.match(html, /data-act="access"/);
    assert.match(html, /data-act="parking"/);
    assert.match(html, /Add an elevator date/);
    assert.doesNotMatch(html, /Overdue/);
  }
  assert.match(page, /Start with these/);
  assert.match(page, /Show in date order/);
  assert.match(chronological, /Show priorities first/);
  assert.ok(
    chronological.indexOf('data-task="supplies"') < chronological.indexOf('data-task="transport"'),
  );
  assert.ok(page.indexOf('data-task="transport"') < page.indexOf('data-task="supplies"'));
});

test("an offer window is tentative even with no other plan, including one already open", () => {
  for (const [left, right, caption] of [
    [-5, -1, null],
    [-1, 3, "Inside the pickup window"],
    [0, 7, "First possible pickup today"],
    [1, 2, "First possible pickup tomorrow"],
    [2, 4, "First possible pickup in 2 days"],
    [8, 9, null],
  ]) {
    const w = E.windowOf(E.shiftDay(today, left), E.shiftDay(today, right));
    const b = select(base("professional", null), null, w);
    const a = E.agenda(b, today);
    assert.equal(a.caption, caption);
    const row = a.dated.find((t) => t.key === "pickup");
    const date = A.timing(row, today, E.when);
    assert.ok(date.includes(E.when(w.earliestOn, w.latestOn)));
    if (left < 0) assert.ok(date.startsWith(right >= 0 ? "Window open" : "Check date"));
    assert.equal(b.stage, "planning");
    assert.equal(b.profile.pickupOn, null);
    assert.deepEqual(b.done, []);
  }
});

test("Jules gets a recorded cutoff and the carrier check stays independent of ticks", () => {
  for (const offset of [-1, 0, 1, 2, 6, 7, 8]) {
    const day = E.shiftDay(today, offset);
    const b = select(base("professional"), day);
    const next = E.priority(b, today);
    const chosen = b.selected;
    assert.equal(next.section, "movers");
    const key = `cancel-${chosen}`;
    if (offset >= 0 && offset <= 7) {
      assert.equal(next.task, key);
      assert.ok(next.detail.includes(E.dayName(day)));
      assert.match(next.detail, /agreement/);
    } else assert.equal(next.task, `check-${chosen}`);
    const [check, agreement, access] = top(b);
    assert.equal(check, `check-${chosen}`);
    assert.equal(agreement, `agreement-${chosen}`);
    assert.equal(access, "access");
    const reviewed = toggle(toggle(b, key), check);
    assert.equal(E.priority(reviewed, today).task, agreement);
    assert.equal(reviewed.checks.length, 0);
    assert.ok(E.priority(reviewed, today).flags.length);
    assert.ok(E.handoff(reviewed).gaps.some((v) => v.includes("taking custody")));
    assert.deepEqual(E.handoff(reviewed), E.handoff(b));
  }
});

test("replan after method, site, date and access changes and keep urgent issues separate", () => {
  let active = base();
  const prompt = (b) => E.priority(b, today);
  for (const [method, required] of [
    ["container", "plan-place"],
    ["self_move", "plan-driver"],
    ["rental", "plan-driver"],
    ["professional", "check-shortlist"],
  ]) {
    active = apply(active, "ways", {
      method,
      priority: "cost",
      packing: "household",
      canDrive: "",
      placement: "",
      vehicle: "",
      hiredLoading: "yes",
      firmDays: "",
      budget: "",
    });
    assert.ok(top(active).includes(required));
    assert.ok(E.tasks(active).some((t) => t.key === "plan-load"));
    assert.equal(
      E.tasks(active).some((t) => t.key === "compare"),
      method === "professional",
    );
  }
  active = select(active);
  active = apply(
    active,
    "entry",
    { kind: "extra_requested", amount: "2400", time: "2027-01-06T17:50" },
    "extra_requested",
  );
  const request = active.entries[0].id;
  assert.equal(prompt(active).request, request);
  assert.ok(!prompt(active).flags.some((f) => f.title.includes("2,400")));
  assert.equal(E.balance(active).paid, 0);
  const submitted = apply(
    active,
    "issue",
    { state: "submitted", remedy: "Explain in writing", amount: "" },
    request,
  );
  assert.equal(prompt(submitted).request, undefined);
  assert.ok(prompt(submitted).flags.some((f) => f.title.includes("2,400")));
  const open = apply(
    submitted,
    "issue",
    { state: "open", remedy: "Still waiting", amount: "" },
    request,
  );
  assert.equal(prompt(open).request, request);
  const pending = apply(active, "release", { kind: "late" });
  assert.equal(prompt(pending).section, "issues");
  assert.equal(prompt(pending).request, undefined);
  for (const stage of ["pickup", "transit", "delivery", "closed"]) {
    const b = E.update(active, (n) => {
      n.stage = stage;
    });
    assert.equal(prompt(b).section, stage === "closed" ? "items" : "truck");
    assert.ok(prompt(b).flags.length <= 3);
    assert.equal(E.agenda(b, today).active, false);
  }
  for (const day of [null, "2027-01-24", "2027-01-10"]) {
    const b = E.update(base(), (n) => {
      n.profile.pickupOn = day;
      n.profile.deliveryOn = day;
    });
    assert.equal(E.agenda(b, today).active, day === "2027-01-10");
  }
  const conflict = apply(base(), "book", {
    kind: "elevator_origin",
    label: "Practice Lift",
    startOn: today,
  });
  const a = E.agenda(conflict, today);
  assert.equal(a.caption, "Check the dates first");
  assert.equal(a.first.length, 0);
  assert.ok(prompt(conflict).flags.some((f) => f.section === "plan"));
  assert.equal(prompt(conflict).title, "Practice Lift");
  assert.deepEqual(conflict.done, []);
});

test("survey, follow-up, truck days and private labels are real records with links, never extra ticks", () => {
  const now = E.dayLocal(),
    day = (n) => E.shiftDay(now, n);
  let b = base("rental", day(4));
  b = apply(b, "lead", {
    name: "Practice Cypress",
    role: "carrier",
    origin: "referral",
    confirmed: true,
  });
  const lead = b.planning.leads[0].id;
  b = apply(b, "contact", { kind: "survey", surveyOn: now, followUpOn: day(1) }, lead);
  b = apply(b, "rental", {
    kind: "truck",
    vendor: "Practice Fir",
    startFirst: now,
    endFirst: day(5),
  });
  b = apply(b, "book", {
    kind: "reminder",
    label: "Practice Birch",
    startOn: day(-1),
    endOn: day(1),
  });
  b = apply(b, "book", { kind: "reminder", label: "Practice Cedar", startOn: day(-2) });
  b = reopen(b);
  const saved = E.serialize(b);
  const a = E.agenda(b, now);
  assert.equal(a.total, 18);
  const all = a.groups.flatMap((g) => g.rows);
  assert.equal(all.length, 22);
  assert.equal(tasksOf(all).length, 18);
  assert.equal(a.near.length, 4);
  assert.equal(E.priority(b, now).title, "Practice Birch");
  assert.equal(a.near[0].last, day(1));
  assert.deepEqual(
    a.near.slice(1).map((t) => t.safeTitle),
    ["Prepare for a survey", "Collect truck", "Follow up about moving services"],
  );
  assert.equal(a.groups.find((g) => g.key === "earlier").rows[0].title, "Practice Cedar");
  const page = show(b, "plan");
  const block = page.split('id="timeline"')[1].split("</section>")[0];
  assert.match(block, /Check date/);
  assert.match(block, /Window open/);
  assert.match(block, /Practice Cypress/);
  assert.match(block, /Practice Fir/);
  assert.equal(block.match(/ data-task="/g).length, 18);
  for (const r of all.filter((t) => t.ref)) {
    assert.ok(!block.includes(`data-task="${r.key}"`));
    assert.ok(block.includes(`id="task-${r.key}"`));
    assert.throws(() => toggle(b, r.key));
  }
  const hidden = /Practice (Cypress|Fir|Cedar|Birch)/;
  const page1 = U.content(P.paper(b, "plan"));
  const full = U.content(P.paper(b, "plan", { notes: true }));
  assert.doesNotMatch(page1, hidden);
  for (const label of ["Cypress", "Fir", "Cedar", "Birch"]) assert.ok(full.includes(label));
  assert.match(page1, /Start with these/);
  assert.match(page1, /Suggested · /);
  assert.match(page1, /Collect truck/);
  assert.match(page1, /Return truck/);
  assert.match(page1, /Prepare for a survey/);
  assert.doesNotMatch(E.calendar(b), hidden);
  assert.equal(E.serialize(b), saved);
  const moved = apply(b, "contact", { kind: "survey", surveyOn: day(3), replace: true }, lead);
  assert.ok(!E.agenda(moved, now).near.find((t) => t.ref === lead));
  assert.equal(E.agenda(moved, now).dated.filter((t) => t.ref === lead).length, 1);
  const paused = apply(moved, "contact", { kind: "declined", replace: true }, lead);
  assert.ok(!E.agenda(paused, now).dated.find((t) => t.ref === lead));
});

test("a nearby meeting works without a truck date, a closed checklist never restarts packing", () => {
  const blank = base("self_move", null);
  const meeting = apply(blank, "book", { kind: "reminder", label: "Get keys", startOn: today });
  assert.equal(E.agenda(blank, today).active, false);
  assert.equal(E.agenda(meeting, today).active, true);
  assert.equal(E.priority(meeting, today).title, "Get keys");
  assert.ok(!E.agenda(meeting, today).caption);
  assert.deepEqual(top(meeting), []);
  const actual = meeting.bookings[0];
  const changed = apply(
    meeting,
    "book",
    { label: "Get keys later", startOn: E.shiftDay(today, 4) },
    actual.id,
  );
  assert.equal(E.agenda(changed, today).active, false);
  assert.ok(!E.agenda(changed, today).dated.some((t) => t.title === "Get keys"));
  const empty = E.update(base(), (n) => {
    n.done = keys(E.tasks(n));
  });
  assert.equal(A.display(E.agenda(empty, today), false).length, 0);
  assert.equal(E.agenda(empty, today).done.length, 16);
  assert.equal(E.agenda(toggle(empty, "transport"), today).first[0].key, "transport");
  const home = E.update(empty, (n) => {
    n.stage = "closed";
  });
  assert.equal(E.agenda(home, today).active, false);
  assert.equal(E.priority(home, today).title, "Welcome home");
});

test("at every tick boundary through the whole week, both orders retain each active key and original civil day", () => {
  let tested = 0;
  for (const method of Object.keys(E.METHOD))
    for (let days = -1; days <= 8; days++) {
      const b = base(method, E.shiftDay(today, days));
      const all = E.tasks(b);
      const before = E.serialize(b);
      for (let cut = 0; cut <= all.length; cut++) {
        const ticked = E.update(b, (n) => {
          n.done = keys(all.slice(0, cut));
        });
        const a = E.agenda(ticked, today);
        const expected = E.tasks(ticked);
        assert.ok(a.first.length <= 3);
        assert.equal(new Set(a.first.map((t) => A.preparation(t.key).topic)).size, a.first.length);
        for (const mode of [false, true]) {
          const result = [...A.display(a, mode).flatMap((g) => g.rows), ...a.done];
          assert.equal(result.length, expected.length);
          const byKey = new Map(result.map((t) => [t.key, t]));
          assert.equal(byKey.size, expected.length);
          assert.deepEqual(
            expected.map((t) => byKey.get(t.key)),
            expected,
          );
        }
        tested++;
      }
      assert.equal(E.serialize(b), before);
    }
  assert.equal(tested, 700);
});

test("late notice is a prompt to check options and a changed location reopens the right stop", () => {
  const trip = base("rental", E.shiftDay(today, 1));
  const a = E.agenda(trip, today);
  const post = a.dated.find((t) => t.key === "post-pickup");
  assert.equal(A.timing(post, today, E.when), "Check notice now");
  assert.ok(keys(a.first).includes("essentials"));
  assert.equal(E.priority(trip, E.shiftDay(today, 1)).section, "truck");
  const both = toggle(toggle(trip, "post-pickup"), "post-delivery");
  const away = E.update(both, (n) => {
    n.profile.fromCity = "Kent";
  });
  assert.deepEqual(away.done, ["post-delivery"]);
  assert.ok(!keys(E.agenda(away, today).dated).includes("post-pickup"));
  const back = E.update(away, (n) => {
    n.profile.fromCity = "Seattle";
  });
  assert.ok(keys(E.agenda(back, today).dated).includes("post-pickup"));
  assert.deepEqual(back.done, ["post-delivery"]);
});

test("a one-day booking stays one day when moved earlier or later, and a range retains its end", () => {
  const label = "Practice lift";
  const start = apply(base(), "book", { kind: "elevator_origin", label, startOn: "2027-01-07" });
  const id = start.bookings[0].id;
  const editor = F.record("book", start, id);
  const markup = U.content(F.sheet(editor));
  assert.match(markup, /name="endOn" value=""/);
  assert.equal(E.conflicts(start).length, 1);
  for (const startOn of ["2027-01-10", "2027-01-05"]) {
    const b = apply(start, "book", { label, startOn }, id);
    const row = E.reservations(reopen(b))[0];
    assert.equal(row.startOn, startOn);
    assert.equal(row.endOn, startOn);
    assert.equal(b.bookings[0].startOn, "2027-01-07");
    if (startOn === "2027-01-10") {
      assert.equal(E.conflicts(b).length, 0);
      assert.deepEqual(top(b), ["transport", "access", "curb-pickup"]);
    }
    assert.throws(
      () => E.update(b, (n) => editor.apply(n, dataFor({ label, startOn }))),
      /reminder has changed/,
    );
  }
  const longer = apply(start, "book", { label, startOn: today, endOn: "2027-01-11" }, id);
  const next = E.reservations(longer)[0];
  const page = U.content(F.sheet(F.record("book", longer, next.id)));
  assert.match(page, /name="endOn" value="2027-01-11"/);
  assert.throws(
    () => apply(longer, "book", { label, startOn: "2027-01-12", endOn: "2027-01-11" }, next.id),
    /last day/,
  );
  assert.equal(E.reservations(longer)[0].id, next.id);
});

test("an access conflict two days away replaces the room starter, one day away links to the actual appointment", () => {
  const now = E.dayLocal();
  for (const offset of [0, 1, 2]) {
    const day = E.shiftDay(now, offset);
    const b = apply(base("rental", E.shiftDay(now, 4)), "book", {
      kind: "elevator_origin",
      label: "Cedar lift",
      startOn: day,
    });
    const conflict = E.conflicts(b)[0];
    const next = E.priority(b, now);
    const screen = show(b, "plan");
    const primary = screen.split('<section class="focus">')[1].split("</section>")[0];
    assert.doesNotMatch(screen, /Start with one room/);
    assert.equal(screen.split(conflict).length, 2);
    if (offset === 2) {
      assert.equal(next.title, "Check access and dates");
      assert.equal(next.detail, conflict);
      assert.ok(!next.flags.some((f) => f.detail === conflict));
      assert.match(primary, /data-act="reservations"/);
    } else {
      assert.equal(next.title, "Cedar lift");
      assert.ok(next.flags.some((f) => f.detail === conflict));
      assert.ok(primary.includes(`data-act="book" data-id="${b.bookings[0].id}"`));
    }
    assert.match(primary, /See timeline/);
    const groups = E.agenda(b, now).groups;
    assert.ok(groups.find((g) => g.key === "more").rows.every((t) => t.day <= E.shiftDay(now, 1)));
    assert.ok(groups.find((g) => g.key === "later").rows.every((t) => t.day > E.shiftDay(now, 1)));
  }
});
test("clear a native date, reopen the picker, fill from a suggestion and then delete the edited date", () => {
  const controls = { ".date-row": { hidden: false }, ".date-pick": { hidden: true } };
  const input = {
    type: "date",
    value: "2027-01-10",
    closest(name) {
      assert.equal(name, ".field");
      return { querySelector: (k) => controls[k] };
    },
  };
  const absent = U.content(U.date("day", "Day", null));
  assert.match(absent, /type="hidden" name="day" value=""/);
  assert.match(U.content(U.date("day", "Day", today)), /type="date" name="day" value="2027-01-06"/);
  assert.match(U.content(U.date("day", "Day", null, true)), /required.+type="date"/);
  U.setOptionalDate(input, null);
  assert.equal(input.type, "hidden");
  assert.equal(input.value, "");
  assert.equal(controls[".date-row"].hidden, true);
  assert.equal(controls[".date-pick"].hidden, false);
  const current = base().profile;
  assert.equal(F.dateProfile(dataFor({}), current).pickupOn, current.pickupOn);
  assert.equal(F.dateProfile(dataFor({ pickup: input.value }), current).pickupOn, null);
  U.setOptionalDate(input, null, true);
  assert.equal(input.type, "date");
  assert.equal(input.value, "");
  assert.equal(controls[".date-row"].hidden, false);
  assert.equal(controls[".date-pick"].hidden, true);
  U.setOptionalDate(input, today);
  assert.equal(input.type, "date");
  assert.equal(F.dateProfile(dataFor({ pickup: input.value }), current).pickupOn, today);
  U.setOptionalDate(input, null);
  assert.equal(input.type, "hidden");
  assert.equal(input.value, "");
});
