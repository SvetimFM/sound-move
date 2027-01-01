import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-lists.mjs";
import * as Lists from "../src/lists.mjs";

const table = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/room-lists.json", import.meta.url)),
);
test("the phone uses the same vocabulary, examples, limits and recovery text", () => {
  assert.equal(readFileSync(destination, "utf8"), source());
});
test("lists and spreadsheet cells from varied sources preserve line numbers and decisions", () => {
  for (const row of table.good) assert.deepEqual(Lists.parse(row.source, row), row.rows);
});
test("reject a malformed row without repeating its contents", () => {
  const failures = [];
  for (const row of table.bad) {
    try {
      Lists.parse(row.source, row);
      failures.push([row.source, row.code, "accepted"]);
    } catch (error) {
      if (error.code !== row.code || error.line !== row.line)
        failures.push([row.source, row.code, error.code, error.line]);
      assert.ok(error instanceof Lists.ListError);
      assert.ok(!error.message.includes("3444"));
    }
  }
  assert.deepEqual(failures, []);
});
test("bytes, line count and selected file decoding are bounded separately", () => {
  const parse = (source) => Lists.parse(source, { room: "Den" });
  const bad = (source, code) => assert.throws(() => parse(source), { code });
  assert.equal(parse("Book\n".repeat(300)).length, 300);
  bad("Book\n".repeat(301), "rows");
  bad("a".repeat(2049), "long");
  const full = `Sofá\n${"\n".repeat(Lists.limit - 6)}`;
  assert.equal(parse(full)[0].label, "Sofá");
  bad(`${full}\n`, "size");
  assert.equal(Lists.decode(new TextEncoder().encode(full)), full);
  assert.throws(() => Lists.decode(Uint8Array.of(0x80)), { code: "encoding" });
  assert.throws(() => Lists.decode(new Uint8Array(Lists.limit + 1)), { code: "size" });
  bad("Cabinet\n🏠\u0000Desk", "privateText");
});

test("keep a leading number or x word in a literal name until the person marks the count", () => {
  const parse = (text) => Lists.parse(text, { room: "Entry" })[0];
  for (const name of [
    "Xbox controllers",
    "Xylophones",
    "XL shirts",
    "X-ray prints",
    "xilófonos",
    "XLR cables",
  ]) {
    const literal = parse(`12 ${name}`);
    assert.equal(literal.quantity, 1);
    assert.equal(literal.label, `12 ${name}`);
    assert.equal(Lists.countHint(literal), Lists.numberHint);
    assert.equal(Lists.countHint({ ...literal, type: "box" }), "");
    for (const spacer of [" ", "\u00A0", "\u2007", "\u202F", "\u2009"]) {
      for (const marker of ["x", "X", "×"]) {
        const row = parse(`12${spacer}${marker}${spacer}${name}`);
        assert.equal(row.quantity, 12);
        assert.equal(row.label, name);
        assert.equal(Lists.countHint(row), "");
        const d = parse(`8${spacer}${marker}${spacer}10 rug`);
        assert.equal(d.quantity, 1);
        assert.equal(d.label, `8${spacer}${marker}${spacer}10 rug`);
      }
    }
  }
});

test("a glued x cannot cover an access code in a new name or a later edit", () => {
  for (const value of [
    "2xGate code 7163",
    "2 xAlarm code 7163",
    "12 XDoor code 7163",
    "8 xAccess 7163",
    "2 xGate PIN",
    "2 × Gate code 7163",
  ]) {
    for (const run of [
      () => Lists.parse(`Lamp\n${value}`, { room: "Hall" }),
      () => Lists.parse(`Item,Qty\n${value},2`, { room: "Hall" }),
      () => Lists.validate({ ...Lists.parse("Lamp", { room: "Hall" })[0], label: value, line: 2 }),
    ])
      assert.throws(
        run,
        (e) =>
          e.line === 2 &&
          ["privateText", "twoCounts"].includes(e.code) &&
          !e.message.includes("7163"),
      );
  }
});
