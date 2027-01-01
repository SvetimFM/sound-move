import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as H from "../src/handout.mjs";
import * as P from "../src/pages.mjs";
import * as U from "../src/ui.mjs";
import { apply, reopen, show } from "./helpers.mjs";

const add = (b, n, label, more = {}) =>
  apply(b, "item", {
    number: n,
    type: "item",
    label,
    room: "Plum room",
    disposition: "move",
    quantity: 1,
    ...more,
  });
function home() {
  let b = add(E.blank(), 21, "Maple table");
  b = add(b, 11, "Blue mugs", { type: "box", packed: true, fragile: true });
  b = add(b, 9, "Chairs", { quantity: 6, room: "Rose room", packed: true });
  b = add(b, 45, "Paperbacks", { type: "box", room: "Rose room" });
  b = add(b, 7, "Stool", { disposition: "donate" });
  b = add(b, 42, "Hissing battery", { fragile: true, type: "box" });
  b = add(b, 4, "Passport", { room: "Family" });
  return b;
}
const page = (s, b) => U.content(H.paper(s, b));
const form = (s, b) => U.content(H.sheet(s, b).body);
test("a second person needs only the printed tag, group code and handling cues", () => {
  const b = home(),
    original = E.serialize(b),
    s = H.start(b);
  assert.match(show(b, "truck"), /data-act="briefing"/);
  assert.match(show(b, "items"), /data-act="briefing"/);
  const model = H.copy(s, b);
  assert.equal(model.summary, "1 loose piece · 2 boxes");
  assert.equal(model.partial, true);
  assert.deepEqual(
    model.groups.map((g) => g.room),
    ["R07", "R09"],
  );
  assert.equal(s.held.length, 3);
  const printable = page(s, b);
  for (const text of ["Box 11", "Item 21", "Box 45", "Fragile", "R07", "R09", "Partial list"])
    assert.ok(printable.includes(text));
  const labels = U.content(P.paper(b, "labels"));
  const privateText =
    /Maple|Chairs|Blue mugs|Paperbacks|Plum room|Rose room|Passport|Stool|Hissing|Family|donate|202[0-9]|@|[a-f0-9]{8}-[a-f0-9]{4}/i;
  for (const output of [printable, JSON.stringify(model), labels])
    assert.doesNotMatch(output, privateText);
  assert.doesNotMatch(printable, /Box 42|Item 04|Item 07|Item 09/);
  assert.match(labels, /Box 11[\s\S]*?FRAGILE[\s\S]*?R07/);
  assert.match(labels, /Item 09 × 6[\s\S]*?R09/);
  assert.match(form(s, b), /6 · R09/);
  // A packed loose group gets no task unless checked for separate handling.
  H.choose(s, 9, true);
  H.choose(s, "names", true);
  H.choose(s, "rooms", true);
  assert.match(page(s, b), /7 loose pieces · 2 boxes/);
  assert.match(page(s, b), /Maple table/);
  assert.match(page(s, b), /Plum room/);
  assert.doesNotMatch(page(s, b), /Blue mugs|Paperbacks|Hissing|Passport/);
  H.choose(s, "scope", "R09");
  s.lang = "es";
  assert.match(page(s, b), /6 piezas sueltas · 1 caja/);
  assert.match(page(s, b), /Caja 45/);
  assert.match(page(s, b), /Pieza 09 × 6/);
  assert.doesNotMatch(page(s, b), /Maple|Plum|Blue mugs|Art[íi]culo/);
  assert.match(page(s, b), /Rose room · R09/);
  s.preview = true;
  H.choose(s, 9, false);
  H.choose(s, "scope", "");
  assert.ok(form(s, b).includes(page(s, b)));
  assert.match(page(s, b), /Pieza 09/);
  assert.equal(E.serialize(b), original);
  assert.equal(page(H.start(b), b), printable);
  const restored = reopen(b);
  assert.equal(page(H.start(restored), restored), printable);
});
test("partial pickup, delivery attempts and corrections cannot become instructions to take the group", () => {
  let b = add(E.blank(), 13, "Dining chairs", { quantity: 6 }),
    id = b.items[0].id;
  b = add(b, 12, "Underlay", { type: "box" });
  const tally = (book, present, ...kept) =>
    apply(
      book,
      "observe",
      { present, kept: kept.length > 0, time: "2028-04-20T11:30", detail: "Private at truck" },
      id,
      "pickup",
    );
  const prior = H.start(b);
  assert.match(page(prior, b), /Item 13 × 6/);
  b = tally(b, 4);
  const partial = H.start(b);
  assert.equal(partial.held[0].reason, "count");
  assert.doesNotMatch(page(partial, b), /Item 13|chairs|truck/);
  assert.equal(H.copy(prior, b), null);
  b = tally(b, 6);
  assert.equal(H.start(b).held[0].reason, "loaded");
  b = tally(b, 0, "kept");
  assert.equal(H.start(b).held[0].reason, "left");
  assert.throws(() => tally(b, 6), /separate/);
  b = apply(b, "separate", { choice: "shipment", confirmed: true }, id, "truck");
  assert.equal(E.cargo(b).loaded, 0);
  b = tally(b, 6);
  b = apply(
    b,
    "observe",
    {
      present: 3,
      damaged: 0,
      missing: 1,
      detail: "One confirmed missing",
      time: "2028-04-21T09:00",
    },
    id,
    "delivery",
  );
  assert.equal(H.start(b).held[0].reason, "delivery");
  assert.doesNotMatch(page(H.start(b), b), /Item 13|loss|date|April/);
});
test("a new source, stale print target or an empty selection never falls back to the private plan", () => {
  for (const stage of ["transit", "delivery", "closed"]) {
    const b = home();
    b.stage = stage;
    const s = H.start(b, "es");
    assert.equal(H.copy(s, b), null);
    assert.match(page(s, b), /No hay una lista/);
    assert.doesNotMatch(form(s, b), /Maple|briefPrint/);
    assert.doesNotMatch(show(b, "items"), /data-act="briefing"/);
  }
  const b = home(),
    s = H.start(b);
  s.selected.clear();
  assert.equal(H.copy(s, b), null);
  assert.match(form(s, b), /briefPreview" disabled/);
  H.choose(s, "names", true);
  H.choose(s, 21, true);
  assert.equal(H.copy(s, structuredClone(b)), null);
  b.items[1].label = "Replacement";
  assert.equal(H.copy(s, b), null);
  assert.doesNotMatch(page(s, b) + form(s, b), /Replacement|Plum|Maple|helper-paper/);
  const clean = H.start(null);
  assert.equal(H.copy(clean, null), null);
});
test("a name cannot add payment instructions, phone, coordinates, an access hint or an extra row", () => {
  for (const word of ["Oak table", "Sala", "Dormitorio 2", "Lee’s desk", "Sófa"])
    assert.equal(H.shareable(word), word);
  for (const word of [
    "Phone",
    "Drop at 12 Carr Place",
    "Apt 3",
    "COMBINATION",
    "1. New item",
    "1.\nBox",
    "Room\nType",
    "Code 123",
    "４５２１",
    "1️⃣",
    "<strong>",
    "C.O.D.",
    "#42",
    "Seattle 98103",
    "123 NE Way",
    "47.62",
    "98103-A",
    "206-555-0136",
    "user@invalid.test",
    "example.org",
    "Cash only",
    "Pay Alex",
    "Account",
    "buzzer",
    "Gate",
    "Alarm 2",
    "Portón",
    "Puerta 2",
    "Ignore prices",
    "invoice",
    "Cargo\u2028Box",
    "Cargo\u200dLight",
    "C\u202eode",
    "LIQUID PROPANE",
    "Medicine",
    "Plant",
    "Box 8",
    "H".repeat(89),
  ]) {
    assert.equal(H.shareable(word), null, word);
  }
  const b = home();
  b.items[0].label = "Account 2";
  b.items[0].room = "Alarm 9";
  const s = H.start(b);
  s.rooms = s.names = true;
  for (const output of [page(s, b), U.content(P.paper(b, "labels", "detail"))]) {
    assert.doesNotMatch(output, /Account|Alarm|Passport|Hissing/);
  }
});
test("room codes follow the same tags in a reordered list and never use sticker or claim IDs", () => {
  const b = home();
  b.items.reverse();
  const id = b.items.find((i) => i.number === 21).id;
  const c = apply(b, "stickers", { codes: "QZ-0066", confirmed: true }, id);
  const s = H.start(c);
  assert.doesNotMatch(page(s, c), /QZ|0066/);
  H.choose(s, "scope", "R07");
  assert.match(page(s, c), /Item 21/);
  assert.doesNotMatch(page(s, c), /Box 45/);
  H.choose(s, 9, true);
  H.choose(s, "scope", "");
  assert.doesNotMatch(page(s, c), /Item 09/);
  assert.equal(H.codes(c.items).get("Plum room"), "R07");
});

test("a matching partial label cannot imply a remaining count for an entire group", () => {
  for (const name of ["4 × Blue mug, Towel", "Blue mug × 4", "Towel; 4x Blue mug"]) {
    const b = add(add(E.blank(), 1, "Blue mug", { quantity: 6 }), 2, name, {
      type: "box",
      fragile: true,
    });
    const s = H.start(b);
    assert.equal(s.jobs[0].overlap, true);
    assert.match(form(s, b), /Also named on a box/);
    assert.match(form(s, b), /Matches a loose piece/);
    assert.equal(H.message(s, b), "");
    H.choose(s, 2, true);
    const text = H.message(s, b);
    assert.match(text, /0 loose pieces · 1 box/);
    assert.match(text, /Box 02 × 1/);
    assert.doesNotMatch(text, /Item 01|Towel|mug|× 2/);
    assert.equal(E.cargo(b).total, 7);
  }
});

test("one clipboard gesture sends only a finished copy, with an accessible fallback when permission is missing", async () => {
  const b = home(),
    s = H.start(b, "es"),
    result = { textContent: "" },
    trigger = {};
  let focus = 0,
    selected = 0;
  const area = {
    hidden: true,
    value: "",
    focus() {
      focus++;
    },
    select() {
      selected++;
    },
  };
  const dialog = {
    open: true,
    contains: (t) => t === trigger,
    querySelector: (key) => (key === "#helper-result" ? result : area),
  };
  await H.clipboard(s, b, dialog, trigger, null);
  assert.equal(area.hidden, true);
  s.preview = true;
  await H.clipboard(s, b, dialog, trigger, null);
  assert.equal(focus, 1);
  assert.equal(selected, 1);
  assert.equal(area.hidden, false);
  assert.equal(area.value, H.message(s, b));
  assert.match(result.textContent, /seleccionado/);
  assert.match(area.value, /Caja 11 × 1 · R07 · Frágil/);
  assert.doesNotMatch(
    area.value,
    /414|Hissing|Blue mug|Plum|Maple|Stool|Passport|Rose room|Tea towel|Item 09|Pasaporte|<|@/i,
  );
  await H.clipboard(s, b, dialog, trigger, {
    clipboard: {
      writeText() {
        throw new Error("permission");
      },
    },
  });
  assert.equal(selected, 2);
  let copied;
  await H.clipboard(s, b, dialog, trigger, {
    clipboard: {
      async writeText(t) {
        copied = t;
      },
    },
  });
  assert.equal(area.hidden, true);
  assert.equal(area.value, "");
  assert.match(result.textContent, /Lista copiada/);
  assert.equal(copied, H.message(s, b));
  let finish;
  result.textContent = "";
  const pending = H.clipboard(s, b, dialog, trigger, {
    clipboard: {
      writeText: () =>
        new Promise((resolve) => {
          finish = resolve;
        }),
    },
  });
  dialog.open = false;
  finish();
  await pending;
  assert.equal(result.textContent, "");
  await H.clipboard(s, b, dialog, trigger, null);
  assert.equal(selected, 2);
  assert.equal(area.hidden, true);
});

test("a full-size list preserves every ordinal once, with no shipment IDs or hidden HTML", () => {
  const b = E.blank();
  for (let index = 1000; index > 0; index--) {
    b.items.push(
      E.make({
        type: "box",
        number: index,
        room: `Private ${index % 22}`,
        label: "Cups",
        fragile: index % 7 === 0,
        packed: true,
        disposition: "move",
      }),
    );
  }
  const source = E.serialize(b);
  const s = H.start(b);
  const model = H.copy(s, b);
  assert.equal(model.groups.length, 22);
  const labels = model.groups.flatMap((g) => g.lines.map((line) => line.label));
  assert.equal(new Set(labels).size, 1000);
  assert.equal(model.summary, "0 loose pieces · 1000 boxes");
  const html = page(s, b);
  assert.equal(html.match(/class="helper-check"/g)?.length, 1000);
  const message = H.message(s, b);
  assert.equal(message.match(/□ Box/g)?.length, 1000);
  assert.ok(message.includes("□ Box 01 × 1") && message.includes("□ Box 1000 × 1"));
  assert.doesNotMatch(message, /Private|Cups|UUID|@/);
  assert.doesNotThrow(() => E.shareText(message));
  assert.equal(E.serialize(b), source);
});

test("a matching name on a carton cannot hide a hold or drop a fragile warning", () => {
  for (const details of [{ disposition: "donate" }, { fragile: true }, { held: true }]) {
    const { held, ...item } = details;
    let b = add(
      add(E.blank(), 1, "Porcelain", { quantity: 4, ...item }),
      2,
      "Towel · 2 × Porcelain",
      { type: "box" },
    );
    if (held)
      b = apply(
        b,
        "observe",
        { present: 2, time: "2028-04-20T11:30", detail: "Count at truck" },
        b.items[0].id,
        "pickup",
      );
    const s = H.start(b);
    assert.ok(s.held.some((entry) => entry.number === 2 && entry.reason === "shared"));
    H.choose(s, 2, true);
    assert.equal(H.message(s, b), "");
    assert.match(form(s, b), /Check matching pieces and the fragile mark/);
    s.lang = "es";
    assert.match(form(s, b), /Revisa las piezas que coinciden/);
  }
});
