import assert from "node:assert/strict";
import * as Y from "../src/costs.mjs";
import * as E from "../src/engine.mjs";
import * as F from "../src/forms.mjs";
import * as W from "../src/rates.mjs";
import * as U from "../src/ui.mjs";
import { apply, dataFor } from "./helpers.mjs";

// A fictional move with independent raw inputs for the fraction test case
// named “Seattle renter with help at both ends”. Use the actual form handlers.
const costs = [
  ["transport", "whole_move", "day", "85", "95", { low: 2, high: 3, count: 1 }],
  ["travel", "trip", "mile", "0.99", "1.29", { low: 102, high: 205, allowance: 100 }],
  ["travel", "trip", "fuel", "4.05", "4.68", { low: 102, high: 205, mpgLow: 8, mpgHigh: 12 }],
  [
    "labor",
    "pickup",
    "worker_time",
    "55",
    null,
    {
      low: 61,
      high: 126,
      count: 2,
      travelLow: 0,
      travelHigh: 15,
      minimum: 120,
      recording: "up",
      increment: 15,
    },
  ],
  [
    "labor",
    "delivery",
    "worker_time",
    "39.99",
    "45.99",
    { low: 82, high: 97, count: 3, travelLow: 15, travelHigh: 29, minimum: 0, recording: "minute" },
  ],
  ["supplies", "packing", "fixed", "130.99", "145", {}],
];

export function familyMove(demo = false) {
  let b = E.blank();
  b.demo = demo;
  let day = "2028-02-03",
    tick = 0;
  const ids = new Map(),
    stamps = new Map();
  function changed() {
    // IDs and local clocks are the only non-reproducible outputs. Use invented
    // times that show what happened before pickup, in transit and on arrival.
    JSON.stringify(b, (_key, value) => {
      if (value?.id && value.occurredAt && !ids.has(value.id)) {
        ids.set(value.id, `a045af15-e80d-41f0-ab85-${String(ids.size + 1).padStart(12, "0")}`);
        stamps.set(
          value.id,
          new Date(Date.parse(`${day}T17:00:00.000Z`) + 230013 * ++tick).toISOString(),
        );
      }
      return value;
    });
  }
  const save = (...args) => {
    b = apply(b, ...args);
    changed();
  };
  const rental = { title: "Rental with help", method: "rental" };
  save("profile", {
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Tacoma",
    toState: "WA",
    pickup: "2028-02-28",
    delivery: "2028-02-29",
    method: "professional",
  });
  save("lead", {
    name: "Example North",
    tradeName: "Example North Moving",
    role: "carrier",
    origin: "referral",
    permit: "HG00061",
    confirmed: true,
  });
  const lead = b.planning.leads[0].id;
  save("contact", { kind: "called", followUpOn: "2028-02-05" }, lead);
  save("lead", { name: "Example Assembly", role: "labor", origin: "other", confirmed: true });
  save("contact", { kind: "replied" }, b.planning.leads[1].id);
  save("item", {
    number: 1,
    type: "item",
    label: "Dining chairs",
    room: "Comedor",
    disposition: "move",
    quantity: 6,
    packed: true,
  });
  save("list", { type: "box", room: "Library", lines: "Cookbooks" });
  const [chairs, carton] = b.items.map((i) => i.id);
  save(
    "size",
    {
      sizeBasis: "each",
      lowCuFt: "5.29",
      highCuFt: "7.17",
      lowLb: "14.29",
      highLb: "16.55",
      longestIn: "42",
    },
    chairs,
  );
  save("access", { originStairs: 2, destinationElevator: "yes", "need-assembly": true });
  day = "2028-02-05";
  save(
    "contact",
    { kind: "survey", surveyOn: "2028-02-10", followUpOn: "2028-02-12", replace: true },
    lead,
  );
  day = "2028-02-11";
  save(
    "leadOffer",
    {
      kind: "estimate",
      vendor: "Example North Moving",
      role: "carrier",
      identifier: "HG00061",
      total: "1,893.01",
      deposit: "228.55",
      quoteType: "binding",
      valuation: "unknown",
      written: true,
      surveyed: true,
      pickup1: "2028-02-28",
      delivery1: "2028-02-29",
      volumeCuFt: "41.92",
    },
    lead,
  );
  const offer = b.offers[0].id;
  save(
    "check",
    {
      result: "matched",
      registeredName: "Example North Moving",
      registration: "HG00061",
      authority: "carrier_active",
      phoneOffered: "206-555-0133",
      phoneListed: "206-555-0144",
      callback: "denied",
    },
    offer,
    "company",
  );
  save(
    "scope",
    {
      boxBasis: "numbered",
      quotedBoxes: 1,
      [`count-${chairs}`]: 4,
      "answer-stairs": "extra",
      "low-stairs": "40.75",
      "high-stairs": "58.01",
      "answer-elevator": "included",
      "answer-assembly": "excluded",
    },
    offer,
  );
  save("choose", {}, offer);
  save("rental", {
    kind: "labor",
    vendor: "Example Assembly",
    workers: 2,
    hours: "2.5",
    fromCity: "Tacoma",
    startFirst: "2028-02-29",
    total: "120.25",
  });
  const help = b.worksheets.reservations[0].id;
  save("costOption", {
    title: "Quoted move",
    method: "professional",
    offerId: offer,
    [`booking-${help}`]: true,
  });
  save("costOption", rental);
  const option = b.planning.costs[1].id;
  for (const [category, part, basis, rateLow, rateHigh, units] of costs) {
    const fd = dataFor({ category, part, basis, rateLow, rateHigh, ...units });
    const form = F.record("rate", b, option, "");
    const fields =
      U.content(form.body) +
      U.content(Y.rateFields(basis)) +
      (units.recording ? U.content(Y.timeRule(units.recording)) : "");
    for (const name of fd.keys()) assert.ok(fields.includes(`name="${name}"`));
    b = E.update(b, (n) => form.apply(n, fd));
    changed();
  }
  save(
    "coverage",
    { ...Object.fromEntries(Object.keys(W.AREAS).map((k) => [k, true])), aligned: true },
    option,
  );
  day = "2028-02-14";
  save(
    "entry",
    {
      kind: "payment",
      amount: "228.55",
      offerId: offer,
      reason: "Reported deposit",
      time: `${day}T10:15`,
    },
    "payment",
  );
  day = "2028-02-28";
  save("stickers", { codes: "B-003, B-004, B-005, B-006, B-007, B-008", confirmed: true }, chairs);
  save("stickers", { codes: "B-03", confirmed: true }, carton);
  save(
    "observe",
    { present: 5, time: `${day}T12:00`, detail: "Counted at pickup" },
    chairs,
    "pickup",
  );
  save("observe", { status: "loaded", time: `${day}T12:20` }, carton, "pickup");
  save(
    "entry",
    {
      kind: "extra_requested",
      amount: "235.99",
      offerId: offer,
      reason: "More space",
      time: `${day}T12:50`,
      volumeCuFt: "51.47",
    },
    "extra_requested",
  );
  day = "2028-02-29";
  save(
    "observe",
    { present: 3, damaged: 1, missing: 2, time: `${day}T12:30`, detail: "One split leg" },
    chairs,
    "delivery",
  );
  save("observe", { status: "received", time: `${day}T12:34` }, carton, "delivery");
  const issue = E.issues(b).find((i) => i.kind === "missing").id;
  save("loss", { replacementCost: "299.22", repairEstimate: "85.11" }, issue);
  save("issue", { state: "open", remedy: "Trace and repair", amount: "384.33" }, issue);
  save("stage", { stage: "delivery" });
  const file = E.serialize(b);
  const wire = JSON.parse(file, (_key, v) => {
    if (v?.id && v.occurredAt) v.occurredAt = stamps.get(v.id);
    return v;
  });
  const stable = JSON.stringify(wire).replaceAll(
    /[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}/g,
    (v) => ids.get(v),
  );
  return E.serialize(E.parseBook(stable));
}

export function withHourlyEntries() {
  let b = E.parseBook(familyMove());
  const option = b.planning.costs[1].id;
  for (const [index, part, units] of [
    [3, "pickup", { count: 2 }],
    [4, "delivery", {}],
  ]) {
    const form = F.record("rate", b, option, String(index));
    const fd = dataFor({
      category: "labor",
      part,
      basis: units.count ? "worker_time" : "crew_time",
      recording: "nearest",
      rateLow: units.count ? "55.37" : "180",
      low: "61",
      travelLow: "0",
      minimum: units.count ? "65" : "60",
      ...units,
    });
    b = E.update(b, (n) => {
      form.apply(n, fd);
      n.planning.costs[1].occurredAt = `2028-03-02T17:00:0${index}.000Z`;
    });
  }
  return E.serialize(b);
}
