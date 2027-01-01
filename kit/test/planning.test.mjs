import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as X from "../src/planning.mjs";
import { guide } from "./helpers.mjs";

const source = readFileSync(
  new URL("../../schemas/fixtures/SeattlePlanner/seattle.json", import.meta.url),
  "utf8",
);
test("v3 adds planning records while preserving the v1 and v2 readers", () => {
  const original = JSON.parse(source);
  const b = E.parseBook(source);
  assert.deepEqual(JSON.parse(E.serialize(b)), original);
  assert.deepEqual(JSON.parse(E.serialize(guide())).format, "homer.seattle/2");
  assert.equal(JSON.parse(E.serialize(E.blank())).format, "homer.seattle/1");
  const cost = b.planning.costs[0];
  assert.equal(E.importedOption(b, cost), true);
  assert.equal(
    E.importedOption(
      E.update(b, () => {}),
      cost,
    ),
    true,
  );
  assert.equal(X.amount(b, b.items.at(-1).id), 6);
  assert.equal(
    X.summary(b.planning.counts[0]),
    "3 of 6 received · 1 damaged · 2 missing · 1 unchecked",
  );
  assert.deepEqual(X.stickers(b, b.items.at(-1).id), ["B003", "B004", "B005"]);
});
test("v3 rejects incomplete, ambiguous, cross-subject or dangerous planning records", () => {
  const altered = [
    (p) => {
      p.groups[0].quantity = 5;
    },
    (p, m) => {
      p.groups[0].itemId = m.items[0].id;
    },
    (p) => p.groups.push(p.groups[0]),
    (p) => {
      p.counts[0].point = "pickup";
    },
    (p) => {
      p.counts[0].tally.present = 5;
    },
    (p) => {
      p.counts[0].tally.damaged = 4;
    },
    (p) => {
      p.counts[0].tally.missing = 0;
    },
    (p) => {
      p.counts[0].conditionId = p.groups[0].itemId;
    },
    (p) => {
      p.counts = [];
    },
    (p) => {
      p.stickers[0].codes[0] = "B004";
    },
    (p) => {
      p.stickers[0].codes[0] = "PIN241";
    },
    (p) => {
      p.stickers[0].codes = ["1", "2", "3", "4", "5", "6", "7"];
    },
    (p) => {
      p.costs[0].sheet.lines[0].basis = "crew_time";
    },
    (p) => {
      p.costs[0].sheet.lines[0].travelHigh = -1;
    },
    (p) => {
      p.costs[0].sheet.lines[0].increment = 0;
    },
    (p) => {
      p.costs[0].sheet.aligned = true;
    },
    (p) => {
      p.costs[0].sheet.title = "Call 206 555 0198";
    },
    (p) => {
      p.costs[0].sheet.reservationIds = [p.groups[0].itemId];
    },
    (p) => {
      p.leads[0].profile.name = "Sample Lift +1 206 555 0140";
    },
    (p, m) => {
      p.leads[0].offerIds = [m.selected];
    },
    (p) => {
      p.contacts[0].leadId = p.groups[0].itemId;
    },
    (p) => {
      p.contacts[0].followUpOn = "2027-01-01";
    },
    (p) => {
      p.contacts[0].kind = "called";
    },
    (p, m) => {
      p.contacts[0].id = m.offers[0].id;
    },
  ];
  for (const edit of altered) {
    const raw = JSON.parse(source);
    edit(raw.planning, raw.move);
    assert.throws(() => E.parseBook(JSON.stringify(raw)), edit.toString());
  }
  for (const list of Object.keys(JSON.parse(source).planning)) {
    const raw = JSON.parse(source);
    delete raw.planning[list];
    assert.throws(() => E.parseBook(JSON.stringify(raw)));
  }
});
