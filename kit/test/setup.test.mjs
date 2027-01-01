import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as Locality from "../src/locality.mjs";

test("one stop is a field, two stops a suggestion only, across all states and DC", () => {
  const rows = JSON.parse(
    readFileSync(new URL("../../schemas/vectors/setup-routes.json", import.meta.url)),
  );
  assert.ok(rows.length >= 125);
  for (const [i, { pair, direct, route, ...p }] of rows.entries()) {
    const key = `case ${i}`;
    const suggestion = Locality.suggest(p);
    assert.deepEqual(suggestion, pair, key);
    assert.deepEqual(Locality.direct(p), direct, key);
    if (direct) assert.deepEqual(Locality.accept(p), Locality.fill(p, direct), key);
    else assert.throws(() => Locality.accept(p), key);
    if (suggestion || direct) {
      const accepted = Locality.fill(p, suggestion ?? direct);
      assert.equal(E.route(accepted).key, route, key);
      assert.deepEqual(Locality.suggest(accepted), null, key);
      assert.deepEqual(Locality.accept(accepted), accepted, key);
    } else assert.equal(route, null);
  }
});

test("an open trip can start. Seattle is a place only in deliberate examples", () => {
  const b = E.blank();
  assert.deepEqual(b.profile, {
    fromCity: "",
    fromState: "",
    toCity: "",
    toState: "",
    pickupOn: null,
    deliveryOn: null,
    method: "professional",
  });
  assert.equal(E.route(b.profile).key, "unknown");
  assert.equal(E.isSeattle(b.profile, "from"), false);
  assert.deepEqual(E.streetStops(b), []);
  assert.equal(E.serialize(b).includes('"WA"'), false);
  assert.equal(E.route(E.example().profile).key, "washington");
  assert.equal(E.isSeattle(E.example().profile, "from"), true);
  const trip = E.quickStart({
    ...b.profile,
    fromCity: "Seattle, Washington",
    toCity: "Portland",
    toState: "OR",
  });
  assert.equal(trip.omitted, false);
  assert.equal(trip.base.profile.fromState, "WA");
  assert.equal(E.route(trip.base.profile).key, "interstate");
  for (const fromCity of [
    "Seattle, OR",
    "Seattle, WA → Boise, ID",
    "gate code 7415",
    "1 Main Street",
    "Walla Walla\n",
  ]) {
    const q = E.quickStart({ ...b.profile, fromCity, fromState: "WA", toState: "WA" });
    assert.equal(q.omitted, true);
    assert.equal(q.base.profile.fromCity, "");
    assert.equal(q.base.profile.fromState, fromCity.includes(",") ? "" : "WA");
    assert.equal(q.base.profile.toState, "WA");
  }
});

import * as F from "../src/forms.mjs";
import * as Opener from "../src/opener.mjs";
import * as P from "../src/pages.mjs";
import * as Roster from "../src/roster.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, reopen, show } from "./helpers.mjs";

const fresh = () => E.blank().profile;

test("opening gives urgent help first, direct starts and a single plan action before optional tools", () => {
  const body = U.content(P.welcome());
  assert.ok(body.indexOf("Goods held or price changed") < body.indexOf('id="setup"'));
  assert.ok(body.indexOf("Ayuda en español") < body.indexOf('id="setup"'));
  assert.ok(body.indexOf("checkMover") < body.indexOf('id="setup"'));
  assert.ok(body.indexOf('id="places"') < body.indexOf("Make my plan"));
  assert.ok(body.indexOf("Make my plan") < body.indexOf("opening-tools"));
  assert.doesNotMatch(body, /<details[^>]+open[ >]|value="Seattle"|value="WA" selected/);
  assert.match(body, /<option value="professional" selected>Hire movers/);
  assert.match(body, /Nothing is booked/);
  assert.equal(body.match(/type="submit"/g).length, 1);
  for (const a of [
    "quickList",
    "quickQuote",
    "quickCharge",
    "quickRelease",
    "example",
    "rate",
    "parking",
    "drive",
    "loss",
  ])
    assert.equal(body.split(`data-act="${a}"`).length, 2, a);
});

test("preview offers a pair without accepting it, drops a stale choice and names no agency for rentals", () => {
  const p = { ...fresh(), fromCity: "Seattle, Washington to Portland, OR", pickupOn: "2028-02-29" };
  const preview = (q) => U.content(Opener.preview(q).content);
  assert.match(preview(p), /Use both cities/);
  assert.doesNotMatch(preview(p), /UTC|FMCSA/);
  assert.throws(() => Opener.make(p), /Use both cities/);
  for (const change of [{ fromState: "TX" }, { toCity: "Salem" }, { toState: "WA" }]) {
    const next = { ...p, ...change };
    assert.doesNotMatch(preview(next), /Use both cities|UTC|FMCSA|Salem/);
    assert.throws(() => Opener.make(next));
  }
  const updated = Locality.fill(p, Locality.suggest(p));
  assert.match(preview(updated), /FMCSA/);
  assert.match(Opener.preview(updated).summary, /Seattle, WA → Portland, OR · Feb 29, 2028/);
  assert.match(preview({ ...updated, toState: "WA" }), /UTC/);
  assert.match(preview({ ...updated, fromState: "OR" }), /state’s moving rules/);
  assert.match(preview({ ...updated, fromState: "" }), /both states/);
  for (const method of ["self_move", "rental", "container"]) {
    const q = { ...updated, method };
    assert.doesNotMatch(preview(q), /FMCSA|UTC/);
    assert.equal(reopen(Opener.make(q)).profile.method, method);
  }
  for (const input of ["incomplete", "2028-02-32", "32198-05-08", "0001-01-01"]) {
    const q = { ...updated, pickupOn: input };
    assert.match(Opener.preview(q).summary, /Check the date/);
    assert.throws(() => Opener.make(q), /calendar date/);
  }
  assert.doesNotMatch(preview({ ...p, fromCity: "buzzer 3691" }), /3691/);
});

test("trying each example keeps private planning details out of the example and preserves a valid setup on exit", () => {
  const draft = new Opener.Draft();
  const own = {
    ...fresh(),
    fromCity: "Ravenna",
    fromState: "WA",
    toCity: "Kirkland",
    pickupOn: "2147-10-15",
    method: "rental",
  };
  assert.ok(!draft.pending);
  draft.remember(own);
  assert.ok(draft.pending);
  assert.match(
    U.content(P.openPreview(E.example(), false, false, draft.pending)),
    /clear the setup/,
  );
  const original = { ...draft.profile };
  for (const b of [
    E.example(),
    ...["family", "delivery"].map((key) =>
      E.parseBytes(readFileSync(new URL(`../samples/${key}.json`, import.meta.url))),
    ),
  ]) {
    assert.ok(b.demo);
    const changed = apply(b, "journal", {
      kind: "note",
      time: "2029-06-24T11:08",
      detail: "Fictional edit",
    });
    const view = U.content(P.view(changed, "plan", "pickup", true, draft.profile));
    const emitted = [
      E.serialize(changed),
      view,
      U.content(P.paper(changed, "plan")),
      E.calendar(changed),
      ...E.issues(changed).map((i) => E.draft(changed, i).text),
    ];
    for (const text of emitted)
      assert.doesNotMatch(text, /Ravenna|Kirkland|2147-10-15|21471015|Oct 15, 2147/);
    assert.deepEqual(draft.profile, own);
    assert.doesNotMatch(U.content(P.welcome(draft.profile)), /Fictional edit|Maple &amp; Pine/);
    const snapshot = draft.profile;
    snapshot.fromCity = "Seattle";
    assert.deepEqual(draft.profile, original);
    assert.deepEqual(Opener.make(draft.profile).profile, own);
    assert.match(U.content(P.welcome(draft.profile)), /<details id="places" open>/);
  }
  for (const fromCity of ["Gate 7215", "Seattle, WA to Portland, OR", "TBD", "Phone 5551234567"]) {
    assert.throws(() => draft.remember({ ...own, fromCity }));
    assert.deepEqual(draft.profile, original);
  }
  draft.clear();
  assert.deepEqual(draft.profile, fresh());
  assert.ok(!draft.pending);
});

test("a quick list uses the same preview and approvals and does not create an empty move on cancellation", () => {
  const raw = {
    ...fresh(),
    fromCity: "Corvallis, OR",
    toCity: "Bellevue, Washington",
    method: "rental",
  };
  const original = Opener.make(raw),
    b = Opener.make(raw);
  const draft = Roster.start(b, dataFor({ lines: "Study:\nLamp\nLamp\nBox" }));
  const entry = Roster.entry(b, draft.source);
  assert.ok(entry.entered);
  const duplicate = Roster.page(b, draft);
  const fd = dataFor({ checkedList: true });
  assert.ok(!Roster.approval(duplicate, fd));
  const skipped = Roster.toggle(draft, 2),
    final = Roster.page(b, skipped);
  final.base = b;
  assert.deepEqual(b, original);
  assert.throws(() => E.update(b, (n) => final.apply(n, fd)));
  assert.ok(Roster.approval(final, fd));
  const next = E.update(b, (n) => final.apply(n, fd));
  assert.deepEqual(next.profile, {
    ...raw,
    fromCity: "Corvallis",
    fromState: "OR",
    toCity: "Bellevue",
    toState: "WA",
  });
  assert.equal(next.items.length, 2);
  assert.equal(E.cargo(reopen(next)).loaded, 0);
  assert.deepEqual(b, original);
  assert.throws(() => E.update(b, (n) => final.apply(n, fd)));
});

test("the first unpaid extra leads to a question once. Delivery, pickup and closing retain their own priorities", () => {
  const b = E.blank();
  const ask = (move, amount) =>
    apply(
      move,
      "entry",
      { kind: "extra_requested", amount, time: "2027-01-10T18:13" },
      "extra_requested",
    );
  const first = reopen(ask(b, "1989.77")),
    id = first.entries[0].id;
  const page = show(first, "plan");
  assert.equal(E.priority(first).request, id);
  assert.equal(E.balance(first).paid, 0);
  assert.ok(page.includes(`data-act="draft" data-id="${id}"`));
  assert.match(U.content(F.record("draft", first, id).body), /1,989\.77/);
  assert.equal(page.match(/1,989\.77 requested/g).length, 1);
  assert.ok(!E.priority(first).flags.length);
  const multiple = ask(first, "45.01");
  const display = show(multiple, "plan");
  assert.ok(
    display.indexOf("Worth a look") > 0 &&
      display.indexOf("Worth a look") < display.indexOf('id="timeline"'),
  );
  assert.equal(display.match(/1,989\.77 requested/g).length, 1);
  assert.equal(display.match(/45\.01 requested/g).length, 1);
  for (const phase of ["pickup", "transit", "delivery", "closed"]) {
    const m = { ...multiple, stage: phase };
    assert.equal(E.priority(m).request, undefined);
    assert.ok(E.priority(m).flags.length <= 3);
    assert.equal(E.priority(m).section, phase === "closed" ? "items" : "truck");
  }
  const reported = apply(multiple, "release", { kind: "late" });
  assert.ok(!E.priority(reported).request);
  assert.equal(E.priority(reported).section, "issues");
});
