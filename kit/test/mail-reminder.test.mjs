import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import { apply, guide, reopen } from "./helpers.mjs";

const v = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/address-change.json", import.meta.url), "utf8"),
);
const task = (b) => E.tasks(b).filter((t) => t.key === "address");
const marked = (b) => b.done.includes("address");
function existing(mail = null) {
  const b = guide();
  b.done.push("supplies", "essentials");
  if (!mail || mail.length === 3) b.done.push("address");
  if (mail) b.mail = [...mail];
  return b;
}
function dates(b, changed) {
  const { fromCity, fromState, toCity, toState, method } = b.profile;
  return apply(b, "profile", {
    fromCity,
    fromState,
    toCity,
    toState,
    method,
    pickup: "2027-01-08",
    delivery: "2027-01-09",
    acceptDates: true,
    ...changed,
  });
}
const again = (b, remains, day = "2026-12-25") => {
  const copy = reopen(b);
  const list = task(copy);
  assert.equal(list.length, 1);
  assert.equal(list[0].day, day);
  assert.equal(list[0].done, remains);
  assert.equal(marked(copy), remains);
  assert.equal(E.calendar(copy).includes("Update mailing address"), !remains);
  assert.ok(copy.done.includes("supplies"));
  return copy;
};
test("B1465–1466 • a different destination or move day brings back the address reminder and calendar entry", () => {
  const b = again(existing(), true);
  const corrected = again(dates(b, { toCity: "Tacoma" }), false);
  again(dates(corrected, { toCity: "Bellevue" }), false);
  again(dates(b, { differentSites: true }), false);
  const moved = again(
    dates(b, { pickup: "2027-01-23", delivery: "2027-01-24" }),
    false,
    "2027-01-09",
  );
  again(dates(moved, {}), false);
  again(dates(b, {}), true);
});
test("all shared edits apply equally to whole reminders and saved progress without reopening unrelated work", () => {
  const edits = {
    same: (b) => dates(b, {}),
    alterPickup: (b) => dates(b, { pickup: "2027-01-07" }),
    alterDelivery: (b) => dates(b, { delivery: "2027-01-10" }),
    slip: (b) => dates(b, { pickup: "2027-01-23", delivery: "2027-01-24" }),
    origin: (b) => dates(b, { fromCity: "Renton" }),
    destination: (b) => dates(b, { toCity: "Tacoma" }),
    sameCity: (b) => dates(b, { differentSites: true }),
    method: (b) => dates(b, { method: "rental", release: true }),
    sameWindow: (b) =>
      E.update(b, (n) => {
        n.selected = n.offers.find((r) => r.id !== n.selected).id;
      }),
    appointment: (b) =>
      E.update(b, (n) => {
        n.bookings[0].label = "Updated elevator";
      }),
    article: (b) =>
      E.update(b, (n) => {
        n.items[0].label = "Lobby lamp";
      }),
    payment: (b) =>
      E.update(b, (n) => {
        n.entries[0].reason = "Other deposit";
      }),
    unusedQuote: (b) =>
      E.update(b, (n) => {
        n.offers.find((r) => r.id !== n.selected).terms.delivery = E.windowOf("2027-01-21");
      }),
    reopenPickup: (b) =>
      E.update(b, (n) => E.changeProfile(n, { ...n.profile, pickupOn: null }, true)),
    selectedWindow: (b) =>
      E.update(b, (n) => {
        E.chosen(n).terms.delivery.latestOn = "2027-01-22";
      }),
    clock: (b) =>
      E.update(b, (n) => {
        n.bookings[0].occurredAt = "2026-11-03T11:02:00.000Z";
      }),
    stage: (b) =>
      E.update(b, (n) => {
        n.stage = "transit";
      }),
  };
  assert.deepEqual(Object.keys(edits).sort(), Object.keys(v.edits).sort());
  for (const [name, edit] of Object.entries(edits)) {
    for (const marks of [null, ["records"], ["post", "senders"], v.groups]) {
      const start = existing(marks);
      if (name === "selectedWindow") start.profile.deliveryOn = null;
      const original = reopen(start);
      const b = reopen(edit(original));
      const remains = v.edits[name];
      assert.deepEqual(b.mail, remains ? original.mail : undefined, name);
      assert.equal(marked(b), remains && marked(original), name);
      assert.equal(task(b)[0].done, remains && marked(original), name);
      assert.ok(b.done.includes("supplies"), name);
    }
  }
});
test("B1471–1473 • only saved progress needs v10, in canonical order with an unambiguous whole task", () => {
  for (const keys of v.progress) {
    const b = keys.length ? existing(keys) : guide();
    const raw = E.serialize(b);
    const wire = JSON.parse(raw);
    assert.equal(wire.format, keys.length ? "homer.seattle/10" : "homer.seattle/2");
    assert.deepEqual(wire.mail, b.mail);
    assert.equal(wire.move.mail, undefined);
    const copy = E.parseBook(raw);
    assert.deepEqual(copy, b);
    assert.equal(E.serialize(copy), raw);
    assert.equal(marked(copy), keys.length === 3);
    if (keys.length) {
      const undone = E.update(copy, (n) => E.setAddressTask(n, false));
      assert.equal(undone.mail, undefined);
      assert.equal(JSON.parse(E.serialize(undone)).format, "homer.seattle/2");
      assert.ok(undone.done.includes("essentials"));
    }
  }
  const legacy = existing();
  assert.equal(JSON.parse(E.serialize(legacy)).format, "homer.seattle/2");
  assert.deepEqual(reopen(legacy), legacy);
  const single = JSON.parse(E.serialize(existing(["post"])));
  const full = JSON.parse(E.serialize(existing(v.groups)));
  const reject = (x) => assert.throws(() => E.parseBook(JSON.stringify(x)));
  for (const mail of v.invalid) reject({ ...single, mail });
  const missing = { ...single };
  delete missing.mail;
  reject(missing);
  reject({ ...single, format: "homer.seattle/9" });
  reject({ ...single, mail: v.groups });
  reject({ ...full, mail: ["records"] });
  reject({ ...single, contact: "privacy" });
  reject({ ...single, move: { ...single.move, mail: single.mail } });
  reject({ ...single, separate: {} });
  reject({ ...single, walks: null });
  assert.throws(() =>
    E.parseBook(JSON.stringify(single).replace('"mail":', '"ma\\u0069l":[],"mail":')),
  );
});
