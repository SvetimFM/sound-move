import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-rental.mjs";
import * as E from "../src/engine.mjs";
import * as Locked from "../src/locked.mjs";
import * as P from "../src/pages.mjs";
import * as R from "../src/records.mjs";
import * as Rental from "../src/rentaldata.mjs";
import * as RW from "../src/rentalwords.mjs";
import { RoomVisit } from "../src/roomvisit.mjs";
import * as U from "../src/ui.mjs";
import * as W from "../src/walkthrough.mjs";
import { reopen } from "./helpers.mjs";

const read = (path) => readFileSync(new URL(`../../schemas/${path}.json`, import.meta.url), "utf8");
const apartment = read("fixtures/SeattleRentalFile/apartment");
const example = () => E.parseBook(apartment);
const before = [
  "fixtures/SeattleBook/example",
  "vectors/seattle-portable",
  "vectors/seattle-planner",
  "vectors/seattle-choices",
  "vectors/seattle-release",
  "vectors/seattle-shifts",
  "fixtures/SeattleServiceFile/seattle",
];
const secret = "Practice only 🌲 · Mudanza del café";
const privateText =
  /Gray line|Behind the shelf|Marca pequeña|c6ad2000|rental_recorded|homer.seattle\/8/i;

test("optional room descriptions allow ordinary marks in two languages and block common contacts, addresses and access codes", () => {
  const { allow, refuse } = JSON.parse(read("vectors/rental-areas"));
  assert.ok(allow.length && refuse.length > 45);
  for (const s of allow) {
    assert.equal(Rental.safeDetail(s), true, s);
    assert.equal(
      Rental.areaIssue({
        part: "walls",
        condition: "concern",
        concerns: ["other"],
        detail: s,
        hasPhoto: false,
      }),
      null,
    );
  }
  for (const s of [...refuse, "\uD800 torn", "\uDC00 spot", null, [], {}, 8]) {
    assert.equal(Rental.safeDetail(s), false);
    if (s !== null)
      assert.equal(
        Rental.areaIssue({
          part: "walls",
          condition: "blocked",
          concerns: [],
          detail: s,
          hasPhoto: false,
        }),
        "privateText",
      );
  }
});
test("a blank, an absent counter, a blocked window and a separately kept photo do not add an observation", () => {
  const b = example();
  const [{ walk: left }, { walk: right }] = b.walks;
  assert.deepEqual(Rental.summary(left), {
    observed: 2,
    concerns: 1,
    blocked: 1,
    absent: 1,
    photos: 1,
    open: ["ceiling", "doors", "water", "appliances", "fixtures", "furniture", "other"],
  });
  assert.equal(right.observedOn, null);
  assert.equal(Rental.summary(right).open.length, 10);
  const empty = { ...left, areas: [] };
  assert.equal(Rental.issue(empty, E.validDay), "pickArea");
  const clear = { part: "floor", condition: "clear", concerns: [], detail: null, hasPhoto: false };
  const blocked = { ...clear, condition: "blocked", hasPhoto: true };
  const concern = { ...clear, condition: "concern" };
  assert.equal(Rental.summary({ areas: [blocked] }).observed, 0);
  assert.equal(Rental.areaIssue(concern), "pickConcern");
  assert.equal(Rental.areaIssue({ ...concern, concerns: ["mark", "other"] }), "describe");
  assert.equal(Rental.areaIssue({ ...blocked, concerns: ["mark"] }), "badRecord");
  const all = {
    ...right,
    number: 40,
    areas: Rental.choices.part.map((part) => ({
      ...concern,
      part,
      concerns: Rental.choices.concerns,
      detail: "Beside the door",
      hasPhoto: true,
    })),
  };
  assert.equal(Rental.issue(all, E.validDay), null);
  assert.equal(Rental.summary(all).concerns, 11);
  assert.deepEqual(Rental.summary(all).open, []);
});

test("rejected files share the same cases with native and do not report a pasted private value", () => {
  const rejected = JSON.parse(read("vectors/rental-rejections"));
  assert.ok(rejected.length >= 56);
  for (const [path, ...values] of rejected) {
    const obj = JSON.parse(apartment);
    const chain = path.split(".");
    const key = chain.pop();
    const owner = chain.reduce((o, k) => o[k], obj);
    if (values.length) owner[key] = values[0];
    else delete owner[key];
    assert.throws(
      () => E.parseBook(JSON.stringify(obj)),
      (e) => !privateText.test(e.message) && !/12345|First Ave|Calle Roja/.test(e.message),
      path,
    );
  }
  assert.throws(() => E.parseBook(apartment.replace('"home":', '"\\u0068ome":"entering","home":')));
  const b = example();
  const visit = b.walks[0].walk;
  const full = E.update(b, (n) => {
    while (n.walks.length < Rental.maximum) n.walks.push(E.make({ walk: visit }));
  });
  assert.equal(reopen(full).walks.length, 100);
  assert.throws(() => E.update(full, (n) => n.walks.push(E.make({ walk: visit }))));
  assert.equal(full.walks.length, 100);
});

test("older files retain the simplest format when the last room leaves", async () => {
  const b = example();
  const kept = await Locked.unlock(
    Locked.inspect(new TextEncoder().encode(read("vectors/seattle-rental-locked"))),
    secret,
  );
  assert.deepEqual(b, kept);
  assert.deepEqual(JSON.parse(E.serialize(b)), JSON.parse(apartment));
  for (const [index, path] of before.entries()) {
    const earlier = E.parseBook(read(path));
    const stored = E.serialize(earlier);
    assert.equal(JSON.parse(stored).format, `homer.seattle/${index + 1}`);
    const next = E.update(earlier, (n) => {
      n.walks = b.walks;
    });
    assert.equal(JSON.parse(E.serialize(next)).format, R.INSPECTIONS);
    assert.deepEqual(reopen(next), next);
    const reverted = E.update(next, (n) => {
      delete n.walks;
    });
    assert.equal(E.serialize(reverted), stored);
    assert.equal(E.serialize(earlier), stored);
    assert.deepEqual(E.issues(earlier), E.issues(next));
    assert.deepEqual(E.tasks(earlier), E.tasks(next));
    assert.deepEqual(E.conflicts(earlier), E.conflicts(next));
    if ([0, 6].includes(index)) {
      const protectedFile = await Locked.protect(next, secret, secret);
      assert.doesNotMatch(new TextDecoder().decode(protectedFile), privateText);
      assert.deepEqual(await Locked.unlock(Locked.inspect(protectedFile), secret), next);
    }
  }
});
test("a room never enters mover paperwork, loss records or even the detailed moving schedule", () => {
  for (const path of before) {
    const base = E.parseBook(read(path));
    const b = E.update(base, (n) => {
      n.walks = example().walks;
    });
    for (const key of ["blank", "plan", "money", "truck", "movers", "labels", "costs"]) {
      const options = key === "labels" ? "detail" : { notes: true };
      const render = (book) => U.content(P.paper(book, key, options));
      assert.doesNotMatch(render(b), privateText);
      assert.equal(render(base), render(b));
    }
    for (const issue of E.issues(b).filter((i) => i.state !== "resolved")) {
      const draft = E.draft(b, issue, {
        includeNotes: true,
        includePayments: true,
        includeLoss: true,
      });
      assert.doesNotMatch(JSON.stringify(draft), privateText);
    }
    assert.doesNotMatch(E.calendar(b), privateText);
  }
});

test("the phone and the offline guide use the same labels, direct questions and exact one-room reports", () => {
  assert.equal(readFileSync(destination, "utf8"), source());
  const cases = JSON.parse(read("vectors/rental-guidance"));
  assert.equal(cases.length, 16);
  for (const r of cases) {
    const answer = W.guidance(r);
    assert.equal(answer.script, r.script);
    assert.deepEqual(answer.steps, r.steps);
    for (const lang of ["en", "es"]) {
      const question = W.text(answer.script, lang);
      assert.match(question, /\?$/);
      assert.ok(question.length < 161);
      assert.doesNotMatch(question, /\d|http|Gray|Marca/);
    }
  }
  const reports = [];
  for (const { walk } of example().walks) {
    for (const lang of ["en", "es"]) {
      const base = W.report(walk, lang);
      const detailed = W.report(walk, lang, { include: true });
      const sample = W.report(walk, lang, { demo: true });
      assert.equal(sample, `${W.text("demoWarning", lang)}\n${base}`);
      assert.doesNotMatch(base, privateText);
      for (const a of walk.areas) if (a.detail) assert.ok(detailed.includes(a.detail));
      for (const s of [base, detailed]) {
        assert.doesNotMatch(s, /Seattle|Washington|Bellevue|a0300000|llaves|keys|service|deposit/i);
        assert.ok(!s.includes(W.label("checklist", walk.checklist, lang)));
      }
      reports.push(base, detailed);
    }
  }
  assert.deepEqual(reports, JSON.parse(read("vectors/rental-reports")));
});
test("local advice is specific to the selected home in all 480 combinations", () => {
  let count = 0;
  const sample = example().walks[0].walk;
  for (const home of Rental.choices.home)
    for (const region of Rental.choices.region)
      for (const deposit of Rental.choices.deposit)
        for (const checklist of Rental.choices.checklist)
          for (const keys of Rental.choices.keys) {
            const local = region === "washington" || region === "seattle";
            const answers = { home, region, deposit, checklist, keys };
            const r = W.guidance(answers);
            assert.equal(r.sources.includes("sourceCity"), region === "seattle");
            assert.equal(r.context.includes("helpCity"), region === "seattle");
            assert.equal(
              r.context.includes("waReturn"),
              local && deposit !== "no" && home === "leaving",
            );
            assert.equal(r.context.includes("waChecklist"), local && deposit !== "no");
            assert.equal(
              r.steps.includes("needFreeCopy"),
              local && deposit !== "no" && checklist === "lost",
            );
            assert.equal(r.sources.length > 0, local);
            for (const k of r.sources)
              assert.match(RW.links[k], /^https:\/\/(app\.leg\.wa\.gov|(?:www\.)?seattle\.gov)\//);
            assert.equal(r.steps.length, 3);
            assert.equal(new Set(r.steps).size, 3);
            for (const k of [...r.sources, ...r.steps, ...r.context, r.script])
              assert.ok(Object.hasOwn(RW.words, k));
            assert.deepEqual(W.guidance({ ...sample, ...answers }), r);
            count++;
          }
  assert.equal(count, 480);
});

test("a stale or repeated confirmation cannot cross into a different move or change its home", () => {
  const make = (b) => {
    const d = new RoomVisit(b);
    d.turn("home", "entering", b);
    d.input("region", "washington");
    d.turn("room", "", b);
    d.input("room", "bedroom");
    d.input("number", "2");
    d.turn("area", "windows", b);
    d.turn("condition", "concern", b);
    d.input("concerns", "mark", true);
    d.input("detail", "Dent by the frame");
    d.turn("keep", "", b);
    d.turn("review", "", b);
    assert.equal(d.step, "review");
    return d;
  };
  const b = E.parseBook(read(before[0]));
  const d = make(b);
  const identical = reopen(b);
  assert.equal(JSON.stringify(d), undefined);
  assert.throws(() => d.turn("save", "", identical), /homes changed/);
  const other = E.update(b, (n) => {
    n.profile.fromCity = "Renton";
  });
  assert.throws(() => d.turn("save", "", other), /homes changed/);
  const edited = structuredClone(b);
  const changed = make(edited);
  edited.profile.toCity = "Kent";
  assert.throws(() => changed.turn("save", "", edited), /homes changed/);
  const invalid = make(b);
  invalid.walk.areas[0].detail = "A different note";
  assert.throws(() => invalid.turn("save", "", b), /homes changed/);
  assert.equal(b.walks, undefined);
  const saved = d.turn("save", "", b);
  assert.equal(saved.next.walks.length, 1);
  assert.throws(() => d.turn("save", "", b), /homes changed/);
  const row = saved.visit;
  row.turn("report", "", saved.next);
  row.input("includeText", "", true);
  assert.match(row.printed(saved.next), /Dent by/);
  assert.throws(() => row.printed(b), /homes changed/);
  row.turn("back", "", saved.next);
  assert.throws(() => row.turn("remove", "", reopen(saved.next), () => true), /homes changed/);
  const gone = row.turn("remove", "", saved.next, () => true);
  assert.equal(E.serialize(gone.next), E.serialize(b));
  assert.throws(() => row.turn("remove", "", saved.next, () => true), /homes changed/);
});
test("the resident must explicitly discard an edited area, change a finding or leave a draft", () => {
  const d = new RoomVisit();
  const turn = (id, key = "", confirmed = false) => d.turn(id, key, null, () => confirmed);
  turn("home", "leaving");
  turn("room");
  turn("area", "floor");
  assert.throws(() => turn("keep"), /Choose what/);
  turn("condition", "concern");
  d.input("concerns", "other", true);
  assert.throws(() => turn("keep"), /Describe the other/);
  d.input("detail", "New mark by window");
  d.input("hasPhoto", "", true);
  assert.equal(d.changed, true);
  turn("condition", "absent");
  assert.equal(d.area.condition, "concern");
  turn("back");
  assert.equal(d.step, "area");
  turn("keep");
  turn("area", "floor");
  turn("condition", "absent", true);
  assert.deepEqual(d.area, {
    part: "floor",
    condition: "absent",
    concerns: [],
    detail: null,
    hasPhoto: false,
  });
  turn("back", "", true);
  assert.equal(d.walk.areas[0].detail, "New mark by window");
  turn("area", "floor");
  turn("clear");
  assert.equal(d.walk.areas.length, 1);
  turn("clear", "", true);
  assert.equal(d.walk.areas.length, 0);
  d.input("observedOn", "2028-02-29");
  turn("back");
  turn("back");
  assert.equal(d.step, "guide");
  assert.equal(d.walk.observedOn, "2028-02-29");
  turn("back", "", true);
  turn("home", "entering");
  assert.deepEqual(d.walk, W.begin("entering"));
});
