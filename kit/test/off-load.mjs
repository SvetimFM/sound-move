import * as E from "../src/engine.mjs";
import { apply, reopen } from "./helpers.mjs";

// A fictional, test-only copy. Use the browser's handlers and replace clocks
// and IDs deterministically so fixtures from unrelated time zones compare.
export function offLoadExample() {
  let b = E.blank();
  Object.assign(b.profile, {
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Kent",
    toState: "WA",
    method: "professional",
    pickupOn: "2027-04-20",
    deliveryOn: "2027-04-21",
  });
  b = apply(b, "list", {
    lines:
      "Room,Item,Quantity,Type,Plan\nOffice,Camera,1,Item,Move\nBedroom,Lamps,2,Item,Move\nHall,Records,1,Box,Move\nDining,Chairs,4,Item,Move\nStudy,Desk,1,Item,Move\nDen,Rug,1,Item,Move\nYard,Stool,1,Item,Donate",
  });
  const [camera, lamps, box, chairs, desk, rug] = b.items;
  const save = (action, values, row, source) => {
    b = apply(b, action, values, row?.id, source);
  };
  const hold = (row, group = false) =>
    save(
      "observe",
      { time: "2027-04-20T11:30", ...(group ? { kept: true } : { status: "withheld" }) },
      row,
      "pickup",
    );
  const decide = (row, choice, count) =>
    save("separate", { choice, count, confirmed: true }, row, "truck");
  const place = (row, room) => save("placement", { room, careOn: "2028-02-29" }, row);
  for (const [home, day] of [
    ["old", "2027-04-22"],
    ["new", "2027-04-19"],
  ]) {
    const review = E.reviewUtilityDay(b, home, day);
    b = E.update(b, (n) => E.addUtilityDay(n, review, b));
    const booking = E.utilityStop(b, home).bookingID;
    b = E.update(b, (n) => n.done.push(`services-${home}`, `booking-${booking}`));
  }
  save("stage", { stage: "pickup" });
  save("stickers", { codes: "B-003, B-004", confirmed: true }, lamps);
  hold(camera);
  hold(lamps, true);
  hold(box);
  hold(chairs, true);
  decide(chairs, "shipment");
  hold(chairs, true);
  decide(chairs, "shipment");
  save("observe", { present: "3", time: "2027-04-20T12:10" }, chairs, "pickup");
  save("observe", { status: "loaded", time: "2027-04-20T12:15" }, desk, "pickup");
  hold(rug);
  save("stage", { stage: "delivery" });
  decide(camera, "here");
  place(camera, "Photo studio");
  decide(camera, "apart");
  decide(lamps, "here", "2");
  place(lamps, "Reading room");
  decide(box, "here");
  save("unpack", { present: "2", damaged: "1", missing: "1", time: "2027-04-21T11:00" }, chairs);
  save("unpack", { status: "missing", time: "2027-04-21T11:05" }, desk);
  // A saved delivery from an older client. Current editors must refuse this.
  b.conditions.push(
    E.make({
      subjectId: rug.id,
      status: "damaged",
      detail: "Keep the original report",
      offerId: null,
    }),
  );
  b = reopen(b);
  const problem = E.issues(b).find((record) => record.line.item.id === rug.id);
  b = apply(
    b,
    "issue",
    { state: "submitted", amount: "94.32", remedy: "Estimate for repair" },
    problem.id,
  );
  save("stage", { stage: "closed" });
  let counter = 0;
  const map = new Map();
  const wire = JSON.parse(E.serialize(b), (_key, v) => {
    if (v?.id && v.occurredAt) {
      counter++;
      map.set(v.id, `d45c8a9c-0470-4ba7-a227-${String(counter).padStart(12, "0")}`);
      v.occurredAt = new Date(Date.UTC(2027, 3, 21, 20, 0, counter)).toISOString();
    }
    return v;
  });
  const stable = JSON.stringify(wire).replaceAll(
    /[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}/gu,
    (v) => map.get(v),
  );
  return E.serialize(E.parseBook(stable));
}
