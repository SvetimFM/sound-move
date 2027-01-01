import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as L from "../src/labels.mjs";
import * as P from "../src/pages.mjs";
import * as X from "../src/planning.mjs";
import * as Z from "../src/prices.mjs";
import * as W from "../src/rates.mjs";
import * as U from "../src/ui.mjs";
import { familyMove } from "./family.mjs";
import { apply, reopen, sheet, show } from "./helpers.mjs";

const reference = readFileSync(
  new URL("../../schemas/vectors/seattle-planner.json", import.meta.url),
);
const sample = readFileSync(new URL("../samples/family.json", import.meta.url));
const approvals = {
  ...Object.fromEntries(Object.keys(W.AREAS).map((key) => [key, true])),
  aligned: true,
};
test("a public fictional sample and the SQLite test copy use the same browser handlers in any time zone", () => {
  for (const [file, flag] of [
    [sample, true],
    [reference, false],
  ]) {
    const raw = familyMove(flag);
    assert.deepEqual(JSON.parse(raw), JSON.parse(file));
    const b = E.parseBytes(file);
    assert.equal(b.demo, flag);
    assert.equal(E.serialize(b), raw);
    assert.doesNotMatch(raw, /555-0133|555-0144/);
    const preview = U.content(P.openPreview(b, true, true));
    for (const token of [
      "Seattle",
      "Tacoma",
      "2028",
      "Recheck imported prices",
      "office you called disputed",
      "phone differs",
      "unsaved changes",
      "$235.99",
      "Sticker lists",
      "Still open",
    ])
      assert.ok(preview.includes(token), token);
    assert.equal(preview.includes("Fictional example"), flag);
    assert.doesNotMatch(preview, /Dining chairs|B003|Trace and repair|Comedor/);
    assert.equal(E.handoff(b).concerns.length, 2);
    assert.equal(E.issues(b).length, 2);
    const load = E.cargo(b);
    assert.deepEqual(
      [load.total, load.loaded, load.received, load.damaged, load.missing, load.unchecked],
      [7, 6, 4, 1, 2, 1],
    );
    assert.equal(L.find(b, "B-003"), b.items[0].id);
    assert.equal(L.find(b, "B-03"), b.items[1].id);
    assert.equal(X.schedule(b).length, 2);
    assert.equal(X.related(b, E.chosen(b))[0].profile.name, "Example North");
    const i = E.issues(b).find((i) => i.kind === "missing");
    assert.match(E.draft(b, i).text, /\$384\.33/);
    assert.match(E.draft(b, i, { includeLoss: true }).text, /\$299\.22/);
    assert.doesNotMatch(E.draft(b, i).text, /split leg|299\.22|B003/);
    const [full, rental] = Z.costs(b);
    assert.deepEqual(W.total(rental.sheet.lines), [75134, 125012]);
    assert.equal(Z.review(b, rental).cents, null);
    assert.equal(Z.review(b, full).paid, 22855);
    assert.equal(Z.compare(b, full.id, rental.id).difference, null);
    assert.throws(() => sheet("coverage", b, rental.id));
    for (const section of [
      "plan",
      "movers",
      "companies",
      "items",
      "truck",
      "issues",
      "money",
      "transport",
      "costs",
    ]) {
      const html = show(b, section);
      assert.doesNotMatch(html, /undefined|\[object Object\]|NaN/);
      assert.ok(html.includes("Homer"));
    }
  }
});
test("an imported option must be reviewed locally even with all eight checks marked. A new check cannot authenticate a different offer", () => {
  let b = E.parseBytes(reference);
  const [full, rental] = Z.costs(b);
  assert.equal(rental.sheet.checked.length, 8);
  const rate = { title: rental.sheet.title, method: rental.sheet.method };
  assert.throws(() => apply(b, "costOption", rate, rental.id));
  b = apply(b, "costOption", { ...rate, again: true }, rental.id);
  const fresh = Z.costs(b)[1];
  assert.equal(fresh.sheet.checked.length, 0);
  assert.deepEqual(Z.review(b, fresh).cents, [75134, 125012]);
  assert.equal(Z.review(b, fresh).comparable, null);
  b = apply(b, "coverage", approvals, fresh.id);
  assert.deepEqual(Z.review(b, Z.row(b, fresh.id)).comparable, [75134, 125012]);
  assert.equal(Z.review(b, Z.row(b, full.id)).cents, null);
  b = apply(
    b,
    "costOption",
    {
      title: full.sheet.title,
      method: "professional",
      offerId: b.selected,
      [`booking-${b.worksheets.reservations[0].id}`]: true,
      again: true,
    },
    full.id,
  );
  const confirmed = Z.costs(b)[0];
  assert.deepEqual(Z.review(b, confirmed).cents, [205401, 207127]);
  b = apply(b, "coverage", approvals, confirmed.id);
  assert.equal(Z.compare(b, fresh.id, confirmed.id).difference, null);
  assert.match(Z.review(b, confirmed).gaps.join(" "), /disputed/);
  const reopened = reopen(b);
  assert.equal(Z.review(reopened, Z.row(reopened, fresh.id)).cents, null);
});
test("invalid UTF-8, forged local fields, oversize files and duplicate keys never become open moves", () => {
  const raw = reference.toString("utf8");
  assert.throws(() => E.parseBytes(reference.subarray(0, 0)));
  assert.throws(() => E.parseBytes(new Uint8Array(E.LIMIT + 1)), /3 MB/);
  const invalid = Uint8Array.from(reference);
  invalid[raw.indexOf("Seattle")] = 0xff;
  assert.throws(() => E.parseBytes(invalid), /UTF-8/);
  for (const change of [
    raw.replace('"planning":', String.raw`"pla\u006ening": null, "planning":`),
    raw.replace('"demo": false', '"demo": false, "fromFile": false'),
    raw.replace('"checked": []', '"checked": [], "verified": true'),
    raw.replace('"surveyOn": null,', ""),
    raw.replace('"quantity": 6', '"quantity": 5'),
    raw.replace('"B03"', '"B003"'),
  ]) {
    assert.notEqual(raw, change);
    assert.throws(() => E.parseBook(change));
  }
  const edited = JSON.parse(raw);
  edited.worksheets.calls[0].inquiry = {
    ...edited.worksheets.calls[0].inquiry,
    phone: "same",
    callback: "confirmed",
  };
  const forged = E.parseBook(JSON.stringify(edited));
  const review = E.authority(
    forged,
    E.chosen(forged),
    "company",
    new Date(forged.checks[0].occurredAt),
  );
  assert.ok(review.fromFile && !review.current);
  assert.match(review.gaps.join(" "), /imported/);
});
