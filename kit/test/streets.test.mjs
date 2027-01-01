import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-streets.mjs";
import * as S from "../src/streets.mjs";

const { paths, minutes } = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/seattle-curb.json", import.meta.url)),
);
test("the native vocabulary and links follow the city worksheet in both languages", () => {
  assert.equal(source(), readFileSync(destination, "utf8"));
  for (const [en, es] of Object.values(S.words)) assert.ok(en && es && en !== es);
  for (const url of Object.values(S.sites))
    assert.ok(/^https:\/\/(www\.)?(seattle\.gov|seattlegov\.zendesk\.com)\//.test(url));
});
test("all 75 site, equipment and city decisions use the correct path", () => {
  assert.equal(paths.length, 75);
  assert.equal(new Set(paths.map((row) => row.path)).size, Object.keys(S.plans).length);
  for (const row of paths) {
    assert.equal(S.path(row), row.path);
    const plan = S.plans[row.path];
    assert.equal(plan.clock ?? null, row.clock);
    if (row.city !== "inside" || !["paid", "unpaid"].includes(row.space))
      assert.equal(plan.clock, undefined);
    if (row.space === "paid") assert.ok(!plan.steps.includes("freeSigns"));
    if (row.equipment === "car") assert.ok(!plan.steps.includes("permitTruck"));
    for (const k of plan.calls) assert.match(S.numbers[k], /^206-684-/);
  }
  assert.equal(S.path({}), "unsureCity");
  assert.equal(S.path({ city: "inside", equipment: "pickup", space: "paid" }), "ask");
});
test("elapsed Seattle hours and all-day notice checks match an independent calendar", () => {
  assert.equal(minutes.length, 27);
  for (const row of minutes) {
    const date = new Date(`${row.day}T12:00:00Z`);
    date.setUTCDate(date.getUTCDate() + S.noticeOffset(row.day));
    assert.equal(date.toISOString().slice(0, 10), row.reminder);
    for (const clock of ["zone", "easels", "box"]) {
      if (!row.instant) {
        assert.deepEqual(S.timing(clock, row.day, row.time), { status: "clockError" });
        continue;
      }
      for (const [seconds, status] of [
        [259201, null],
        [259200, "tight"],
        [259199, "tight"],
        [86401, "tight"],
        [86400, "callNow"],
        [86399, "callNow"],
        [1, "callNow"],
        [0, "passed"],
        [-1, "passed"],
      ]) {
        const result = S.timing(clock, row.day, row.time, (row.instant - seconds) * 1000);
        assert.deepEqual(result, {
          status: clock === "zone" && status === "tight" ? null : status,
          localStart: `${row.day} ${row.time}`,
          postTarget: clock === "zone" ? null : row.post,
          application: row.application,
        });
      }
    }
  }
});
test("unconfirmed and invalid times cannot produce dates", () => {
  assert.deepEqual(S.timing("zone", "", ""), { status: "datesOpen" });
  assert.equal(S.timing(null, "2027-04-25", "08:00"), null);
  for (const day of ["2027-02-29", "", "2027-00-00", "foo", "2200-04-04", "2027-1-11"])
    assert.equal(S.timing("zone", day, "08:00").status, "clockError");
  for (const time of ["", "1:02", "24:00", "00:60", "01:02:03", "०८:००", "08:01 ", "08-00"])
    assert.equal(S.timing("box", "2027-06-01", time).status, "clockError");
});
