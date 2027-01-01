import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import * as Claim from "../src/claims.mjs";
import * as E from "../src/engine.mjs";
import * as Finder from "../src/finder.mjs";
import * as F from "../src/forms.mjs";
import * as Handout from "../src/handout.mjs";
import * as Locked from "../src/locked.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, guide, reopen, sheet, show } from "./helpers.mjs";

const time = "2027-01-17T19:00";

function keep() {
  let b = apply(guide(), "list", {
    lines: "Room,Item,Quantity,Type,Plan\nOffice,Camera,1,Item,Move",
  });
  const id = b.items.at(-1).id;
  b = apply(b, "observe", { status: "withheld", time }, id, "pickup");
  return [reopen(b), id];
}

test("a note, loss or receipt cannot move a kept camera onto the carrier load", () => {
  const [b, id] = keep();
  const before = E.serialize(b);
  assert.equal(E.cargo(b).total, 2);
  assert.equal(E.cargo(b).held, 1);
  for (const status of ["unchecked", "received", "damaged", "missing"]) {
    for (const action of ["unpack", "observe"]) {
      assert.throws(
        () => apply(b, action, { time, status }, id, "delivery"),
        /separate|off the load|truck/i,
      );
      assert.equal(E.serialize(b), before);
    }
  }
});

function legacy(status) {
  const [b, id] = keep();
  b.conditions.push(E.make({ subjectId: id, status, detail: "Look again", offerId: b.selected }));
  const old = reopen(b);
  return [old, E.issues(old).find((i) => i.line?.item.id === id)];
}

test("legacy conflicts keep the original report but prevent using it for a loss claim", () => {
  const [b, i] = legacy("missing");
  assert.equal(i.line.missing, 1);
  assert.equal(b.conditions.at(-1).detail, "Look again");
  assert.equal(Claim.start(b).sources.find((s) => s.id === i.id)?.blocked, true);
});

test("legacy conflicts must be reviewed before drafting a demand", () => {
  const [b, i] = legacy("damaged");
  assert.equal(i.line.damaged, 1);
  assert.throws(() => E.draft(b, i), /pickup|separate|load/i);
});

test("a kept group cannot be reassigned by submitting its old delivery editor", () => {
  let b = apply(guide(), "list", {
    lines: "Room,Item,Quantity,Type,Plan\nBedroom,Lamps,2,Item,Move",
  });
  const id = b.items.at(-1).id;
  b = apply(b, "observe", { kept: true, time }, id, "pickup");
  const before = E.serialize(b);
  assert.throws(
    () => apply(b, "unpack", { time, present: 2, damaged: 0, missing: 0 }, id),
    /separate|off the load|truck/i,
  );
  assert.equal(E.serialize(b), before);
});

const vectors = JSON.parse(
  readFileSync(new URL("../../schemas/vectors/separate-arrival.json", import.meta.url), "utf8"),
);

function lineOf(b, id) {
  return E.cargo(b).lines.find((l) => l.item.id === id);
}
function confirm(b, id, choice, from = "items") {
  const count =
    choice === "here" && lineOf(b, id).quantity > 1 ? lineOf(b, id).quantity : undefined;
  return apply(b, "separate", { choice, count, confirmed: true }, id, from);
}

for (const v of vectors)
  test(`shared history · ${v.name}`, () => {
    let b = apply(E.blank(), "list", {
      lines: `Room,Item,Quantity,Type,Plan\nOffice,Camera,${v.quantity},Item,Move`,
    });
    const id = b.items[0].id;
    b = apply(b, "stage", { stage: "delivery" });
    for (const step of v.steps) {
      if (step.startsWith("old:")) {
        b.conditions.push(
          E.make({ subjectId: id, status: step.slice(4), offerId: null, detail: "Legacy" }),
        );
      } else if (["here", "apart", "shipment"].includes(step)) b = confirm(b, id, step);
      else if (step === "hold" || step === "loaded") {
        const held = step === "hold";
        b = apply(
          b,
          "observe",
          v.quantity === 1
            ? { time, status: held ? "withheld" : "loaded" }
            : { time, kept: held, present: held ? 0 : v.quantity },
          id,
          "pickup",
        );
      } else if (step === "partial") {
        b = apply(b, "unpack", { time, present: 1, damaged: 1, missing: 1 }, id);
      } else b = apply(b, "unpack", { time, status: step }, id);
      b = reopen(b);
    }
    const load = E.cargo(b);
    for (const k of [
      "total",
      "loaded",
      "received",
      "unchecked",
      "missing",
      "damaged",
      "held",
      "personal",
    ])
      assert.equal(load[k], v[k], k);
    assert.equal(load.separateConflicts, v.conflicts);
    assert.equal(E.home(b).pieces, v.home);
    assert.equal(load.lines[0].atHome, Boolean(v.home));
    assert.equal(load.lines[0].received, v.received === v.quantity);
    assert.equal(
      b.conditions.filter((r) => r.status === "loaded").length,
      v.steps.filter((s) => s === "loaded").length,
    );
  });

function mixed() {
  let b = apply(E.blank(), "list", {
    lines:
      "Room,Item,Quantity,Type,Plan\nOffice,Camera,1,Item,Move\nBedroom,Lamps,2,Item,Move\nHall,Records,1,Box,Move\nLiving,Desk,1,Item,Move\nYard,Stool,1,Item,Donate\nLiving,Sofa,1,Item,Move",
  });
  const [camera, lamps, records, desk, , sofa] = b.items;
  for (const row of [camera, lamps, records]) {
    b = apply(
      b,
      "observe",
      row === lamps ? { kept: true, time } : { time, status: "withheld" },
      row.id,
      "pickup",
    );
  }
  for (const row of [desk, sofa])
    b = apply(b, "observe", { time, status: "loaded" }, row.id, "pickup");
  b = apply(b, "stage", { stage: "delivery" });
  b = apply(
    b,
    "observe",
    { time, status: "missing", detail: "Reported at delivery" },
    desk.id,
    "delivery",
  );
  b = apply(b, "observe", { time, status: "received" }, sofa.id, "delivery");
  return reopen(b);
}
const confirmed = { choice: "here", confirmed: true };
const forget = (b, key, id) => reopen(E.update(b, (n) => E.forget(n, key, id)));
const truck = (b, settings) => U.content(P.paper(b, "truck", settings));

test("the camera comes home but the lamps and carton stay separate and a real loss stays open", () => {
  const b = mixed(),
    [camera, lamps, box, desk, stool] = b.items;
  const earlier = E.issues(b)[0],
    paperwork = E.draft(b, earlier);
  const before = E.serialize(b);
  assert.equal(earlier.line.item.id, desk.id);
  assert.equal(E.cargo(b).lines.length, 5);
  assert.equal(lineOf(b, stool.id), undefined);
  assert.equal(E.home(b).pending.length, 4);
  assert.equal(Finder.pending(E.cargo(b), "delivery"), 0);
  for (const row of [camera, lamps, box]) {
    assert.equal(Finder.quickStatus(lineOf(b, row.id), "delivery"), null);
    for (const page of ["items", "truck"])
      assert.ok(
        show(b, page).includes(`data-act="separate" data-id="${row.id}" data-extra="${page}"`),
      );
  }
  const home = reopen(confirm(b, camera.id, "here"));
  assert.equal(E.serialize(b), before);
  assert.deepEqual(home.conditions, b.conditions);
  assert.deepEqual(home.entries, b.entries);
  assert.deepEqual(home.items, b.items);
  assert.equal(home.selected, b.selected);
  assert.equal(home.separate.length, 1);
  assert.equal(E.home(home, "camera office").found, 1);
  assert.equal(E.home(home, "lamps").found, 0);
  assert.deepEqual(E.home(home).keptAside, { item: 2, box: 1 });
  const c = E.cargo(home);
  assert.deepEqual(
    [c.total, c.loaded, c.received, c.missing, c.held, c.personal],
    [2, 2, 1, 1, 4, 1],
  );
  assert.equal(E.issues(home).length, 1);
  assert.deepEqual(E.draft(home, E.issues(home)[0]), paperwork);
  assert.equal(Claim.start(home).sources.length, 1);
  assert.equal(Claim.start(home).sources[0].blocked, false);
  const next = reopen(confirm(home, box.id, "here"));
  assert.equal(E.home(next).boxes, 1);
  assert.equal(E.home(next).pieces, 2);
  assert.equal(E.cargo(next).personal, 2);
  assert.equal(E.cargo(next).total, 2);
  assert.equal(E.cargo(next).received, 1);
  assert.throws(() => sheet("placement", next, box.id));
  assert.deepEqual(lineOf(next, lamps.id), lineOf(b, lamps.id));
  assert.match(show(next, "items"), /Brought home separately/);
});

test("one deliberate choice and all pieces are required, even when the editor is submitted directly", () => {
  const b = mixed(),
    id = b.items[1].id;
  const form = F.record("separate", b, id, "items");
  const submit = (fd) => E.update(b, (n) => form.apply(n, fd));
  const wire = E.serialize(b);
  assert.match(sheet("separate", b, id, "items"), /Lamps × 2/);
  assert.doesNotMatch(sheet("separate", b, id, "items"), /\bchecked\s*[=>]|value="apart"/);
  for (const count of [
    "",
    "0",
    "1",
    "3",
    "2.0",
    "2.5",
    " 2",
    "2 ",
    "02",
    "-2",
    "+2",
    "2x",
    "２",
    undefined,
  ]) {
    assert.throws(() => submit(dataFor({ ...confirmed, count })), /exactly 2/);
  }
  for (const values of [
    {},
    { choice: "apart", confirmed: true },
    { choice: "here" },
    { choice: "shipment", confirmed: "yes" },
    { choice: "toString", confirmed: true },
    { choice: "received", confirmed: true },
  ]) {
    assert.throws(() => submit(dataFor({ ...values, count: 2 })));
  }
  for (const key of ["count", "confirmed", "choice"]) {
    const fd = dataFor({ ...confirmed, count: "2" });
    fd.append(key, fd.get(key));
    assert.throws(() => submit(fd));
  }
  assert.throws(() => sheet("separate", b, id, "issues"));
  assert.throws(() => sheet("separate", b, id, "money"));
  assert.throws(() => sheet("separate", b, b.items[3].id, "truck"));
  assert.equal(E.serialize(b), wire);
  const next = submit(dataFor({ ...confirmed, count: 2 }));
  assert.equal(E.cargo(next).personal, 2);
  assert.equal(E.home(next, "Lamps").found, 2);
  assert.throws(() => confirm(next, id, "here"));
  assert.equal(E.cargo(confirm(next, id, "apart")).held, 4);
  const pickup = apply(b, "stage", { stage: "pickup" });
  assert.doesNotMatch(sheet("separate", pickup, id, "truck"), /value="here"/);
  assert.throws(() => confirm(pickup, id, "here", "truck"));
  assert.throws(() => confirm(pickup, id, "shipment", "items"));
  const closed = apply(b, "stage", { stage: "closed" });
  assert.equal(E.home(confirm(closed, id, "here")).pieces, 3);
});

test("a changed route, pickup, review, sticker or placement invalidates the open editor but a journal note does not", () => {
  const b = mixed(),
    id = b.items[0].id;
  const record = F.record("separate", b, id, "items");
  const submit = (target, values = confirmed) =>
    E.update(target, (n) => record.apply(n, dataFor(values)));
  for (const changed of [
    apply(b, "stage", { stage: "closed" }),
    apply(b, "stickers", { codes: "B-003", confirmed: true }, id),
    forget(b, "items", id),
    forget(b, "conditions", lineOf(b, id).pickup.id),
    confirm(b, id, "here"),
    E.update(b, (n) => {
      n.profile.toCity = "Snoqualmie";
    }),
    E.update(b, (n) => {
      n.items[0].label = "New camera";
    }),
    E.update(b, (n) => {
      n.conditions[0].detail = "Later pickup note";
    }),
  ])
    assert.throws(() => submit(changed), /changed/);
  const receipts = forget(b, "items", b.items[3].id);
  assert.throws(() => submit(receipts, { choice: "shipment", confirmed: true }), /changed/);
  const elsewhere = apply(b, "journal", { kind: "note", detail: "Extra blanket", time });
  const here = submit(elsewhere);
  assert.equal(E.cargo(here).personal, 1);
  assert.deepEqual(here.journal, elsewhere.journal);
  const correction = F.record("separate", here, id, "truck");
  const placed = apply(here, "placement", { room: "Studio" }, id);
  assert.throws(
    () =>
      E.update(placed, (n) => correction.apply(n, dataFor({ choice: "apart", confirmed: true }))),
    /changed/,
  );
  const ordinary = F.record("observe", receipts, receipts.items.at(-1).id, "pickup");
  assert.throws(
    () => E.update(receipts, (n) => ordinary.apply(n, dataFor({ time, status: "withheld" }))),
    /delivery check/,
  );
});

test("placement and care are private and conditional, including after unrelated deletion", () => {
  let b = mixed();
  const [camera, lamps, box] = b.items;
  const id = camera.id;
  b = apply(b, "stickers", { codes: "B-003", confirmed: true }, id);
  assert.equal(E.homeIndex(b)("B003", true).pending[0].item.id, id);
  assert.equal(E.homeIndex(b)("B03", true).pending.length, 0);
  assert.match(sheet("separate", b, id, "items"), /B003/);
  b = confirm(b, id, "here");
  b = reopen(apply(b, "placement", { room: "Photo studio", careOn: "2029-05-23" }, id));
  assert.equal(E.homeIndex(b)("B-003", true).found, 1);
  for (const text of ["office", "photo studio", "camera studio"])
    assert.equal(E.home(b, text).found, 1);
  assert.equal(E.home(b).care[0].latest.careOn, "2029-05-23");
  assert.match(E.calendar(b), /Home care reminder/);
  assert.doesNotMatch(E.calendar(b), /Studio|Camera|Lamps|B003/i);
  const kept = forget(b, "items", box.id);
  assert.equal(E.home(kept).care.length, 1);
  assert.equal(E.home(forget(b, "conditions", lineOf(b, lamps.id).pickup.id)).care.length, 1);
  assert.doesNotMatch(truck(b), /studio|camera|B003|office|brought home/i);
  assert.match(truck(b), /Off the load/);
  assert.match(truck(b, { names: true }), /Office/);
  assert.doesNotMatch(truck(b, { names: true, notes: true, stickers: true }), /Photo studio/);
  assert.doesNotMatch(U.content(P.paper(b, "plan")), /Photo studio|Camera|B003/);
  const editor = F.record("placement", b, id);
  const separate = reopen(confirm(b, id, "apart"));
  assert.throws(
    () => E.update(separate, (n) => editor.apply(n, dataFor({ room: "New study" }))),
    /changed/,
  );
  assert.equal(E.home(separate).hidden[0].id, id);
  assert.equal(E.home(separate, "studio").pending.length, 0);
  assert.equal(E.home(separate).care.length, 0);
  assert.equal(E.calendarRows(separate).length, 0);
  assert.throws(() => E.calendar(separate), /date/);
  assert.doesNotMatch(show(separate, "items"), /Photo studio/);
  const erased = apply(separate, "erasePlacement", {}, id);
  assert.ok(!E.serialize(erased).includes("Photo studio"));
  assert.equal(E.home(confirm(erased, id, "here")).care.length, 0);
  const byPickup = forget(b, "conditions", lineOf(b, id).pickup.id);
  assert.equal(byPickup.separate, undefined);
  assert.equal(E.cargo(byPickup).personal, 0);
  assert.ok(!E.serialize(byPickup).includes("Photo studio"));
  assert.doesNotMatch(
    E.serialize(forget(b, "items", id)),
    /Photo studio|Camera|B003|homer.seattle\/9/,
  );
});

test("older claims need a deliberate review and retain the original payment and evidence", () => {
  const [b, i] = legacy("damaged");
  const id = i.line.item.id;
  const submitted = apply(
    b,
    "issue",
    { state: "submitted", amount: "55", remedy: "Documented repair" },
    i.id,
  );
  assert.equal(E.home(submitted, "Camera").found, 0);
  assert.ok(
    show(submitted, "issues").includes(`data-act="separate" data-id="${id}" data-extra="issues"`),
  );
  assert.ok(!show(submitted, "issues").includes(`data-act="draft" data-id="${i.id}"`));
  assert.throws(() => sheet("draft", submitted, i.id));
  assert.throws(() => confirm(submitted, id, "here", "issues"));
  assert.match(truck(submitted), /Review pickup/);
  const restored = reopen(confirm(submitted, id, "shipment", "issues"));
  assert.deepEqual(restored.conditions, submitted.conditions);
  assert.deepEqual(restored.offers, submitted.offers);
  assert.deepEqual(restored.updates, submitted.updates);
  assert.deepEqual(restored.entries, submitted.entries);
  const issue = E.issues(restored).find((v) => v.id === i.id);
  assert.equal(issue.state, "submitted");
  assert.equal(issue.line.received, true);
  assert.equal(issue.line.loaded, false);
  assert.equal(issue.line.separateConflict, false);
  assert.equal(E.home(restored, "Camera").found, 1);
  const text = E.draft(restored, issue);
  assert.match(text.text, /no confirmed loading record/);
  assert.doesNotMatch(text.text, /Brought home|Kept off the load|Office/);
  assert.ok(text.gaps.some((g) => g.includes("pickup evidence")));
  assert.match(truck(restored), /Pickup unconfirmed/);
  assert.doesNotMatch(truck(restored), /Review pickup/);
  assert.throws(() => confirm(restored, id, "shipment", "issues"));
  const draft = F.record("draft", restored, i.id);
  draft.verifyDraft(restored);
  draft.verifyDraft(apply(restored, "journal", { time, kind: "note", detail: "Elsewhere" }));
  assert.throws(() => draft.verifyDraft(submitted));
  const changed = apply(
    restored,
    "observe",
    { status: "received", reviewedLoss: true, time },
    id,
    "delivery",
  );
  assert.throws(() => draft.verifyDraft(changed));
});

test("crew and print cannot silently reinterpret the line as loaded or received", () => {
  let b = apply(E.blank(), "list", {
    lines: "Room,Item,Quantity,Type,Plan\nStudio,Desk,1,Item,Move\nDen,Ottoman,1,Item,Move",
  });
  const id = b.items[0].id;
  b = apply(b, "observe", { time, status: "withheld" }, id, "pickup");
  b = apply(b, "stage", { stage: "delivery" });
  b = confirm(b, id, "here");
  b = apply(b, "stage", { stage: "pickup" });
  const prior = Handout.start(b);
  assert.equal(prior.held[0].reason, "left");
  assert.equal(prior.jobs.length, 1);
  assert.doesNotMatch(U.content(Handout.paper(prior, b)), /Desk|Studio|Item 01/);
  const later = confirm(b, id, "shipment", "truck");
  assert.equal(Handout.copy(prior, later), null);
  const inPlace = structuredClone(b);
  const preview = Handout.start(inPlace);
  inPlace.separate = later.separate;
  assert.equal(Handout.copy(preview, inPlace), null);
  assert.equal(Handout.start(later).jobs.length, 2);
  assert.equal(E.cargo(later).loaded, 0);
  assert.match(sheet("observe", later, id, "pickup"), /value="" selected>Choose what you saw/);
  assert.throws(() =>
    apply(later, "observe", { detail: "a note", time, status: "" }, id, "pickup"),
  );
  const active = apply(later, "observe", { time, status: "loaded" }, id, "pickup");
  assert.equal(E.cargo(active).loaded, 1);
  assert.equal(E.home(active).pieces, 0);
});

test("the earlier formats stay readable and a protected version 9 retains only explicit confirmations", async () => {
  const b = mixed(),
    id = b.items[0].id;
  const old = JSON.parse(E.serialize(b));
  assert.notEqual(old.format, "homer.seattle/9");
  assert.equal(E.cargo(E.parseBook(JSON.stringify(old))).personal, 0);
  const latest = confirm(b, id, "here");
  const wire = JSON.parse(E.serialize(latest));
  assert.equal(wire.format, "homer.seattle/9");
  assert.deepEqual(wire.walks, []);
  const phrase = "Fictional mover test 2027";
  const sealed = await Locked.protect(latest, phrase, phrase);
  const after = await Locked.unlock(Locked.inspect(sealed), phrase);
  assert.equal(E.serialize(after), E.serialize(latest));
  assert.equal(E.cargo(after).personal, 1);
  const specimen = readFileSync(
    new URL("../../schemas/fixtures/SeattleSeparateFile/example.json", import.meta.url),
    "utf8",
  );
  const imported = E.parseBook(specimen);
  const c = E.cargo(imported);
  assert.deepEqual(
    [c.total, c.loaded, c.received, c.held, c.personal, c.unchecked],
    [2, 1, 1, 2, 1, 1],
  );
  assert.deepEqual(JSON.parse(E.serialize(imported)), JSON.parse(specimen));
});

test("no ambiguous choices, hidden fields, unrelated pickup, unsupported envelope or contradictory history", () => {
  const b = mixed(),
    [camera, lamps] = b.items;
  let next = confirm(b, camera.id, "here");
  next = confirm(next, camera.id, "apart");
  next = confirm(next, lamps.id, "here");
  next = confirm(next, lamps.id, "shipment");
  const start = E.serialize(next);
  const bad = [
    (r) => {
      r.format = "homer.seattle/8";
    },
    (r) => {
      r.format = "homer.seattle/10";
    },
    (r) => {
      delete r.walks;
    },
    (r) => {
      r.walks = null;
    },
    (r) => {
      delete r.separate;
    },
    (r) => {
      r.separate = [];
    },
    (r) => {
      r.separate = null;
    },
    (r) => {
      r.move.separate = r.separate;
    },
    (r) => {
      r.separate[1].id = r.separate[0].id;
    },
    (r) => {
      r.separate[1].id = r.move.items[0].id;
    },
    (r) => {
      r.separate[0].choice = "unrecognized";
    },
    (r) => {
      r.separate[0].choice = "constructor";
    },
    (r) => {
      r.separate[0].choice = "apart";
    },
    (r) => {
      r.separate[0].loaded = true;
    },
    (r) => {
      r.separate[0].expected = false;
    },
    (r) => {
      r.separate[0].expected = 1.5;
    },
    (r) => {
      r.separate[0].expected = 501;
    },
    (r) => {
      r.separate[0].pickupId = r.separate[3].pickupId;
    },
    (r) => {
      r.separate[0].pickupId = r.move.conditions.find((c) => c.status === "loaded").id;
    },
    (r) => {
      r.separate[3].subjectId = camera.id;
    },
    (r) => {
      r.separate[3].expected = 1;
    },
    (r) => {
      r.separate[1].choice = "here";
    },
    (r) => {
      r.separate[2].choice = "shipment";
      r.separate[3].choice = "here";
    },
    (r) => {
      r.separate.reverse();
    },
    (r) => {
      r.separate = Array.from({ length: 3001 }, (_, i) => ({
        ...r.separate[0],
        id: crypto.randomUUID(),
        choice: i % 2 ? "apart" : "here",
      }));
    },
  ];
  for (const change of bad) {
    const wire = JSON.parse(start);
    change(wire);
    assert.throws(() => E.parseBook(JSON.stringify(wire)), String(change));
  }
  const repeat = apply(next, "observe", { time, kept: true }, lamps.id, "pickup");
  assert.equal(lineOf(repeat, lamps.id).personal, false);
  const back = confirm(repeat, lamps.id, "here");
  const graph = JSON.parse(E.serialize(back));
  graph.separate[2].pickupId = graph.separate.at(-1).pickupId;
  assert.throws(() => E.parseBook(JSON.stringify(graph)), /order/);
  const one = forget(back, "conditions", lineOf(back, lamps.id).pickup.id);
  assert.equal(lineOf(one, lamps.id).personal, false);
  assert.equal(lineOf(one, lamps.id).restored, true);
});

test("hostile text stays literal and a large saved household is indexed once per search", () => {
  const b = E.blank();
  b.stage = "delivery";
  for (let i = 1; i <= 1000; i++) {
    const item = E.make({
      number: i,
      label: i === 999 ? '</label><img src=x onerror="trap">' : `Crate ${i}`,
      room: "Office",
      packed: false,
      type: "item",
      fragile: false,
      disposition: "move",
    });
    b.items.push(item);
    const c = E.make({ subjectId: item.id, status: "withheld", offerId: null, detail: null });
    b.conditions.push(c);
    if (i === 1) b.separate = [];
    if (i % 2 === 0)
      b.separate.push(E.make({ subjectId: item.id, pickupId: c.id, choice: "here", expected: 1 }));
  }
  const read = reopen(b);
  const search = E.homeIndex(read);
  assert.equal(search().pieces, 500);
  assert.equal(search().pending.length, 500);
  for (let i = 1; i <= 1000; i += 37) assert.equal(search(`Item ${i}`).found, Number(i % 2 === 0));
  const view = sheet("separate", read, b.items[998].id, "items");
  assert.match(view, /&lt;img/);
  assert.doesNotMatch(view, /<img/);
});

test("an empty pickup record does not preselect loading and an earlier delivery rules out keeping the line", () => {
  let b = apply(E.blank(), "list", {
    lines: "Room,Item,Quantity,Type,Plan\nHall,Desk,1,Item,Move\nOffice,Chairs,2,Item,Move",
  });
  const [desk, chairs] = b.items;
  assert.match(sheet("observe", b, desk.id, "pickup"), /value="" selected>Choose what you saw/);
  b = apply(b, "observe", { status: "received", time }, desk.id, "delivery");
  b = apply(
    b,
    "observe",
    { present: "1", damaged: "0", missing: "0", time },
    chairs.id,
    "delivery",
  );
  assert.doesNotMatch(sheet("observe", b, desk.id, "pickup"), /value="withheld"/);
  assert.doesNotMatch(sheet("observe", b, chairs.id, "pickup"), /name="kept"/);
  const review = F.record("observe", b, chairs.id, "pickup");
  assert.throws(
    () => review.apply(structuredClone(b), dataFor({ kept: true, time })),
    /delivery check/,
  );
  assert.equal(E.cargo(b).loaded, 0);
});

test("earlier checks stay under their own pickup even when device times disagree", () => {
  let b = mixed();
  const id = b.items[0].id,
    original = lineOf(b, id).pickup.id;
  b = confirm(confirm(confirm(b, id, "here"), id, "apart"), id, "shipment");
  b = apply(
    b,
    "observe",
    { status: "withheld", time: "2026-11-08T14:20", detail: "Second pickup" },
    id,
    "pickup",
  );
  b = confirm(b, id, "here");
  const again = lineOf(b, id).pickup.id;
  assert.match(sheet("remove", b, original, "conditions"), /all 3 linked household checks/);
  assert.match(sheet("remove", b, again, "conditions"), /one linked household check\b/);
  const page = show(b, "truck");
  assert.match(
    page,
    /Home confirmation withdrawn[\s\S]+?Returned to shipment list[\s\S]+?Second pickup[\s\S]+?Brought home separately/,
  );
  const restored = forget(b, "conditions", again);
  assert.equal(lineOf(restored, id).restored, true);
  assert.equal(lineOf(restored, id).personal, false);
});

test("when a disputed receipt is recognized, focus follows the actual room or pending line", () => {
  for (const status of ["damaged", "missing"]) {
    const [old, report] = legacy(status),
      id = report.line.item.id;
    const b = apply(old, "stage", { stage: "delivery" });
    const review = F.record("separate", b, id, "items");
    const target = review.apply(
      structuredClone(b),
      dataFor({ choice: "shipment", confirmed: true }),
    );
    assert.equal(target.anchor, `${status === "damaged" ? "home" : "unpack"}-${id}`);
  }
});
