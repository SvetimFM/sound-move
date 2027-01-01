import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-paperwork.mjs";
import * as Reading from "../src/reading.mjs";

const { readings, comparisons } = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/agreement-terms.json", import.meta.url)),
);
test("native labels, month rules and fine-print cues stay in sync", () => {
  assert.equal(readFileSync(destination, "utf8"), source());
});
function values(t) {
  const data = {};
  for (const key of Object.keys(Reading.fields)) {
    const value = t[key];
    if (value === null || value === false || value === "" || value === "unknown") continue;
    if (value.earliestOn) data[key] = [value.earliestOn, value.latestOn].join("/");
    else data[key] = String(value.amountCents ?? value);
  }
  return data;
}
test("75 shared readings never fill an uncertain field with a guess", () => {
  assert.ok(readings.length >= 75);
  for (const { title, text, fields, unresolved, topics } of readings) {
    const result = Reading.read(text);
    assert.deepEqual(values(result.terms), fields, title);
    assert.deepEqual(result.unresolved, unresolved, title);
    if (topics)
      assert.deepEqual(
        result.sections.map((x) => x.topic),
        topics,
        title,
      );
    assert.equal(result.hints.filter((h) => h.used).length, Object.keys(fields).length, title);
    assert.ok(!result.terms.written && !result.terms.surveyed && !result.terms.blankFields);
  }
});
test("focus on at most three priorities and keep questions specific to the versions", () => {
  assert.ok(comparisons.length >= 20);
  for (const {
    title,
    previous,
    next,
    today,
    cents,
    pickup,
    delivery,
    status,
    priorities,
  } of comparisons) {
    const reading = Reading.read(next);
    const result = Reading.compare(
      previous ? Reading.read(previous).terms : null,
      reading.terms,
      today,
      reading,
    );
    assert.deepEqual(
      result.priorities.map((x) => x.topic),
      priorities,
      title,
    );
    assert.equal(result.cents, cents, title);
    assert.equal(result.pickup, pickup, title);
    assert.equal(result.delivery, delivery, title);
    assert.equal(result.status, status, title);
    assert.doesNotMatch(
      result.request,
      /Example|HG000729|No extra charge is included|no shuttle fee/i,
    );
    if (title === "Product journey") {
      for (const detail of [
        "$4,850.00",
        "$5,220.00",
        "2027-06-17",
        "2027-06-19",
        "2027-06-25",
        "2027-07-02",
        "2027-06-10",
      ]) {
        assert.ok(result.request.includes(detail), detail);
      }
      assert.match(result.priorities[0].reason, /\$370\.00 higher/);
      assert.match(result.priorities[1].reason, /7 days later/);
    }
  }
});
test("line numbering, repeated passages, limits and local privacy", () => {
  const input = [
    "Gate code 4152, shuttle fee. Call 206-555-0123",
    "x".repeat(4097),
    ...Array(40).fill("No extra charge or arbitration."),
  ].join("\r\n");
  const parsed = Reading.read(input);
  assert.equal(parsed.skipped, 1);
  const extra = parsed.sections.find((row) => row.topic === "extras");
  assert.equal(extra.count, 41);
  assert.equal(extra.passages.length, 3);
  assert.deepEqual(extra.passages[0], { line: 1, excerpt: null });
  assert.equal(extra.passages[2].line, 4);
  assert.doesNotMatch(JSON.stringify(parsed), /4152|0123/);
  assert.throws(() => Reading.read("😀".repeat(50001)), /200 KB/);
  assert.throws(() => Reading.read("  \n "));
});
