import assert from "node:assert/strict";
import test from "node:test";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as P from "../src/parking.mjs";
import * as S from "../src/streets.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor, reopen, show } from "./helpers.mjs";

function blank() {
  const b = E.blank();
  Object.assign(b.profile, {
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Seattle",
    toState: "WA",
    pickupOn: "2027-03-15",
    deliveryOn: "2027-03-22",
  });
  return E.validate(b);
}
const complete = (b) =>
  E.update(
    b,
    (n) =>
      (n.done = E.tasks(n)
        .filter((x) => (!!x.link && ["container", "curb"].includes(x.link)) || x.key === "supplies")
        .map((x) => x.key)),
  );

test("calendar protects the household and tasks reopen only for a material change", () => {
  const b = complete(blank());
  assert.deepEqual(E.streetStops(b), [
    { stop: "pickup", day: "2027-03-15", container: false },
    { stop: "delivery", day: "2027-03-22", container: false },
  ]);
  const task = (b, k) => E.tasks(b).find((x) => x.key === k);
  assert.ok(task(b, "post-pickup").done && task(b, "post-delivery").done);
  assert.equal(task(b, "post-pickup").day, "2027-03-11");
  const next = reopen(E.update(b, (n) => (n.profile.pickupOn = "2027-03-16")));
  assert.ok(
    !task(next, "post-pickup").done &&
      task(next, "post-delivery").done &&
      task(next, "supplies").done,
  );
  const change = E.update(next, (n) => (n.profile.method = "container"));
  assert.equal(task(change, "container-delivery").done, false);
  assert.equal(task(change, "post-delivery").done, false);
  const old = E.update(change, (n) => (n.profile.method = "professional"));
  assert.equal(task(old, "curb-delivery").done, false);
  const newSite = apply(b, "profile", {
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Seattle",
    toState: "WA",
    method: b.profile.method,
    pickup: b.profile.pickupOn,
    delivery: b.profile.deliveryOn,
    differentSites: true,
  });
  assert.equal(task(newSite, "post-pickup").done, false);
  assert.equal(task(newSite, "post-delivery").done, false);
  const box = apply(b, "rental", {
    vendor: "Example Storage",
    kind: "container",
    startFirst: "2027-03-09",
    endFirst: "2027-03-17",
  });
  assert.equal(task(box, "container-pickup").day, "2027-02-16");
  assert.equal(task(box, "post-pickup").day, "2027-03-06");
  assert.equal(task(box, "post-delivery").day, "2027-03-19");
  assert.equal(task(box, "post-delivery").done, false);
  const recheck = complete(box);
  const revised = E.update(recheck, (n) =>
    n.bookings.push(
      E.make({
        kind: "parking_origin",
        label: "Fictional Parking",
        startOn: "2027-03-08",
        endOn: "2027-03-09",
        supersedesId: null,
      }),
    ),
  );
  assert.equal(task(revised, "post-pickup").done, false);
  assert.equal(task(revised, "post-delivery").done, true);
  const calendar = E.calendar(revised, new Date("2027-01-15T15:00:00Z"));
  assert.match(calendar, /20270305/);
  assert.doesNotMatch(
    calendar,
    /Example Storage|Fictional Parking|HG0007|206-684|Parking at Seattle|Pacific Time/,
  );
  assert.equal(reopen(b).format, "homer.seattle/1");
});
test("switching languages keeps an unsaved worksheet. Closing starts fresh", () => {
  const b = blank(),
    before = E.serialize(b);
  assert.match(show(b, "plan"), /Plan Seattle parking/);
  for (const end of ["pickup", "delivery"])
    for (const purpose of ["notice", "parking"])
      assert.ok(show(b, "plan").includes(`Check ${end} ${purpose}`));
  const stops = E.streetStops(b);
  const screen = P.sheet(stops, "pickup");
  assert.equal(screen.temporary, true);
  const markup = U.content(F.sheet(screen));
  assert.ok(
    markup.includes("Use pickup · 2027-03-15") && markup.includes("Use delivery · 2027-03-22"),
  );
  const fd = dataFor({
    city: "inside",
    equipment: "truck",
    space: "unpaid",
    day: "2027-03-15",
    clock: "0800",
  });
  const es = P.toggle(screen, fd);
  const body = U.content(F.sheet(es));
  assert.ok(body.includes("0800") && body.includes("Dentro de los límites"));
  assert.match(body, /selected>Estacionamiento normal gratuito/);
  assert.match(body, /Mostrar|Ver pasos/);
  assert.match(body, /2027-03-15/);
  const result = U.content(P.result(P.values(fd), "es", Date.parse("2027-03-10T12:00:00Z")));
  assert.match(result, /2027-03-12 07:00/);
  assert.match(result, /dos letreros/);
  assert.doesNotMatch(result, /Apply at least|Moving truck|Processing/);
  const opened = U.content(F.sheet(P.sheet()));
  assert.doesNotMatch(opened, /2027-03-15|selected>Moving truck|selected>Paid curb|value="0800"/);
  assert.equal(E.serialize(b), before);
});
test("results never route private, personal or uncertain cases through a truck application", () => {
  for (const city of S.choices.city)
    for (const space of S.choices.space)
      for (const equipment of S.choices.equipment)
        for (const lang of ["en", "es"]) {
          const d = { city, equipment, space, day: "2027-11-08", time: "0800" };
          const plan = S.plans[S.path(d)];
          const result = U.content(P.result(d, lang, Date.parse("2027-11-05T18:00:00Z")));
          assert.equal(P.visible(d).clock, !!plan.clock);
          assert.equal(result.includes("2027-11-05 09:00"), !!plan.clock && plan.clock !== "zone");
          assert.equal(result.includes("2027-11-07 08:00"), !!plan.clock);
          assert.equal(
            result.includes("(RAP)"),
            city === "inside" && equipment === "truck" && ["paid", "unpaid"].includes(space),
          );
          assert.equal(result.includes("href="), plan.links.length + plan.calls.length > 0);
          for (const url of result.matchAll(/href="([^"]*)"/g))
            assert.ok(
              Object.values(S.sites).includes(url[1]) ||
                Object.values(S.numbers).some((n) => url[1] === `tel:${n}`),
            );
          assert.equal(
            (result.match(/referrerpolicy="no-referrer"/g) || []).length,
            plan.links.length,
          );
          assert.doesNotMatch(
            result,
            /undefined|data-act="(?:save|copy|calendar|print)|<form |name="address"/,
          );
        }
});
test("malformed clocks and unknown choices are never echoed", () => {
  const bad = "<img src=x onerror=alert(1)>";
  const first = P.values(
    dataFor({ city: bad, equipment: bad, space: "paid", day: bad, clock: bad }),
  );
  assert.equal(first.city, "unsure");
  const msg = U.content(P.result(first, "en"));
  assert.doesNotMatch(msg, /img|onerror|Sign in|24 hours/);
  const result = U.content(P.result({ ...first, city: "inside", equipment: "truck" }, "en"));
  assert.match(result, /Check both the day and time/);
  assert.doesNotMatch(result, /onerror|0800/);
});
