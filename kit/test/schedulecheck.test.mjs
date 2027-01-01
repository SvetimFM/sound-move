import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, gatewayFile, gatewaySource, source } from "../make-schedulecheck.mjs";
import * as Agreement from "../src/agreement.mjs";
import * as E from "../src/engine.mjs";
import * as Reading from "../src/reading.mjs";
import * as Schedule from "../src/schedulecheck.mjs";
import * as U from "../src/ui.mjs";

const rows = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/schedule-context.json", import.meta.url)),
);
test("date mentions on either side can withdraw individual suggestions without proposing replacements", () => {
  assert.equal(source(), readFileSync(destination, "utf8"));
  assert.equal(gatewaySource(), readFileSync(gatewayFile, "utf8"));
  const offers = rows.filter((r) => ["move", "agreement"].includes(r.scope));
  assert.ok(offers.length >= 293);
  for (const { body, fields, blocked, line } of offers) {
    const result = Reading.read(body);
    for (const field of fields) {
      const ok = !blocked.includes(field);
      assert.equal(!!result.terms[field], ok, body);
      assert.equal(result.unresolved.includes(field), !ok, body);
      assert.equal(
        result.hints.some((h) => h.field === field && h.used),
        ok,
        body,
      );
    }
    assert.deepEqual(
      result.dateIssues.map((i) => i.field),
      blocked,
      body,
    );
    for (const issue of result.dateIssues) {
      assert.equal(issue.line, line, body);
      assert.ok(issue.anchor !== issue.line);
      assert.ok(!issue.limited);
    }
    assert.doesNotMatch(JSON.stringify(result.dateIssues), /479055|[A-Z][a-z]+ [0-9]+, 20[0-9]{2}/);
  }
});
test("one warning can leave a clear delivery and price in the form and keep gate details out", () => {
  const read = Reading.read(
    "Company: North Example\nTotal: $800\nPickup: 2028-02-29\nDelivery: 2028-03-07\nRecogida cancelada. Gate code 479055",
  );
  assert.equal(read.terms.pickup, null);
  assert.equal(read.terms.delivery.earliestOn, "2028-03-07");
  assert.equal(read.terms.total.amountCents, 80000);
  const html = U.content(Agreement.suggestions(read));
  assert.match(html, /Compare lines 3 and 5/);
  assert.doesNotMatch(html, /479055/);
  const noLabel = Reading.read("Pickup moved to March 2, 2028");
  assert.equal(noLabel.terms.pickup, null);
  assert.deepEqual(noLabel.dateIssues, []);
  assert.ok(!Reading.read("Pickup: 2028-02-29\nor March 1").hints.some((h) => h.used));
  const b = E.blank();
  assert.equal(E.dates(b).pickup, null);
});
test("bounded date checks withdraw a day if relevant lines could not all be inspected", () => {
  const check = (text) =>
    Schedule.scan(`Pickup: 2028-02-29\n${text}`, [{ field: "pickup", line: 1 }]);
  assert.ok(check("x".repeat(4097))[0].limited);
  assert.ok(check("!\n".repeat(16500))[0].limited);
  assert.ok(check("x".repeat(4096)).length === 0);
  assert.equal(check(`${"Call before pickup\n".repeat(6000)}Pickup canceled`)[0].line, 6002);
  const many = check("Pickup moved\n".repeat(3000));
  assert.equal(many.length, 1);
  assert.equal(many[0].count, 3000);
  assert.doesNotMatch(JSON.stringify(many), /Pickup moved/);
});
