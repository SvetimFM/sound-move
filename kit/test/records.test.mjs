import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as R from "../src/records.mjs";
import { portableMove } from "./portable.mjs";

test("form submission reaches the native import vector, even away from the Seattle timezone", () => {
  const raw = portableMove();
  const expected = readFileSync(
    new URL("../../schemas/vectors/seattle-portable.json", import.meta.url),
    "utf8",
  );
  assert.deepEqual(JSON.parse(raw), JSON.parse(expected));
  const b = E.parseBook(raw);
  assert.equal(b.profile.deliveryOn, "2028-02-29");
  assert.equal(E.balance(b).linked, 22855);
  assert.equal(E.balance(b).extras, 23599);
  assert.equal(E.conflicts(b).length, 2);
  assert.equal(E.cargo(b).damaged, 1);
  assert.equal(E.issues(b).length, 2);
  assert.doesNotMatch(raw, /555-0123|555 0168/);
});

const fixture = (name) =>
  readFileSync(new URL(`../../schemas/fixtures/${name}/example.json`, import.meta.url), "utf8");
const example = () => E.parseBook(fixture("SeattleGuide"));
const reopen = (b) => E.parseBook(E.serialize(b));

test("both contracts round-trip with original identifiers, amounts and all reviewed records", () => {
  for (const name of ["SeattleBook", "SeattleGuide"]) {
    const original = fixture(name);
    const book = E.parseBook(original);
    assert.deepEqual(JSON.parse(E.serialize(book)), JSON.parse(original));
    assert.deepEqual(reopen(book), book);
  }
  const f = example();
  assert.equal(f.worksheets.calls[1].checkId, f.checks[1].id);
  assert.equal(f.worksheets.reservations[1].supersedesId, f.worksheets.reservations[0].id);
  assert.equal(
    f.worksheets.losses[0].entryId,
    E.issues(f).find((row) => row.kind === "damaged").id,
  );
  assert.equal(f.worksheets.placements[0].itemId, f.items[1].id);
  const original = E.parseBook(fixture("SeattleBook"));
  const withSheets = E.update(original, (b) => {
    R.use(b);
  });
  assert.equal(JSON.parse(E.serialize(withSheets)).format, R.VERSION);
  assert.equal(JSON.parse(E.serialize(original)).format, E.VERSION);
  assert.throws(() => E.parseBook(JSON.stringify(withSheets)));
});

test("reject an ambiguous or malformed version before accepting any records", () => {
  const raw = fixture("SeattleGuide");
  const future = JSON.parse(raw);
  future.format = "homer.seattle/3";
  assert.throws(() => E.parseBook(JSON.stringify(future)));
  for (const prefix of ['"move":{},', '"mo\\u0076e":null,', '"format":1,', '"worksheets":{},']) {
    assert.throws(() => E.parseBook(raw.replace("{", `{${prefix}`)), /two fields/);
  }
  assert.throws(
    () => E.parseBook(raw.replace('"pickupOn":', '"pickupOn": null, "pickupOn":')),
    /two fields/,
  );
  assert.throws(() => E.parseBook(`${"[".repeat(1000)}0${"]".repeat(1000)}`), /deeply/);
  const b = example();
  b.journal[0].detail = 'A "quote", a ] and a { and \\\\" more words';
  assert.equal(reopen(b).journal[0].detail, b.journal[0].detail);
  for (const k of Object.keys(b.worksheets)) {
    const row = b.worksheets[k][0];
    for (const field of Object.keys(row)) {
      assert.throws(
        () =>
          E.update(b, (n) => {
            delete n.worksheets[k][0][field];
          }),
        k + field,
      );
    }
    assert.throws(
      () =>
        E.update(b, (n) => {
          n.worksheets[k][0].upload = true;
        }),
      k,
    );
    assert.throws(
      () =>
        E.update(b, (n) => {
          n.worksheets[k].push(structuredClone(row));
        }),
      k,
    );
  }
});

test("a cross-reference, extra field, contradictory terms or unsupported value invalidates the full file", () => {
  const base = example();
  const changes = [
    (s, b) => {
      s.calls[0].checkId = b.offers[0].id;
    },
    (s) => {
      s.calls[0].inquiry.phone = "2065550150";
    },
    (s) => {
      s.calls[0].inquiry.authority = "verified";
    },
    (s) => {
      s.calls[0].inquiry.callback = "called";
    },
    (s, b) => {
      s.scopes[0].id = b.checks[0].id;
    },
    (s, b) => {
      s.measurements[1].entryId = b.entries[0].id;
    },
    (s) => {
      s.measurements[0].volumeCuFt = 999.001;
    },
    (s) => {
      s.measurements[0].weightLb = 0;
    },
    (s) => {
      s.measurements[0].volumeCuFt = null;
    },
    (s, b) => {
      s.sizes[0].itemId = b.items[0].id;
    },
    (s) => {
      s.sizes[0].highCuFt = 11.99;
    },
    (s) => {
      s.sizes[0].highLb = null;
    },
    (s) => {
      s.sizes[0].longestIn = "72";
    },
    (s) => {
      s.needs[0].services.push("protection");
    },
    (s) => {
      s.needs[0].origin.stairs = 1.5;
    },
    (s) => {
      s.needs[0].origin.elevator = 0;
    },
    (s) => {
      s.needs[0].origin.truck = "unsure";
    },
    (s, b) => {
      s.scopes[0].offerId = b.items[0].id;
    },
    (s, b) => {
      s.scopes[0].counts[0].itemId = b.items[0].id;
    },
    (s) => {
      s.scopes[0].counts[0].quantity = null;
    },
    (s) => {
      s.scopes[0].counts[0].quantity = -1;
    },
    (s) => {
      s.scopes[0].counts.push(s.scopes[0].counts[0]);
    },
    (s) => {
      s.scopes[0].quotedBoxes = 18.5;
    },
    (s) => {
      s.scopes[0].boxBasis = "numbered";
    },
    (s) => {
      s.scopes[0].terms[0].service = "stairs";
    },
    (s) => {
      s.scopes[0].terms[1].treatment = "included";
    },
    (s) => {
      s.scopes[0].terms[1].low = E.amount(16000);
    },
    (s) => {
      s.scopes[0].terms[1].low = null;
    },
    (s) => {
      s.reservations.reverse();
    },
    (s) => {
      s.reservations.push({ ...s.reservations[1], ...E.make({}) });
    },
    (s) => {
      s.reservations[0].terms.fromCity = "Example Avenue";
    },
    (s) => {
      s.reservations[0].terms.equipment = "Gate code 1234";
    },
    (s) => {
      s.reservations[0].terms.vendor = "Permit \u202e01";
    },
    (s) => {
      s.reservations[0].terms.hours = 0.001;
    },
    (s) => {
      s.reservations[0].terms.startWindow.earliestOn = "2027-01-10";
    },
    (s) => {
      s.earlierDates[0].previousOn = "2027-02-30";
    },
    (_s, b) => {
      b.profile.pickupOn = null;
    },
    (s, b) => {
      s.losses[0].entryId = b.entries[1].id;
    },
    (s) => {
      s.losses[0].repairEstimate.currency = "EUR";
    },
    (s) => {
      s.losses[0].declaredValue.amountCents = 1.5;
    },
    (s, b) => {
      s.placements[0].itemId = b.items[2].id;
    },
    (s) => {
      s.placements[0].room = "Room \u0000";
    },
    (s) => {
      s.placements[0].careOn = "summer";
    },
  ];
  for (const change of changes) {
    const bad = JSON.parse(E.serialize(base));
    change(bad.worksheets, bad.move);
    assert.throws(() => E.parseBook(JSON.stringify(bad)), String(change));
  }
  assert.equal(base.worksheets.calls.length, 2);
  assert.equal(base.worksheets.needs[0].origin.stairs, 2);
});

test("deletion drops dependent worksheets and leaves unrelated records untouched in a fresh copy", () => {
  const b = example();
  for (const [key, id] of [
    ["items", b.items[1].id],
    ["entries", b.entries[1].id],
    ["offers", b.selected],
    ["checks", b.checks[0].id],
  ]) {
    const next = reopen(E.update(b, (n) => E.forget(n, key, id)));
    assert.ok(!E.serialize(next).includes(id));
    const s = next.worksheets;
    assert.equal(s.reservations.length, 2);
    if (key === "items") {
      assert.equal(
        s.losses.length + s.sizes.length + s.placements.length + s.scopes[0].counts.length,
        0,
      );
      assert.equal(s.calls.length, 2);
    }
    if (key === "offers") {
      assert.equal(s.calls.length + s.scopes.length, 0);
      assert.equal(s.measurements.length, 1);
      assert.equal(next.entries[1].offerId, null);
    }
    if (key === "entries") assert.equal(s.measurements.length, 1);
    if (key === "checks") assert.equal(s.calls.length, 1);
  }
  assert.deepEqual(b, example());
});
