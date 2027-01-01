import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { destination, source } from "../make-overnight.mjs";
import * as E from "../src/engine.mjs";
import * as V from "../src/nightview.mjs";
import * as W from "../src/nightwords.mjs";
import * as O from "../src/overnight.mjs";
import * as U from "../src/ui.mjs";
import { guide, reopen, show } from "./helpers.mjs";

const vector = (name) =>
  readFileSync(new URL(`../../schemas/vectors/${name}.json`, import.meta.url), "utf8");
const cases = JSON.parse(vector("first-night"));
const kept = () =>
  E.update(E.parseBook(vector("seattle-off-load")), (n) => {
    n.stage = "delivery";
  });
const html = (s) => U.content(V.sheet(s).body);

function trip(example) {
  const { from, to, pickup, delivery, stage, method, elevator } = example;
  if (!stage) return null;
  const b = E.blank();
  b.profile = { ...b.profile, fromState: from, toState: to, method };
  b.stage = stage;
  if (method === "professional") {
    b.selected = "carrier";
    b.offers = [
      {
        id: b.selected,
        terms: {
          pickup: pickup && E.windowOf(...pickup),
          delivery: delivery && E.windowOf(...delivery),
        },
      },
    ];
  } else {
    b.profile.pickupOn = pickup?.[0] ?? null;
    b.profile.deliveryOn = delivery?.[0] ?? null;
  }
  if (elevator)
    b.bookings = [{ id: "visit", kind: "elevator_origin", startOn: elevator, endOn: elevator }];
  return b;
}
const fullBag = (b) => {
  const s = O.start(b, "en", "bag");
  for (const key of W.lists.bag) assert.equal(O.set(s, key, true), true);
  return s;
};
function save(b, s) {
  return E.update(b, (n) => O.finish(n, b, s));
}
test("fifteen shared journeys use calendar days, both window ends and the real route and method", () => {
  assert.equal(cases.trips.length, 15);
  for (const x of cases.trips) {
    const b = trip(x);
    const s = O.start(b);
    assert.equal(s.route, x.route, x.name);
    assert.equal(s.step, x.step, x.name);
    assert.equal(s.gap.key, x.gap, x.name);
    assert.equal(s.gap.nights ?? null, x.nights, x.name);
    assert.deepEqual(W.lists[s.method], x.transport, x.name);
    for (const lang of ["en", "es"]) {
      const t = W.text(lang);
      const part = O.start(b, lang, "leave");
      const body = html(part);
      for (const key of x.transport) assert.ok(body.includes(t[key]), x.name);
      assert.equal(
        body.includes(W.links.stateGuide),
        x.route === "washington" && x.method === "professional",
        x.name,
      );
      assert.equal(
        body.includes(W.links.federal),
        x.route === "interstate" && x.method === "professional",
        x.name,
      );
      const home = html(O.start(b, lang, "night"));
      assert.ok(home.includes(t[x.gap].replace("#", String(x.nights))), x.name);
      if (!["same", "single", "many"].includes(x.gap)) assert.doesNotMatch(home, /202[0-9]/);
    }
  }
});
test("an unscheduled trip can choose its own transport without keeping answers for the wrong method", () => {
  const s = O.start(null);
  assert.equal(s.reminder, "none");
  assert.equal(s.checked.size, 0);
  O.hop(s, "leave");
  assert.equal(O.set(s, "carrier", true), false);
  assert.equal(O.select(s, "professional"), true);
  assert.equal(O.set(s, "carrier", true), true);
  assert.equal(O.set(s, "outside", true), true);
  assert.equal(O.select(s, "rental"), true);
  assert.equal(O.counts(s).done, 1);
  assert.deepEqual([...s.checked], ["outside"]);
  assert.equal(O.select(s, "__proto__"), false);
  assert.doesNotMatch(html(s), /Match the company|bill of lading|night-finish/);
  assert.equal(O.select(O.start(kept()), "rental"), false);
  assert.equal(O.ready(fullBag(null)), false);
  assert.throws(() => O.finish(null, null, s));
});
test("saving the bag is explicit, reversible, stays out of other records and respects reviews and paper copies", () => {
  const b = kept();
  const s = O.start(b, "en", "bag");
  assert.equal(O.ready(s), false);
  assert.equal(O.set(s, "handover", true), false);
  assert.equal(O.set(s, "documents", "true"), false);
  assert.match(html(s), /id="night-finish"[^>]*disabled/);
  assert.throws(() => save(b, s), /Review every item/);
  for (const k of W.lists.bag) {
    O.set(s, k, true);
    O.set(s, k, true);
  }
  assert.equal(O.ready(s), true);
  assert.deepEqual(O.counts(s), { total: 6, done: 6 });
  O.set(s, "phone", false);
  assert.equal(O.ready(s), false);
  assert.equal(O.hop(s, "jump"), "phone");
  O.hop(s, "lang");
  assert.match(html(s), /5 de 6/);
  O.set(s, "phone", true);
  O.hop(s, "night");
  assert.equal(O.ready(s), false);
  assert.throws(() => save(b, s));
  O.hop(s, "bag");
  const next = save(b, s);
  assert.deepEqual({ ...next, done: b.done }, b);
  assert.deepEqual(next.done, [...b.done, "essentials"]);
  assert.throws(() => save(next, s));
  const copy = reopen(next);
  const old = O.start(copy, "en", "bag");
  assert.equal(old.checked.size, 0);
  assert.equal(old.reminder, "done");
  assert.doesNotMatch(html(old), /night-finish/);
  const undone = E.update(copy, (n) => {
    n.done = n.done.filter((x) => x !== "essentials");
  });
  assert.equal(O.start(undone).reminder, "open");
  const closed = E.update(b, (n) => {
    n.stage = "closed";
  });
  assert.equal(O.ready(fullBag(closed)), false);
  assert.doesNotMatch(html(fullBag(closed)), /night-finish/);
  assert.doesNotMatch(E.serialize(next), /night-finish|entryKeys|My bag|phone dies|night-method/);
  assert.doesNotMatch(
    E.calendar(next),
    /Your bag|phone dies|Reading room|B-003|Camera|storage lockers|lamp/i,
  );
  const withAnswers = JSON.parse(E.serialize(next));
  withAnswers.night = { health: true };
  assert.throws(() => E.parseBook(JSON.stringify(withAnswers)));
});
test("separate household, room edit, time changes and changed plan block a stale sheet. A new appointment does not", () => {
  const b = guide(),
    s = fullBag(b);
  assert.throws(() => save(reopen(b), s));
  for (const patch of [
    (n) => {
      n.items[0].room = "Window seat";
    },
    (n) => {
      n.profile.deliveryOn = "2027-04-23";
    },
    (n) => {
      n.profile.toCity = "Shoreline";
    },
    (n) => {
      n.stage = "closed";
    },
    (n) => {
      n.selected = null;
    },
  ])
    assert.throws(() => save(E.update(b, patch), s), /Reopen/);
  const updated = E.update(b, (n) => {
    n.bookings[0].label = "Visit the office";
  });
  const next = save(updated, s);
  assert.ok(next.done.includes("essentials"));
  assert.equal(next.bookings[0].label, "Visit the office");
  const after = E.update(b, (n) => {
    n.profile.toCity = "Kent";
  });
  const back = E.update(after, (n) => {
    n.profile.toCity = b.profile.toCity;
  });
  assert.throws(() => save(back, s), /Reopen/);
});
test("only original rooms, no private placements, stale loss inference or duplicated contents", () => {
  const b = kept(),
    s = O.start(b, "en", "leave");
  assert.deepEqual(s.counts, { pending: 2, waiting: 1, kept: 4, reported: 2, conflict: 1 });
  assert.deepEqual(s.rooms, ["Bedroom", "Den", "Dining", "Hall", "Office", "Study", "Yard"]);
  const list = html(s);
  assert.doesNotMatch(list, /B-003|Reading room|Camera|Studio|Rug|94[.,]32/);
  assert.match(list, /Pickup still to check/);
  O.hop(s, "night");
  assert.match(html(s), /Delivery still to check/);
  assert.equal((show(b, "truck").match(/data-act="essentials"/g) ?? []).length, 1);
  assert.match(show(b, "plan"), /data-act="essentials" data-id="bag"/);
});
test("1,000 rooms use eight visible checkboxes and one index. The jump control finds the first unchecked room across pages", () => {
  const b = E.blank(),
    room = (i) => `Room ${String(i).padStart(4, "0")}`;
  const raw = Array.from({ length: 1000 }, (_, i) => ({ room: room(i), disposition: "donate" }));
  raw.push({ room: " room 0001 " }, { room: "<img src=x onerror=bad>" });
  let n = 0;
  Object.defineProperty(b, "items", {
    get() {
      n++;
      return raw;
    },
  });
  const s = O.start(b, "en", "leave"),
    before = n;
  assert.equal(s.rooms.length, 1001);
  assert.match(html(s), /&lt;img/);
  assert.doesNotMatch(html(s), /<img/);
  assert.equal(O.set(s, "room-9", true), false);
  for (const k of [...W.lists.professional, ...W.lists.leave]) O.set(s, k, true);
  for (let i = 0; i < 126; i++) {
    const chunk = O.roomPage(s);
    assert.equal(chunk.length, i === 125 ? 1 : 8);
    assert.ok((html(s).match(/data-night="room-/g) ?? []).length <= 8);
    for (const { key } of chunk) O.set(s, key, key !== "room-730");
    O.hop(s, "next");
  }
  assert.equal(O.hop(s, "jump"), "room-730");
  assert.equal(s.page, 91);
  O.set(s, "room-730", true);
  assert.deepEqual(O.counts(s), { total: 1007, done: 1007 });
  assert.equal(O.hop(s, "jump"), null);
  assert.equal(n, before);
});
test("printing the blank copy is independent of the list, route, room names, answers and stored copy", () => {
  const b = kept(),
    s = fullBag(b);
  for (const lang of ["en", "es"]) {
    s.lang = lang;
    const out = U.content(V.paper(lang));
    assert.equal((out.match(/<li>/g) ?? []).length, 19);
    assert.equal((out.match(/class="night-lines"/g) ?? []).length, 2);
    for (const label of ["paperBackup", "paperLast", "paperRooms"])
      assert.ok(out.includes(W.text(lang)[label]));
    assert.match(out, /Homer/);
    assert.ok(out.includes(W.text(lang).entry.replace("&", "&amp;")));
    assert.doesNotMatch(
      out,
      /<form|<input|checked|data-act|<button|<a |2027|Seattle|Kent|Camera|Den\b|Studio|B-00|Reading room|[0-9a-f]{8}-/,
    );
    assert.equal(s.checked.size, 6);
  }
});

test("the native checklist and blank print sheet share one bilingual vocabulary", () => {
  assert.equal(readFileSync(destination, "utf8"), source());
  const used = new Set();
  for (const list of Object.values(W.lists))
    for (const k of list) {
      assert.ok(W.words[k]?.every((text) => text.length > 0));
      assert.equal(used.has(k), false);
      used.add(k);
    }
  assert.deepEqual(W.lists.bag, ["entryKeys", "documents", "health", "phone", "fresh", "trip"]);
  assert.deepEqual(W.lists.leave, ["storage", "outlets", "outside", "handover"]);
  assert.deepEqual(W.lists.night, ["sleep", "basics", "meals", "fallback"]);
});
test("shared guidance for which decisions reopen a generic mark", () => {
  const b = E.update(guide(), (n) => n.done.push("essentials"));
  const edits = {
    unchanged: () => {},
    pickup: (n) => E.changeProfile(n, { ...n.profile, pickupOn: "2027-01-07" }),
    delivery: (n) => E.changeProfile(n, { ...n.profile, deliveryOn: "2027-01-10" }),
    both: (n) =>
      E.changeProfile(n, { ...n.profile, pickupOn: "2027-01-23", deliveryOn: "2027-01-24" }),
    appointment: (n) => {
      n.bookings[0].label = "Front desk check";
    },
    method: (n) => {
      n.profile.method = "container";
      n.selected = null;
    },
    offer: (n) => {
      n.selected = n.offers.find((v) => v.id !== n.selected).id;
    },
    origin: (n) => {
      n.profile.fromCity = "Renton";
    },
    destination: (n) => {
      n.profile.toCity = "Kent";
    },
    clock: (n) => {
      n.bookings[0].occurredAt = "2026-11-03T11:02:00.000Z";
    },
    rooms: (n) => {
      n.items[0].room = "Blue room";
    },
    article: (n) => {
      n.items[0].label = "Practice lamp";
    },
  };
  assert.deepEqual(Object.keys(edits).sort(), Object.keys(cases.reminders).sort());
  for (const [k, update] of Object.entries(edits)) {
    const copy = reopen(E.update(b, update));
    assert.equal(copy.done.includes("essentials"), cases.reminders[k], k);
  }
});
