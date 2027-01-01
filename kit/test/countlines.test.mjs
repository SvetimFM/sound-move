import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { renderSwift, renderTS, swift, ts } from "../make-countlines.mjs";
import * as C from "../src/countlines.mjs";

test("native and gateway count rules stay in sync with the offline list", () => {
  assert.equal(readFileSync(swift, "utf8"), renderSwift());
  assert.equal(readFileSync(ts, "utf8"), renderTS());
});
test("every supported citation can be read without a network connection", () => {
  const samples = JSON.parse(
    readFileSync(
      new URL("../../schemas/vectors/inventory-citations.json", import.meta.url),
      "utf8",
    ),
  );
  let count = 0;
  for (const { rows, expected } of samples) {
    for (const [index, item] of rows.entries()) {
      if (!expected[index]) continue;
      const row = C.row(item.span.quote);
      assert.equal(row?.count, item.quantity, item.span.quote);
      assert.equal(row?.label.toLowerCase(), item.description.toLowerCase(), item.span.quote);
      count++;
    }
  }
  assert.ok(count >= 65);
});
test("plural matching never erases the object's identity", () => {
  for (const [one, many] of C.pairs) assert.equal(C.key(one), C.key(many));
  for (const [left, right] of [
    ["Headboard", "Box spring"],
    ["Treadmill", "Exercise bike"],
    ["Loveseat", "Sofa"],
    ["TV stand", "TV"],
    ["Large table", "Small tables"],
    ["King mattress", "Twin mattress"],
    ["chair", "office chairs"],
    ["Totes", "boxes"],
    ["Mesa", "Table"],
    ["Mesa", "mesita"],
  ])
    assert.notEqual(C.key(left), C.key(right));
});
