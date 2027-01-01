import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";

import * as H from "../src/home.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { apply, guide, reopen, sheet, show } from "./helpers.mjs";

test("a new room, prior home details and a generic reminder survive closing and reopening", () => {
  let b = guide();
  const item = b.items[1];
  assert.equal(E.home(b).settled.length, 1);
  for (const name of ["Oak table", "nook", "Item 02", "DINING ROOM"])
    assert.equal(E.home(b, name).found, 1);
  for (const name of ["Mugs", "Stool", "Kitchen"]) assert.equal(E.home(b, name).found, 0);
  b = apply(b, "placement", { room: "Café corner", careOn: "2028-02-29" }, item.id);
  b = reopen(apply(b, "stage", { stage: "closed" }));
  const household = E.home(b, "CAFE");
  assert.equal(household.groups[0].room, "Café corner");
  assert.equal(household.groups[0].items[0].history.length, 2);
  assert.equal(household.groups[0].items[0].item.room, "Dining room");
  assert.equal(household.care.length, 1);
  assert.ok(show(b, "items").includes("Earlier rooms"));
  assert.ok(show(b, "items").includes("Original moving list"));
  const ics = E.calendar(b);
  assert.ok(
    ics.includes("Home care reminder") &&
      ics.includes("DTSTART;VALUE=DATE:20280229") &&
      ics.includes("DTEND;VALUE=DATE:20280301"),
  );
  assert.doesNotMatch(ics, /Oak table|Dining nook|Café corner|20270328/);
  const labels = U.content(P.paper(b, "labels", "detail"));
  assert.doesNotMatch(labels, /Café corner|Dining nook/);
  assert.match(labels, /Dining room/);
  assert.doesNotMatch(U.content(P.paper(b, "plan")), /Oak table|Café corner|Dining nook/);
  b = reopen(apply(b, "stage", { stage: "delivery" }));
  assert.equal(E.home(b).care.length, 1);
  b = apply(b, "placement", { room: "Family room" }, item.id);
  assert.equal(E.home(b).care.length, 0);
  assert.ok(!E.calendar(b).includes("Home care reminder"));
  assert.equal(E.home(b).settled[0].history.length, 3);
});

test("a corrected arrival hides prior placement and care, and the entire private room history can be removed independently", () => {
  const b = guide(),
    id = b.items[1].id;
  const corrected = reopen(
    apply(
      b,
      "observe",
      { status: "missing", time: "2027-01-10T11:50", reviewedLoss: true },
      id,
      "delivery",
    ),
  );
  assert.equal(E.home(corrected).settled.length, 0);
  assert.equal(E.home(corrected).care.length, 0);
  assert.equal(E.home(corrected).hidden.length, 1);
  assert.throws(() => sheet("placement", corrected, id), /received/);
  assert.doesNotMatch(E.calendar(corrected), /Home care reminder/);
  assert.doesNotMatch(U.content(H.results(corrected, "Oak table")), /Oak table|Dining nook/);
  assert.match(show(corrected, "items"), /Earlier records for unconfirmed pieces/);
  const removed = reopen(apply(corrected, "erasePlacement", {}, id));
  assert.ok(
    !E.serialize(removed).includes("Dining nook") && !E.serialize(removed).includes("2027-03-28"),
  );
  assert.equal(removed.conditions.length, corrected.conditions.length);
  assert.equal(removed.items.length, b.items.length);
  assert.equal(removed.worksheets.losses.length, 1);
  assert.ok(E.issues(removed).some((i) => i.kind === "missing" && i.line.item.id === id));
  const found = reopen(
    apply(
      removed,
      "observe",
      { status: "received", time: "2027-01-11T09:15", reviewedLoss: true },
      id,
      "delivery",
    ),
  );
  assert.equal(E.home(found).groups[0].room, "Dining room");
  assert.equal(E.home(found).care.length, 0);
});

test("only a confirmed loose piece accepts new room details, private text cannot create markup", () => {
  let b = guide();
  const box = b.items[0].id,
    item = b.items[1].id;
  b = apply(
    b,
    "observe",
    { status: "received", time: "2027-01-11T09:15", reviewedLoss: true },
    box,
    "delivery",
  );
  assert.equal(E.home(b, "Mugs").found, 1);
  assert.throws(() => sheet("placement", b, box));
  assert.throws(() => sheet("placement", b, b.items[2].id));
  for (const values of [
    { room: "Gate code 1234" },
    { room: "" },
    { room: "Study", careOn: "2027-02-29" },
    { room: "Dining nook", careOn: "2027-03-28" },
  ])
    assert.throws(() => apply(b, "placement", values, item));
  const name = '</textarea><img src=x onerror="example">';
  b = reopen(apply(b, "placement", { room: name, careOn: "2028-05-01" }, item));
  for (const html of [
    show(b, "items"),
    show(b, "plan"),
    U.content(H.results(b, name)),
    sheet("placement", b, item),
  ]) {
    assert.doesNotMatch(html, /<img|onerror="example"/);
    assert.ok(html.includes("&lt;img"));
  }
  const next = reopen(E.update(b, (n) => E.forget(n, "items", item)));
  assert.equal(next.worksheets.placements.length, 0);
  assert.ok(!E.serialize(next).includes("Oak table"));
  assert.equal(E.home(next).settled.length, 1);
  assert.equal(E.home(next).care.length, 0);
});
