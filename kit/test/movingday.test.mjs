import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as Finder from "../src/finder.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { apply, reopen, sheet } from "./helpers.mjs";
import { ids, traverse } from "./piece-lists.mjs";

const sample = (key) =>
  E.parseBytes(readFileSync(new URL(`../samples/${key}.json`, import.meta.url)));
const display = (book, section = "truck", mode = "delivery") =>
  U.content(P.view(book, section, mode, false));
function order(page, ...terms) {
  let from = 0;
  for (const term of terms) {
    const at = page.indexOf(term, from);
    assert.notEqual(at, -1, term);
    from = at + term.length;
  }
}

test("pickup and delivery show the selected count and disputed payee ahead of secondary tools", () => {
  const b = sample("family"),
    raw = E.serialize(b);
  for (const [mode, count] of [
    ["pickup", "6 of 7 loaded"],
    ["delivery", "4 of 7 received"],
  ]) {
    const h = display(b, "truck", mode);
    order(
      h,
      "Fictional example",
      "Help at the truck",
      "Ayuda en español",
      "At the truck",
      "Search list",
      `aria-pressed="true" data-act="mode" data-id="${mode}"`,
      count,
      "Review before handoff or payment",
      "The office you called disputed the offer or payee.",
      "Check the companies",
      "Check who arrived",
      "Change stage",
      "currently Delivery",
      '<details class="work-tools" id="truck-problems">',
      "Charges, weight &amp; delivery problems",
      "Log an extra charge",
      "Check a weight ticket",
      "Delivery problem",
      "Review issues",
      "</details>",
      '<details class="work-tools" id="truck-records">',
      "Crew &amp; notes",
      "Time the crew",
      "Add note",
      "</details>",
      "Find a box or piece",
      "Find a mover sticker",
      "Dining chairs",
      "Cookbooks",
      "Truck notes",
    );
    if (mode === "delivery") {
      order(
        h,
        count,
        "1 unchecked, 2 missing, 1 damaged",
        "Review before",
        "Prepare a loss or damage claim",
        "Count received",
        "History",
      );
    } else assert.doesNotMatch(h, /Prepare a loss or damage claim/);
    assert.doesNotMatch(h, /data-act="mark"/);
    assert.equal(E.serialize(b), raw);
  }
});

test("amounts stand alone above entry, comparison and newest-first ledger regardless of an open problem", () => {
  const b = sample("delivery"),
    raw = E.serialize(b);
  const h = display(b, "money");
  order(
    h,
    "Charges &amp; payments",
    "Net paid after refunds",
    "$200.00",
    "All extra requests",
    "$2,400.00",
    "Other expenses",
    "$34.50",
    "See ledger (4)",
    "Confirm who is here",
    "Log a request",
    "Payment or expense",
    "Check a bill",
    "Payment help",
    '<details class="work-tools" id="money-costs">',
    "Costs, crew &amp; weight",
    "Check a weight ticket",
    "</details>",
    'id="ledger" tabindex="-1"',
    "Your ledger",
    "Print ledger",
    ...b.entries.map((e) => `id="entry-${e.id}"`).reverse(),
    "Net paid on these terms",
    "Reference less linked payments",
  );
  assert.doesNotMatch(h, /balance due|amount due/i);
  assert.equal(E.serialize(b), raw);
});

test("empty, self-move, unknown mover and closed records never jump to a missing field", () => {
  for (const method of Object.keys(E.METHOD))
    for (const stage of Object.keys(E.STAGES)) {
      const b = E.blank();
      b.profile.method = method;
      b.stage = stage;
      const truck = display(b),
        money = display(b, "money"),
        review = sheet("stage", b);
      assert.doesNotMatch(
        truck + money + review,
        /data-act="(?:findLoad|seeLedger|inspectPending|workTop)"|undefined/,
      );
      assert.match(truck, /No belongings on the list yet/);
      assert.match(truck, /Add belongings/);
      assert.match(truck, /Check who arrived/);
      assert.match(money, /Log a request/);
      assert.match(money, /Payment help/);
      assert.match(review, /No belongings on the list yet/);
      assert.match(review, /Changing stages leaves the receipt count and all issues as recorded/);
      if (method === "self_move")
        assert.doesNotMatch(truck + money, /Confirm who is here|Review before handoff/);
      if (method === "professional") assert.match(truck, /Confirm who is here/);
    }
});

test("stage review separates load pieces and remaining lines and preserves past observations on close and reopen", () => {
  let b = apply(E.blank(), "list", {
    lines:
      "Room,Item,Quantity,Type,Plan\nDining,Chairs,6,Item,Move\nKitchen,Dishes,1,Box,Move\nStudy,Records,1,Box,Move\nYard,Hose,1,Item,Donate",
  });
  const [chairs, dishes, records] = b.items.map((x) => x.id);
  b = apply(b, "observe", { time: "2028-02-26T10:01", status: "withheld" }, dishes, "pickup");
  b = apply(b, "observe", { time: "2028-02-26T10:02", present: 4 }, chairs, "pickup");
  b = apply(
    b,
    "observe",
    { time: "2028-02-27T13:00", present: 2, damaged: 1, missing: 1 },
    chairs,
    "delivery",
  );
  b = apply(b, "observe", { time: "2028-02-27T13:02", status: "damaged" }, records, "delivery");
  b = reopen(b);
  const load = E.cargo(b),
    original = E.serialize(b);
  assert.equal(Finder.summary(load, "pickup"), "4 of 7 loaded · 1 off the load");
  assert.equal(
    Finder.summary(load, "delivery"),
    "3 of 7 received · 3 unchecked · 1 missing · 2 damaged · 1 off the load",
  );
  assert.equal(Finder.pending(load, "pickup"), 2);
  assert.equal(Finder.pending(load, "delivery"), 1);
  const review = sheet("stage", b);
  order(
    review,
    "4 of 7 loaded",
    "3 of 7 received",
    "3 unchecked",
    "Keep this stage",
    "Pickup · 2 unchecked lines",
    "Delivery · 1 unchecked line",
    "Where are you now?",
  );
  assert.doesNotMatch(review, /1 unchecked lines/);
  assert.equal(E.serialize(b), original);
  const issues = E.issues(b);
  for (const stage of ["delivery", "closed", "pickup", "planning"]) {
    const next = reopen(apply(b, "stage", { stage }));
    assert.equal(next.stage, stage);
    assert.deepEqual(E.cargo(next), load);
    assert.deepEqual(E.issues(next), issues);
    assert.deepEqual(next.entries, b.entries);
    b = next;
  }
});

test("one tap fills only a single blank on the selected list", () => {
  const b = apply(E.blank(), "list", {
    lines: "Room,Item,Quantity,Type,Plan\nStudy,Lamp,1,Item,Move\nDining,Seats,3,Item,Move",
  });
  const id = b.items[0].id;
  const check = (book, pickup, delivery) => {
    const [lamp, group] = E.cargo(book).lines;
    for (const [mode, expected] of [
      ["pickup", pickup],
      ["delivery", delivery],
    ]) {
      assert.equal(Finder.quickStatus(lamp, mode), expected);
      assert.equal(Finder.quickStatus(group, mode), null);
      const h = display(book, "truck", mode);
      const buttons = [...h.matchAll(/data-act="mark" data-id="([^"]+)" data-extra="([^"]+)"/g)];
      assert.deepEqual(
        buttons.map((m) => m.slice(1)),
        expected ? [[id, expected]] : [],
      );
    }
  };
  check(b, "loaded", "received");
  assert.equal(Finder.quickStatus(undefined, "delivery"), null);
  assert.equal(Finder.quickStatus(E.cargo(b).lines[0], "closed"), null);
  const once = (status) =>
    apply(
      b,
      "observe",
      { status, time: "2028-02-26T10:01" },
      id,
      ["loaded", "withheld"].includes(status) ? "pickup" : "delivery",
    );
  check(once("withheld"), null, null);
  check(once("loaded"), null, "received");
  for (const status of ["missing", "damaged", "received"]) check(once(status), "loaded", null);
});

test("deep records offer a keyboard return and urgent detour. Neither belongs in a printout", () => {
  const lines = [
    "Room,Item,Quantity,Type,Plan",
    ...Array.from(
      { length: 247 },
      (_, i) => `Room ${(i % 8) + 1},Archive carton ${i + 1},1,Box,Move`,
    ),
  ];
  const b = apply(E.blank(), "list", { lines: lines.join("\n") });
  const h = display(b);
  order(
    h,
    "0 of 247 received",
    "Find a box or piece",
    "Back to truck",
    "Help at the truck",
    'id="matching-pieces"',
    "Archive carton 1",
  );
  // The keyboard shortcut precedes every page, including the page that
  // holds carton 200. Verify the full ordered list through those pages.
  const pages = traverse(b, "truck", "delivery");
  assert.deepEqual(ids(h), ids(pages[0]));
  const full = pages.flatMap(ids);
  assert.equal(full.length, 247);
  assert.deepEqual(
    full,
    b.items.map((r) => r.id),
  );
  assert.match(pages[Math.floor(199 / 16)], /Archive carton 200/);
  assert.ok(pages.every((part) => ids(part).length <= 16));
  const money = sample("delivery");
  for (let i = 0; i < 8; i++)
    money.entries.push(E.make({ ...money.entries[0], id: crypto.randomUUID() }));
  order(
    display(money, "money"),
    "See ledger (12)",
    "Your ledger",
    "Back to totals",
    "Help at the truck",
    "entry-",
  );
  for (const [book, key] of [
    [b, "truck"],
    [money, "money"],
  ]) {
    const html = U.content(P.paper(book, key));
    assert.doesNotMatch(
      html,
      /work-tools|work-return|Search list|Back to truck|Back to totals|Check a weight ticket|data-act=|inspect-pending/,
    );
  }
});
