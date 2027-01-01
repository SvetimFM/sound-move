import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as R from "../src/records.mjs";
import * as U from "../src/ui.mjs";
import * as F from "../src/weightflow.mjs";
import * as V from "../src/weightview.mjs";
import * as W from "../src/weightwords.mjs";

const family = () =>
  E.parseBook(readFileSync(new URL("../samples/family.json", import.meta.url), "utf8"));
function ready(volume = false) {
  const b = family(),
    row = b.entries.find((r) => r.kind === "extra_requested");
  if (!volume) {
    for (const [index, v] of b.worksheets.measurements.entries())
      v.weightLb = index === 0 ? 4250 : 5970;
    const next = {
      ...b.offers.find((o) => o.id === row.offerId),
      ...E.make({}),
      terms: { ...b.offers[0].terms, vendor: "Unrelated mover" },
    };
    b.offers.push(next);
    b.selected = next.id;
    R.put(
      b,
      "measurements",
      "entryId",
      next.id,
      E.make({ entryId: next.id, volumeCuFt: null, weightLb: 8212.99 }),
    );
  }
  E.validate(b);
  const s = F.start(b, "en", row.id);
  const act = (id, extra, raw, allow = false) => F.change(s, b, id, extra, () => allow, raw);
  const mark = (k, on = true) => F.mark(s, b, k, on);
  const view = () => U.content(V.sheet(s, b).body);
  return { b, s, row, act, mark, view };
}
function enter() {
  const flow = ready(),
    { b, s, act, mark, view } = flow;
  assert.deepEqual(s.links, { offer: 425000, bill: 597000 });
  assert.deepEqual(s.values, {});
  assert.equal(s.trip, "unsure");
  F.choose(s, "trip", "us");
  F.choose(s, "method", "origin");
  F.choose(s, "moment", "disclosed");
  act("enter");
  assert.match(view(), /Use linked offer · 4,250 lb/);
  assert.doesNotMatch(view(), /8,212|Fictional North|Unrelated mover/);
  F.write(s, "bill", "20");
  mark("samePair");
  assert.deepEqual(act("reuse", "bill").issue, { reason: "clearFirst", field: "bill" });
  assert.equal(s.values.bill, "20");
  F.write(s, "bill", "");
  act("reuse", "bill");
  assert.equal(s.confirmed, false);
  assert.deepEqual(s.values, { bill: "5,970" });
  act("reuse", "offer");
  act("scan", "first");
  act(
    "read",
    "",
    "GPS 47.600, −122.300\nExample Road\nDoor code 4761\nGross 13,120 lb\nTare 8,150 lb\nNet 5,970 lb",
  );
  assert.equal(s.stage, "lines");
  assert.doesNotMatch(view(), /GPS|Example Road|4761|122\.300/);
  assert.deepEqual(s.values, { bill: "5,970", offer: "4,250" });
  assert.equal(act("take").issue.reason, "chooseNumber");
  for (const k of W.tickets.first) mark(k);
  act("take");
  assert.equal(s.candidates, null);
  assert.equal(act("run").issue.reason, "confirmPairs");
  mark("samePair");
  act("run");
  assert.equal(s.stage, "result");
  assert.equal(s.result.first.net, 497000);
  assert.match(view(), /\+1,000 lb/);
  assert.equal(F.approved(s, b), null);
  return flow;
}
test("an extra request follows the original terms even after a different mover is selected", () => {
  const { s, b, act, mark, view, row } = enter(),
    before = E.serialize(b);
  assert.notEqual(b.selected, row.offerId);
  act("ask");
  mark("approve");
  const words = F.approved(s, b);
  assert.match(words, /request a reweigh/);
  assert.doesNotMatch(words, /[\d$]/u);
  mark("include");
  assert.equal(F.approved(s, b), null);
  mark("approve");
  assert.match(F.approved(s, b), /4,970/);
  act("language");
  assert.equal(F.approved(s, b), null);
  assert.match(view(), /Solicito otro pesaje/);
  act("back");
  act("note");
  assert.equal(F.save(s, b).issue.reason, "reviewFirst");
  const note = F.preview(s);
  assert.match(note, /Primero − oferta \+720/u);
  assert.doesNotMatch(note, /GPS|Example Road|4761|Unrelated mover|USD|235\.99|More space/);
  mark("approve");
  assert.equal(F.approved(s, b), note);
  const out = F.save(s, b);
  assert.ok(out.next, out.issue?.reason);
  assert.equal(F.approved(s, b), null);
  assert.equal(F.save(s, b).issue.reason, "reviewFirst");
  assert.equal(E.serialize(b), before);
  const reloaded = E.parseBook(E.serialize(out.next));
  assert.deepEqual({ ...reloaded, journal: b.journal }, b);
  const entry = reloaded.journal.at(-1);
  assert.equal(entry.kind, "paperwork");
  assert.equal(entry.detail, note);
  assert.equal(out.anchor, `truck-note-${entry.id}`);
  const after = E.update(reloaded, (m) => {
    m.worksheets.measurements[1].weightLb = 5400;
  });
  assert.equal(after.journal.at(-1).detail, note);
  assert.equal(F.start(after, "es", row.id).links.bill, 540000);
});
test("volume only cannot propose a weight and a fresh ticket review never picks the selected mover", () => {
  const { s, b, act, view } = ready(true);
  assert.ok(s.noPounds);
  assert.deepEqual(s.links, {});
  act("ask");
  assert.match(F.preview(s), /conversion/);
  assert.doesNotMatch(F.preview(s), /\d/);
  act("back");
  act("enter");
  assert.match(view(), /units on the original/);
  assert.doesNotMatch(view(), /Use recorded request/);
  assert.equal(F.start(b, "en", "not-in-move").stage, "stale");
  assert.equal(F.start(b, "en", b.offers[0].id).stage, "stale");
  const publicCheck = F.start(null, "es", "", true);
  assert.ok(publicCheck.same(b));
  assert.equal(publicCheck.privateMove, false);
  assert.doesNotMatch(
    U.content(V.sheet(publicCheck, b).body),
    /North|51\.47|41\.92|Dining|práctica/,
  );
});
test("reading, choosing, applying and checking are four distinct actions", () => {
  const { s, b, act, mark } = ready();
  act("enter");
  F.write(s, "gross", "799");
  act("scan", "second");
  assert.equal(s.stage, "readings");
  act("scan", "first");
  s.pasted = true;
  act("back");
  assert.equal(s.stage, "paste");
  act("language");
  assert.equal(s.lang, "en");
  const raw = "Gross 800 lb\nTare 650 lb\nNet 150 lb";
  assert.equal(act("read", "", "Net 1,O00 lb").issue.reason, "unusable");
  assert.equal(s.pasted, false);
  act("read", "", raw);
  mark("gross");
  assert.equal(s.chosen.size, 0);
  mark("tare");
  mark("printed");
  mark("printed", false);
  act("take");
  assert.deepEqual(s.values, { gross: "799", tare: "650" });
  act("addSecond");
  act("scan", "second");
  act("read", "", raw);
  mark("againPrinted");
  act("language");
  assert.equal(s.chosen.size, 0);
  mark("againPrinted");
  act("take");
  assert.equal(s.values.againPrinted, "150");
  assert.equal(s.values.printed, undefined);
  mark("samePair");
  F.write(s, "gross", "800");
  assert.ok(!s.confirmed);
  mark("samePair");
  act("run");
  assert.equal(s.result.outcome, "matches");
  act("ask");
  mark("approve");
  assert.match(F.approved(s, b), /copias/);
  F.suspend(s);
  assert.equal(F.approved(s, b), null);
  act("back");
  act("back");
  act("dropSecond");
  assert.equal(s.second, true);
  act("dropSecond", "", "", true);
  assert.equal(s.second, false);
  assert.equal(s.values.againPrinted, undefined);
  act("scan", "first");
  act("read", "", raw);
  F.suspend(s);
  assert.equal(s.candidates, null);
  assert.equal(s.target, null);
  assert.equal(s.stage, "readings");
  act("fresh", "", "", true);
  assert.equal(F.changed(s), false);
  assert.equal(s.stage, "guide");
});
test("old approvals fail closed even on same-looking replacement, stale navigation or invalid amount", () => {
  const variants = [
    ({ b }) => {
      b.selected = null;
    },
    ({ b }) => {
      b.entries.length = 0;
    },
    ({ b }) => {
      b.worksheets.measurements[0].weightLb = 4000;
    },
    ({ b }) => {
      b.worksheets.measurements.pop();
      b.worksheets.measurements.pop();
    },
    ({ b }) => {
      b.offers.shift();
    },
    ({ s }) => {
      s.values.gross = "1e9";
    },
    ({ s }) => {
      s.lang = "es";
    },
    ({ s }) => {
      s.confirmed = false;
    },
    ({ s }) => {
      F.clear(s);
    },
  ];
  for (const edit of variants)
    for (const stage of ["note", "ask"]) {
      const flow = enter(),
        { s, b, act, mark } = flow;
      act(stage);
      mark("approve");
      assert.ok(F.approved(s, b));
      assert.equal(F.approved(s, structuredClone(b)), null);
      edit(flow);
      assert.equal(F.approved(s, b), null, edit.toString());
      assert.equal(F.save(s, b).issue.reason, "reviewFirst");
    }
});
test("the 500-entry limit is atomic and a full move remains readable", () => {
  const { b, row } = ready();
  b.journal = Array.from({ length: 500 }, (_, i) =>
    E.make({ kind: "note", detail: `Practice ${i}` }),
  );
  const s = F.start(E.validate(b), "en", row.id);
  const act = (id) => F.change(s, b, id);
  act("enter");
  F.write(s, "printed", "999");
  F.mark(s, b, "samePair", true);
  act("run");
  act("note");
  F.mark(s, b, "approve", true);
  assert.equal(F.save(s, b).issue.reason, "failed");
  assert.equal(b.journal.length, 500);
  assert.equal(s.stage, "note");
  assert.equal(E.parseBook(E.serialize(b)).journal.length, 500);
});

// Normalize the generated ID and local clock only. Swift imports this exact file.
function spanishCopy() {
  const b = E.blank();
  Object.assign(b.profile, {
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Chicago",
    toState: "IL",
  });
  const s = F.start(b, "es");
  F.change(s, b, "enter");
  F.change(s, b, "addSecond");
  for (const [field, value] of Object.entries({
    gross: "13,120",
    tare: "8,150",
    printed: "5,970",
    againPrinted: "5,019.99",
    offer: "4,250",
    bill: "5,970",
  }))
    F.write(s, field, value);
  F.mark(s, b, "samePair", true);
  F.change(s, b, "run");
  F.change(s, b, "note");
  F.mark(s, b, "approve", true);
  const { next } = F.save(s, b);
  assert.equal(next.journal.length, 1);
  const [entry] = next.journal;
  entry.id = "0a08c3d9-945b-40fc-be7e-abc12adf372d";
  entry.occurredAt = "2026-12-26T20:03:04.005Z";
  return E.serialize(next);
}
test("a saved Spanish note exports unchanged for the iPhone", () => {
  const fixture = readFileSync(
    new URL("../../schemas/vectors/seattle-weight.json", import.meta.url),
    "utf8",
  );
  assert.deepEqual(JSON.parse(spanishCopy()), JSON.parse(fixture));
  assert.deepEqual(E.parseBook(spanishCopy()).journal, E.parseBook(fixture).journal);
});
