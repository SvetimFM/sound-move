import { strict as assert } from "node:assert";
import { test } from "node:test";
import * as e from "../src/engine.mjs";

const plan = () => e.example("2026-12-26");
const usd = e.amount;
const clock = new Date("2026-12-26T12:00:00Z");
const record = (data, offset = 0) => e.make(data, new Date(+clock + offset * 86400000));
const cash = (offerId, amount, kind = "payment") =>
  record({ offerId, kind, amount: usd(amount), reason: "Example note" });
const check = (o, subject = "company", offset = 0) =>
  record(
    {
      offerId: o.id,
      source: "wa_utc",
      subject,
      result: "matched",
      registeredName: subject === "company" ? o.terms.vendor : o.terms.carrier,
      registration: subject === "company" ? o.terms.identifier : "HG00070",
    },
    offset,
  );

test("prices preserve zero, cents and unknown independently", () => {
  assert.deepEqual(e.readUSD(""), null);
  for (const [s, c] of [
    ["0", 0],
    ["$2,400", 240000],
    ["$1,234.5", 123450],
    ["1.09", 109],
    ["9999999.99", 999999999],
  ]) {
    assert.deepEqual(e.readUSD(s), usd(c));
    assert.deepEqual(e.readUSD(e.priceText(usd(c))), usd(c));
  }
  for (const s of [
    "$",
    "-.01",
    "0.0001",
    "-50",
    "1,00.30",
    "1,,000.00",
    "1e5",
    "9,999,999.999",
    "12,000,000",
    "Infinity",
    "NaN",
    "3-4",
  ])
    assert.throws(() => e.readUSD(s));
  assert.throws(() => e.readUSD("0", true));
  assert.throws(() => e.readUSD("", true));
});

test("routes stay open outside supported jurisdictions and city links follow endpoints", () => {
  const b = plan();
  assert.equal(e.route(b.profile).source, "wa_utc");
  assert.ok(e.tasks(b).find((x) => x.key === "post-pickup"));
  assert.ok(!e.tasks(b).find((x) => x.key === "post-delivery"));
  b.profile.toState = "IL";
  assert.equal(e.route(b.profile).source, "fmcsa");
  b.profile.fromState = "IL";
  assert.equal(e.route(b.profile).source, "other");
  b.profile.toState = "";
  assert.equal(e.route(b.profile).search, undefined);
  b.profile.fromState = "WA";
  b.profile.fromCity = "sEaTtLe";
  b.profile.method = "container";
  b.selected = null;
  assert.ok(e.tasks(b).find((x) => x.key === "container-pickup"));
  assert.ok(!e.tasks(b).some((x) => x.link === "curb" || x.section === "movers"));
  b.profile.method = "self_move";
  assert.ok(!e.tasks(e.validate(b)).some((x) => x.section === "movers"));
});

test("name and number checks are role, date, source and revision specific", () => {
  const b = plan(),
    o = b.offers[0];
  o.terms.role = "broker";
  o.terms.identifier = "HG00024";
  o.terms.carrier = "Actual carrier";
  const company = check(o);
  b.checks.push(company);
  assert.ok(e.authority(e.validate(b), o, "company", clock).current);
  assert.equal(e.authority(b, o, "carrier", clock).current, false);
  assert.ok(e.offerReview(b, o, clock).questions.includes("actual carrier"));
  e.addCheck(
    b,
    check(o, "carrier"),
    { authority: "unclear", phone: "unknown", callback: "unanswered" },
    false,
    "HG-00070",
  );
  assert.ok(e.authority(e.validate(b), o, "carrier", clock).current);
  assert.ok(!e.authority(b, o, "carrier", new Date(+clock + 31 * 86400000)).current);
  assert.ok(!e.authority(b, o, "company", new Date(+clock - 10)).current);
  assert.ok(!e.authority(b, b.offers[2], "company", clock).current);
  assert.throws(() =>
    e.update(b, (n) => {
      n.checks[0].registration = "Different 123";
    }),
  );
  assert.throws(() =>
    e.update(b, (n) => {
      n.checks[1].registeredName = "Someone else";
    }),
  );
  b.profile.toState = "ID";
  assert.ok(!e.authority(e.validate(b), o, "carrier", clock).current);
  b.checks.push({ ...check(o), result: "discrepancy" });
  assert.ok(e.offerReview(b, o, clock).flags[0].includes("difference"));
});

test("changes include unchanged-price windows, missing deposits, authority and valuation", () => {
  const b = plan(),
    [a, cheap, r] = b.offers;
  r.terms.total = a.terms.total;
  r.terms.deposit = null;
  r.terms.pickup = e.windowOf("2026-01-07");
  const d = e.offerReview(b, r);
  assert.deepEqual(
    d.changes.map((x) => x.name),
    ["Deposit", "Pickup", "Delivery", "Valuation", "Other terms"],
  );
  assert.ok(d.questions.includes("explain the changes"));
  assert.ok(e.offerReview(b, cheap).flags.length >= 6);
  assert.throws(() =>
    e.update(b, (n) => {
      n.selected = r.id;
    }),
  );
  assert.throws(() =>
    e.update(b, (n) => {
      n.offers[0].baselineId = r.id;
    }),
  );
  assert.throws(() =>
    e.update(b, (n) => {
      n.offers[1].terms.delivery = e.windowOf("2025-01-01");
      n.offers[1].terms.pickup = e.windowOf("2026-01-01");
    }),
  );
});

test("civil dates survive leap days, DST and year boundaries", () => {
  for (const [a, b] of [
    ["2024-02-28", "2024-02-29"],
    ["2026-03-08", "2026-03-09"],
    ["2026-11-01", "2026-11-02"],
    ["2026-12-31", "2027-01-01"],
  ]) {
    assert.equal(e.shiftDay(a, 1), b);
    assert.equal(e.shiftDay(b, -1), a);
  }
  assert.equal(e.shiftDay(null, -3), null);
  for (const s of ["2026-02-29", "20260101", "2027-06-31", "2026-03-08T12:01:00+08:00"])
    assert.throws(() =>
      e.update(plan(), (b) => {
        b.profile.pickupOn = s;
      }),
    );
});

test("rescheduling preserves completions, detects short reservations, and allows corrections", () => {
  const b = plan(),
    old = b.bookings[0];
  b.done = ["access", `booking-${old.id}`, "supplies"];
  assert.equal(e.conflicts(b).length, 1);
  const newer = record({
    kind: old.kind,
    label: "New elevator",
    startOn: b.profile.pickupOn,
    endOn: b.profile.pickupOn,
    supersedesId: old.id,
  });
  b.bookings.push(newer);
  assert.equal(e.reservations(e.validate(b)).length, 1);
  assert.equal(e.conflicts(b).length, 0);
  b.offers[0].terms.pickup.latestOn = e.shiftDay(b.profile.pickupOn, 1);
  assert.equal(e.conflicts(b).length, 1);
  const revised = e.update(b, (n) => {
    n.profile.pickupOn = "2027-01-03";
  });
  assert.equal(e.tasks(revised).find((x) => x.key === "supplies").done, true);
  assert.equal(e.tasks(revised).find((x) => x.key === "post-pickup").day, "2026-12-31");
  assert.ok(e.conflicts(revised).length > 1);
  assert.ok(e.priority(revised).flags.length <= 3);
});

test("requested extras and unlinked payments do not change a selected balance", () => {
  const b = plan(),
    [o, second, rev] = b.offers;
  b.entries.push(
    cash(o.id, 30000),
    cash(o.id, 240000, "extra_requested"),
    cash(second.id, 2500),
    cash(null, 7700),
    cash(o.id, 3000, "refund"),
  );
  assert.deepEqual(e.balance(e.validate(b)), {
    reference: 168000,
    paid: 37200,
    linked: 27000,
    extras: 240000,
    expenses: 3450,
    otherCount: 2,
    difference: 141000,
  });
  rev.kind = "agreed";
  b.selected = rev.id;
  assert.equal(e.balance(e.validate(b)).difference, 165000);
  rev.terms.identifier = "ANOTHER-7";
  assert.equal(e.balance(b).linked, 0);
  b.selected = null;
  assert.equal(e.balance(b).difference, null);
  assert.equal(e.issues(b).length, 1);
  const d = e.draft(b, e.issues(b)[0]);
  assert.ok(d.text.includes("$2,400.00"));
  assert.ok(!d.text.includes("$77.00"));
  assert.ok(!d.text.includes("Blue dishes"));
});

test("a late recovery removes the missing issue, retains history and keeps damage distinct", () => {
  const b = plan();
  const observe = (index, status, detail = null) =>
    b.conditions.push(
      record({ subjectId: b.items[index].id, status, detail, offerId: b.selected }),
    );
  observe(0, "loaded", "Pickup receipt 12");
  observe(0, "loaded");
  observe(1, "withheld");
  b.items[3].disposition = "donate";
  assert.equal(e.cargo(e.validate(b)).loaded, 1);
  assert.equal(e.cargo(b).received, 0);
  assert.equal(e.cargo(b).total, 2);
  observe(0, "missing", "Carton absent");
  observe(2, "damaged", "Chipped edge");
  assert.equal(e.cargo(b).received, 1);
  assert.equal(e.cargo(b).damaged, 1);
  assert.equal(e.cargo(b).missing, 1);
  assert.equal(e.cargo(b).unchecked, 0);
  const first = e.issues(b).find((i) => i.kind === "damaged");
  b.updates.push(
    record({ entryId: first.id, state: "submitted", remedy: "Repair it", amount: usd(7654) }),
  );
  observe(2, "damaged", "Chip on the bottom left");
  const same = e.issues(e.validate(b)).find((i) => i.kind === "damaged");
  assert.equal(same.id, first.id);
  assert.equal(same.state, "submitted");
  const base = e.draft(b, same).text;
  assert.doesNotMatch(base, /Chipped edge|bottom left/);
  const draft = e.draft(b, same, { includeNotes: true }).text;
  assert.ok(
    draft.includes("Chipped edge") && draft.includes("bottom left") && draft.includes("$76.54"),
  );
  assert.ok(!draft.includes("Carton absent"));
  observe(0, "received");
  b.stage = "closed";
  assert.equal(e.issues(b).length, 1);
  assert.ok(e.priority(b).flags.length >= 1);
  assert.ok(!e.draft(b, e.issues(b)[0]).text.includes("Blue dishes"));
  assert.equal(e.cargo(b).received, 2);
  assert.equal(e.cargo(b).lines[0].notes.length, 4);
});

test("explicit removal detaches dependent entries without erasing unrelated records", () => {
  const b = plan(),
    [o, , rev] = b.offers;
  rev.kind = "agreed";
  b.selected = rev.id;
  b.checks.push(check(o));
  b.entries.push(cash(o.id, 10000));
  const next = e.update(b, (n) => e.forget(n, "offers", o.id));
  assert.equal(next.checks.length, 0);
  assert.equal(next.offers[1].baselineId, null);
  assert.equal(next.entries[1].offerId, null);
  assert.equal(e.balance(next).linked, 0);
  assert.equal(e.balance(next).paid, 10000);
  assert.equal(b.checks.length, 1);
  const incident = record({
    subjectId: b.items[0].id,
    status: "damaged",
    detail: "Unrelated",
    offerId: b.selected,
  });
  b.conditions.push(incident);
  b.updates.push(record({ entryId: incident.id, state: "open", remedy: null, amount: null }));
  const after = e.update(b, (n) => e.forget(n, "items", n.items[0].id));
  assert.equal(after.conditions.length, 0);
  assert.equal(after.updates.length, 0);
});

test("imports are bounded, exact, and never merge untrusted fields", () => {
  const b = plan(),
    copy = JSON.stringify(b);
  assert.deepEqual(e.parseBook(copy), b);
  for (const s of [
    "{}",
    null,
    "{{",
    copy.slice(3),
    copy.replace("{", '{"__proto__":{},'),
    " ".repeat(e.LIMIT + 1),
  ])
    assert.throws(() => e.parseBook(s));
  for (const change of [
    (n) => {
      n.profile.fromCity = "55 Front Street";
    },
    (n) => {
      n.offers[0].terms.deposit.amountCents = 3.5;
    },
    (n) => {
      n.journal.push(record({ kind: "note", detail: "Gate code 1234" }));
    },
    (n) => {
      n.items[1].label = "test\u202etext";
    },
    (n) => {
      n.offers[1].terms.vendor = "Alarm: ９７５３";
    },
    (n) => {
      n.entries[0].amount.currency = "CAD";
    },
    (n) => {
      n.items[0].number = 2;
    },
    (n) => {
      n.offers[2].id = n.offers[0].id;
    },
    (n) => {
      n.journal.push(record({ kind: "constructor", detail: "Text" }));
    },
    (n) => {
      n.stage = "__proto__";
    },
    (n) => {
      n.profile.fromState = "WA \n";
    },
    (n) => {
      n.items[0].packed = 1;
    },
    (n) => {
      n.bookings[0].occurredAt = "yesterday";
    },
    (n) => {
      n.items[1].kind = "hidden";
    },
    (n) => {
      n.done = ["x\nINVITE"];
    },
    (n) => {
      n.done = ["thing", "thing"];
    },
  ])
    assert.throws(() => e.update(b, change));
  assert.equal(JSON.stringify(b), copy);
});

test("calendar is a generic all-day snapshot without personal text", () => {
  const b = plan();
  b.bookings[0].label = "Private title\nSUMMARY:example";
  b.done = ["compare"];
  const out = e.calendar(e.validate(b), clock);
  assert.ok(!/Private|Maple|Seattle, WA|Bellevue|Blue dishes|SUMMARY:example/.test(out));
  assert.equal(
    out.match(/BEGIN:VEVENT/g).length,
    e.tasks(b).filter((x) => x.day && !x.done).length,
  );
  assert.ok(out.includes("DTSTART;VALUE=DATE:20270107\r\nDTEND;VALUE=DATE:20270108"));
  assert.ok(out.includes("DTSTAMP:20261226T120000Z"));
  assert.throws(() => e.calendar(e.blank()));
});

test("a saved guide keeps past completions with real references and rejects foreign keys", () => {
  const b = plan();
  const saved = new Set(e.tasks(b).map((task) => task.key));
  b.stage = "closed";
  for (const task of e.tasks(b)) saved.add(task.key);
  b.done = [...saved];
  e.validate(b);
  for (const bad of [
    "pay",
    "booking-fake",
    "cancel-shortlist",
    `check-${b.items[0].id}`,
    `packed-${b.items[0].id}`,
  ]) {
    assert.throws(() => e.validate({ ...b, done: [bad] }));
  }
});
