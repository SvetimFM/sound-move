import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as Locked from "../src/locked.mjs";
import * as Mail from "../src/mail.mjs";
import { reopen } from "./helpers.mjs";

const bytes = (file) => readFileSync(new URL(`../../schemas/${file}.json`, import.meta.url));
const plain = (file) => E.parseBook(bytes(file).toString("utf8"));
function keep(b, groups) {
  const s = Mail.start(b, "es");
  for (const k of Mail.sections) {
    Mail.visit(s, k);
    Mail.mark(s, k, groups.includes(k));
  }
  return E.update(b, (n) => Mail.finish(n, b, s));
}

test("earlier envelopes with general checks retain their own format unless steps are explicitly saved", () => {
  for (const key of [
    "SeattleBook/example",
    "SeattleGuide/example",
    "SeattleServiceFile/seattle",
    "SeattleSeparateFile/example",
  ]) {
    const source = plain(`fixtures/${key}`);
    const original = JSON.parse(E.serialize(source)).format;
    const legacy = E.update(source, (n) => E.setAddressTask(n, true));
    const opened = Mail.start(reopen(legacy));
    assert.equal(opened.mode, source.stage === "closed" ? "closed" : "manual");
    assert.equal(opened.marks.size, 0);
    assert.equal(Mail.canSave(opened), false);
    assert.equal(JSON.parse(E.serialize(legacy)).format, original);
  }
});

test("both clients' partial, full utility and closed off-load fixtures have the same strict public shape", () => {
  for (const [name, steps] of [
    ["example", ["post", "records"]],
    ["complete", ["post", "senders", "records"]],
    ["closed", ["senders"]],
  ]) {
    const route = `fixtures/SeattleMailFile/${name}`;
    const b = plain(route);
    assert.deepEqual(b.mail, steps);
    assert.deepEqual(JSON.parse(E.serialize(b)), JSON.parse(bytes(route)));
    assert.equal(Mail.start(b).mode, name === "closed" ? "closed" : "saving");
  }
  for (const name of ["missing-required", "empty", "older", "duplicate", "sender", "private"])
    assert.throws(() => plain(`fixtures/SeattleMailFile/invalid/${name}`));
});

test("the protected practice move carries room and delivery records without carrying sensitive mail choices", async () => {
  const source = plain("vectors/seattle-off-load");
  const original = E.update(source, (n) => {
    n.stage = "delivery";
  });
  const expected = keep(original, ["post", "records"]);
  const sample = plain("vectors/seattle-mail");
  const phrase = "Test only - mail and arrival";
  const sealed = Locked.inspect(new Uint8Array(bytes("vectors/seattle-mail-locked")));
  assert.equal(sealed.plain, undefined);
  const opened = await Locked.unlock(sealed, phrase);
  assert.deepEqual(opened, expected);
  assert.deepEqual(sample, expected);
  assert.equal(sample.separate.length, 6);
  const done = reopen(keep(opened, Mail.sections));
  assert.deepEqual(done.separate, original.separate);
  assert.ok(done.done.includes("address"));
  const undone = keep(done, []);
  assert.deepEqual(reopen(undone), original);
  assert.equal(JSON.parse(E.serialize(undone)).format, "homer.seattle/9");
  const copy = await Locked.protect(done, phrase, phrase);
  assert.deepEqual(await Locked.unlock(Locked.inspect(copy), phrase), done);
});

test("a household with 1,000 tagged rows keeps its list, identifiers, schedule and prices across a full review", () => {
  const b = E.blank();
  b.profile = {
    ...b.profile,
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Tacoma",
    toState: "WA",
    pickupOn: "2027-01-08",
    deliveryOn: "2027-01-09",
  };
  for (let i = 1; i <= 1000; i++) {
    b.items.push(
      E.make({
        number: i,
        label: `Practice item ${i}`,
        room: `Office ${i % 23}`,
        packed: i % 2 === 0,
        type: "item",
        fragile: i % 3 === 0,
        disposition: "move",
      }),
    );
  }
  const original = reopen(b);
  const partial = reopen(keep(original, ["records"]));
  const complete = reopen(keep(partial, Mail.sections));
  assert.deepEqual(complete.items, original.items);
  assert.equal(complete.items.length, 1000);
  assert.deepEqual(complete.profile, original.profile);
  assert.deepEqual(complete.entries, original.entries);
  assert.deepEqual(complete.bookings, original.bookings);
  assert.deepEqual(reopen(keep(complete, [])), original);
});
