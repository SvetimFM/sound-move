import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-truck.mjs";
import * as E from "../src/engine.mjs";
import * as Locked from "../src/locked.mjs";
import * as P from "../src/pages.mjs";
import { reference, TruckCheck, text } from "../src/truckcheck.mjs";
import { choices } from "../src/truckwords.mjs";
import * as U from "../src/ui.mjs";
import { guide, reopen } from "./helpers.mjs";

const cases = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/truck-checks.json", import.meta.url)),
);
const fixture = (t, book) => {
  const d = new TruckCheck(book);
  const input = {
    ...d.input,
    ...Object.fromEntries((t.fields ?? []).map((value, i) => [choices.fields[i], value])),
  };
  for (const key of ["route", "vehicle", "changes"]) if (t[key]) input[key] = t[key];
  d.update(input);
  d.confirmSource(t.independent === true);
  if (t.changeAfter) d.answer(t.changeAfter);
  d.answer(t.office ?? "pending");
  return d;
};
test("32 vehicle checks in both languages with and without a saved plan share the native decisions", () => {
  assert.equal(readFileSync(destination, "utf8"), source());
  assert.equal(cases.length, 32);
  for (const t of cases) {
    for (const b of [null, E.blank()]) {
      const d = fixture(t, b);
      const r = d.result;
      assert.equal(r.actions[0], t.next, t.label);
      assert.ok(r.actions.length > 0 && r.actions.length <= 3);
      if (t.pairs) assert.deepEqual(r.pairs, t.pairs, t.label);
      assert.deepEqual(r.issues, t.issues ?? []);
      if (t.vehicle === "ownRental")
        assert.ok(![...r.actions, ...r.remaining].includes("checkCompany"));
      assert.equal(r.script, t.script ?? "script");
      assert.equal(r.canNote, !!b && !t.noNote);
      for (const es of [true, false]) {
        for (const action of [...r.actions, ...r.remaining, ...r.issues, ...r.pairs])
          assert.ok(text(action, es));
        const note = d.note(es);
        assert.equal(!!note, r.canNote, t.label);
        if (note) assert.ok(note.length <= 500);
        const copy = [note, text(r.script, es)].join(" ");
        assert.doesNotMatch(copy, /Fictional|VX-|123456|PINE|111|490013|206555|@|https:|HG-/);
        if (!b) assert.throws(() => d.prepare(es));
      }
      assert.equal(JSON.stringify(d), "{}");
    }
  }
});

test("start from a named carrier, keep a separate broker number away from the truck", () => {
  const company = {
    role: "carrier",
    vendor: "Fictional Fir",
    carrier: null,
    identifier: "USDOT 1245",
  };
  assert.deepEqual(reference(company), {
    paperName: company.vendor,
    paperRegistration: company.identifier,
    hint: null,
  });
  for (const identifier of [
    "MC-1234",
    "441012",
    "Phone 2065550158",
    "HG0000",
    "USDOT0",
    "UЅDOT 112",
    "DOT 123",
    "12345",
    null,
  ]) {
    assert.equal(reference({ ...company, identifier }).paperRegistration, "");
  }
  const two = reference({ ...company, carrier: "Fictional Fir LLC" });
  assert.deepEqual(two, { paperName: "", paperRegistration: "", hint: "twoNames" });
  const one = reference({ ...company, carrier: " Fictional   fir " });
  assert.equal(one.paperRegistration, company.identifier);
  for (const role of ["broker", "unknown"]) {
    assert.deepEqual(reference({ ...company, role }), {
      paperName: "",
      paperRegistration: "",
      hint: "roleGap",
    });
    const name = reference({ ...company, role, carrier: "Practice Ash" });
    assert.equal(name.paperName, "Practice Ash");
    assert.equal(name.paperRegistration, "");
  }
  const d = new TruckCheck(guide());
  assert.equal(d.input.paperName, "Sample carrier");
  assert.equal(d.role, "broker");
  assert.equal(d.companies.carrier, "Sample carrier");
  assert.equal(d.input.paperRegistration, "");
  assert.equal(d.input.route, "washington");
  d.update({ ...d.input, paperName: "Replacement Ltd", truckName: "Replacement Ltd" });
  assert.deepEqual(d.result.issues, ["changedFromOffer"]);
  assert.equal(d.result.pairs[0], "looksSame");
  assert.ok(d.result.actions.includes("resolve"));
});

test("office contact follows the latest observations. A second answer retains earlier concerns", () => {
  const b = E.blank();
  const d = new TruckCheck(b);
  d.answer("confirmed");
  assert.equal(d.office, "pending");
  d.update({ ...d.input, vehicle: "rented", paperName: "Practice Elm", truckName: "Practice Oak" });
  d.answer("confirmed");
  assert.equal(d.result.answered, false);
  assert.equal(d.result.call, "notIndependent");
  d.confirmSource(true);
  assert.equal(d.office, "pending");
  d.answer("confirmed");
  assert.equal(d.result.answered, true);
  d.update(d.input);
  assert.equal(d.result.answered, true);
  const old = d.prepare();
  d.answer("denied");
  d.update({ ...d.input, truckName: d.input.paperName });
  d.confirmSource(true);
  d.answer("confirmed");
  assert.equal(d.result.actions[0], "earlierDenial");
  assert.equal(d.result.earlier, true);
  assert.match(d.note(), /Office denied details/);
  assert.throws(() => old.save(b), /changed/);
  d.reset();
  assert.ok(!d.result.earlier && !d.result.earlierDenial && !d.result.answered && !d.isChecked);
  assert.equal(d.note(), null);
  assert.equal(d.input.truckName, "");
  for (const edit of [
    { vehicle: "marked" },
    { route: "interstate" },
    { changes: ["pressure"] },
    ...choices.fields.map((k) => ({ [k]: "Z3" })),
  ]) {
    const other = fixture(cases[1], b);
    assert.ok(other.result.answered);
    other.update({
      ...other.input,
      ...edit,
      vehicle: Object.hasOwn(edit, "vehicle") ? "unclear" : other.input.vehicle,
      route: Object.hasOwn(edit, "route") ? "unknown" : other.input.route,
    });
    assert.ok(!other.result.answered && !other.independent);
    assert.equal(other.office, "pending");
    assert.equal(other.result.call, "newCall");
  }
});

test("a recorded personal note is portable, optional and separate from payment and authority", async () => {
  const b = guide();
  const before = E.serialize(b);
  const d = new TruckCheck(b);
  d.update({
    ...d.input,
    vehicle: "rented",
    truckName: "Example Cedar",
    paperRegistration: "HG-4500",
    truckRegistration: "HG-44355",
    paperUnit: "BB-45",
    truckUnit: "Z-11",
    changes: choices.changes,
  });
  d.confirmSource(true);
  d.answer("denied");
  const preview = d.prepare(true);
  assert.match(preview.detail, /oficina negó/);
  assert.doesNotMatch(preview.detail, /Cedar|Z-11|HG-4|BB-45|Sample|Seattle/);
  assert.equal(E.serialize(b), before);
  assert.throws(() => preview.save(reopen(b)), /cambiaron/);
  const { book, id } = preview.save(b);
  assert.equal(E.serialize(b), before);
  assert.equal(book.journal.length, b.journal.length + 1);
  assert.deepEqual(book.journal.slice(0, -1), b.journal);
  assert.equal(book.journal.at(-1).detail, preview.detail);
  assert.equal(book.journal.at(-1).kind, "crew");
  assert.throws(() => preview.save(b), /cambiaron/);
  assert.throws(() => d.prepare(false).save(b), /changed/);
  for (const k of ["conditions", "checks", "offers", "selected", "entries", "stage", "done"])
    assert.deepEqual(book[k], b[k]);
  assert.ok(!U.content(P.paper(book, "truck")).includes(preview.detail));
  assert.ok(U.content(P.paper(book, "truck", { notes: true })).includes(preview.detail));
  assert.ok(!E.calendar(book).includes("oficina"));
  const key = "Local-only moving practice 💚";
  const restored = await Locked.unlock(Locked.inspect(await Locked.protect(book, key, key)), key);
  assert.equal(restored.journal.at(-1).detail, preview.detail);
  assert.deepEqual(restored.checks, book.checks);
  const removed = E.update(restored, (n) => E.forget(n, "journal", id));
  assert.deepEqual(removed.journal, b.journal);
  assert.ok(!E.serialize(removed).includes("oficina negó"));
});

test("an earlier preview cannot record a new answer, even if the check was reset then refilled", () => {
  const b = guide();
  const d = fixture(cases[1], b);
  const initial = d.prepare();
  const x = d.input;
  d.reset();
  d.update(x);
  d.confirmSource(true);
  d.answer("confirmed");
  assert.equal(initial.detail, d.note());
  assert.throws(() => initial.save(b), /changed/);
  const local = d.prepare();
  const fresh = d.prepare();
  assert.throws(() => local.save(b), /changed/);
  assert.ok(fresh.save(b));
  for (const update of [
    (b) => {
      b.selected = null;
    },
    (b) => {
      b.stage = "closed";
    },
    (b) => {
      b.profile.toState = "OR";
    },
    (b) => {
      b.checks[0].result = "discrepancy";
      b.checks.reverse();
    },
  ]) {
    const b = guide();
    const before = fixture(cases[1], b).prepare();
    const count = b.journal.length;
    update(b);
    assert.throws(() => before.save(b), /changed/);
    assert.equal(b.journal.length, count);
  }
});

test("all simultaneous discrepancies fit a note without dropping a refusal or payment issue", () => {
  const b = guide();
  const first = b.checks[0];
  first.result = "discrepancy";
  const d = new TruckCheck(b);
  d.update({
    ...d.input,
    vehicle: "rented",
    truckName: "Fictional Vehicle",
    paperName: "Another firm",
    paperRegistration: "USDOT 55",
    truckRegistration: "HG-055",
    paperUnit: "A1",
    truckUnit: "A2",
    changes: choices.changes,
  });
  d.answer("denied");
  d.update({ ...d.input, truckName: "Think again" });
  d.confirmSource(true);
  d.answer("confirmed");
  assert.deepEqual(d.result.actions, ["earlierDenial", "older", "payment"]);
  assert.ok(d.result.remaining.includes("documents"));
  for (const es of [true, false]) {
    const note = d.note(es);
    for (const key of [
      "logIssue",
      "logDenied",
      "logName",
      "logRegistration",
      "logUnit",
      "logOpen",
      "logOffer",
      "logPrevious",
      "logCopy",
      "logBlank",
      "logPayee",
      "logCost",
      "logLoaded",
      "logPressure",
    ])
      assert.ok(note.includes(text(key, es)), key);
    assert.ok(note.length < 500, note);
    assert.equal(d.prepare(es).detail, note);
  }
  // All concerns were reported, then cleared on the second comparison.
  const older = { ...d.input };
  for (const vehicle of choices.vehicle) {
    const input = {
      ...older,
      vehicle,
      route: "unknown",
      changes: [],
      paperName: d.reference.paperName,
      truckName: d.reference.paperName,
      truckRegistration: "USDOT 55",
      truckUnit: "A1",
    };
    d.update(input);
    d.confirmSource(true);
    d.answer("confirmed");
    for (const es of [true, false]) {
      const pending = d.note(es);
      assert.ok(pending.length <= 500, pending);
      assert.equal(d.prepare(es).detail, pending);
      const historical = pending.split(text("logBefore", es))[1];
      assert.ok(historical.includes(text("logPressure", es)));
      assert.ok(historical.includes(text("logName", es)));
      assert.ok(historical.includes(text("logRegistration", es)));
      for (const key of choices.history) assert.ok(pending.split(text(key, es)).length <= 2);
    }
  }
  d.reset();
  assert.deepEqual(d.result.previous, []);
});

test("bounded controls and registration labels cannot be smuggled into the typed note", () => {
  const b = E.blank();
  const d = new TruckCheck(b);
  for (const patch of [
    { route: "nowhere" },
    { vehicle: "on time" },
    { changes: ["contact"] },
    { paperName: 123 },
    { truckUnit: "A".repeat(257) },
  ])
    assert.throws(() => d.update({ ...d.input, ...patch }));
  assert.equal(d.isChecked, false);
  assert.throws(() => d.prepare());
  d.update({
    ...d.input,
    truckName: "Door 1234",
    paperName: "Door 1234",
    vehicle: "unclear",
    truckRegistration: "1234",
    truckUnit: "A117",
  });
  assert.ok(!d.note().includes("1234"));
  assert.doesNotMatch(JSON.stringify(d.result), /Door|1234|A117/);
});
