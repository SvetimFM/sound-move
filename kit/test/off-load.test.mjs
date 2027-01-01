import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Claims from "../src/claims.mjs";
import * as E from "../src/engine.mjs";
import * as Locked from "../src/locked.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { apply } from "./helpers.mjs";
import { offLoadExample } from "./off-load.mjs";

const fixture = (suffix = "") =>
  new Uint8Array(
    readFileSync(new URL(`../../schemas/vectors/seattle-off-load${suffix}.json`, import.meta.url)),
  );
test("the iPhone rehearsal can be recreated with the same guide forms, including both pickup corrections", () => {
  const b = E.parseBytes(fixture());
  assert.equal(E.serialize(b), offLoadExample());
  for (const home of ["old", "new"]) {
    const stop = E.utilityStop(b, home);
    assert.equal(stop.date, home === "new" ? "2027-04-19" : "2027-04-22");
    assert.ok(b.done.includes(`services-${home}`));
    assert.ok(b.done.includes(`booking-${stop.bookingID}`));
  }
  assert.deepEqual(
    b.separate.map((r) => r.choice),
    ["shipment", "shipment", "here", "apart", "here", "here"],
  );
  assert.notEqual(b.separate[0].pickupId, b.separate[1].pickupId);
  assert.equal(b.separate[0].subjectId, b.separate[1].subjectId);
  const {
    total,
    loaded,
    received,
    missing,
    damaged,
    unchecked,
    held,
    personal,
    separateConflicts,
  } = E.cargo(b);
  assert.deepEqual(
    [total, loaded, received, missing, damaged, unchecked, held, personal, separateConflicts],
    [6, 4, 3, 2, 2, 1, 4, 3, 1],
  );
  const home = E.home(b);
  assert.deepEqual([home.pieces, home.boxes, home.care.length], [2, 1, 1]);
  assert.equal(home.care[0].latest.room, "Reading room");
  assert.equal(home.care[0].latest.careOn, "2028-02-29");
  assert.equal(E.home(b, "Photo studio").found, 0);
  assert.doesNotMatch(E.calendar(b), /Photo studio|Reading room|Camera|Lamps/i);
  const rug = E.issues(b).find((i) => i.line?.item.label === "Rug");
  assert.equal(rug.state, "submitted");
  assert.equal(
    Claims.start(b).sources.some((s) => s.id === rug.id),
    false,
  );
  const reconsidered = apply(b, "issue", { state: "open", amount: "94.32" }, rug.id);
  assert.equal(Claims.start(reconsidered).sources.find((s) => s.id === rug.id)?.blocked, true);
  const view = U.content(P.openPreview(b, false, false));
  assert.match(view, /Pickup and delivery disagree/);
  assert.match(view, /Brought home separately[^0-9]*3/);
  assert.match(view, /Off the load[^0-9]*4/);
  assert.doesNotMatch(view, /Photo studio|Reading room|Camera|Lamps/);
});

test("a password-protected rehearsal opens the same move on both clients", async () => {
  const b = await Locked.unlock(
    Locked.inspect(fixture("-locked")),
    "Test only - lamps in the reading room",
  );
  assert.equal(E.serialize(b), offLoadExample());
});
