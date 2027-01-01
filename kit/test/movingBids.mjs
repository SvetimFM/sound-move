import * as E from "../src/engine.mjs";
import { apply } from "./helpers.mjs";

// Real review forms and the regular JSON writer. Keep the fictional
// identifiers and timestamps stable for the native store and UI rehearsal.
export function movingBids(demo = false) {
  let book = E.blank();
  book.demo = demo;
  const map = new Map(),
    times = new Map();
  function save(...args) {
    book = apply(book, ...args);
    JSON.stringify(book, (_k, v) => {
      if (v?.id && v.occurredAt && !map.has(v.id)) {
        const seq = map.size + 1;
        map.set(v.id, `a028d99d-9532-41f0-a3aa-${String(seq).padStart(12, "0")}`);
        times.set(
          v.id,
          new Date(Date.parse("2027-02-18T17:20:00.000Z") + seq * 184009).toISOString(),
        );
      }
      return v;
    });
  }
  save("profile", {
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Portland",
    toState: "OR",
    pickup: "2027-03-10",
    delivery: "2027-03-12",
    method: "professional",
  });
  for (const [number, label, quantity] of [
    [1, "Dining chair", 5],
    [2, "Upright piano", 1],
    [3, "Round table", 1],
    [4, "Table lamp", 1],
  ])
    save("item", { number, type: "item", label, room: "Pine room", disposition: "move", quantity });
  save("book", { kind: "elevator_destination", label: "Freight elevator", startOn: "2027-03-12" });
  save("access", { destinationElevator: "yes", originTruck: "limited", "need-assembly": true });
  const basic = {
    kind: "estimate",
    role: "carrier",
    quoteType: "binding",
    valuation: "full_value",
    deposit: "0",
    pickup1: "2027-03-10",
    delivery1: "2027-03-12",
    surveyed: true,
    written: true,
  };
  const broker = {
    ...basic,
    role: "broker",
    vendor: "Fictional Juniper",
    carrier: "Fictional Ferry",
    identifier: "MC 0000001",
    total: "4280",
    deposit: "900",
    quoteType: "nonbinding",
    delivery2: "2027-03-14",
    valuation: "released_value",
    terms: "Sample note about payment",
  };
  save("offer", {
    ...basic,
    vendor: "Fictional Cedar",
    identifier: "USDOT 0000002",
    total: "4850",
    cancellationOn: "2027-03-04",
  });
  save("offer", broker);
  const [a, b] = book.offers.map((o) => o.id);
  save("offer", {
    ...broker,
    vendor: "Fictional Maple",
    identifier: "MC 0000003",
    carrier: "Fictional Ferry LLC",
    total: "4020",
  });
  save(
    "offer",
    {
      ...broker,
      kind: "proposed",
      carrier: "Fictional Bay",
      total: "5475",
      terms: "Sample revision",
    },
    b,
  );
  const check = { result: "matched", phoneOffered: "206-555-0133", phoneListed: "206-555-0133" };
  save(
    "check",
    {
      ...check,
      registeredName: "Fictional Juniper",
      registration: "MC 0000001",
      authority: "broker_active",
      callback: "confirmed",
    },
    b,
    "company",
  );
  save(
    "check",
    {
      ...check,
      registeredName: "Fictional Ferry",
      registration: "USDOT 0000004",
      carrierPaper: "US DOT 0000004",
      authority: "carrier_active",
      callback: "denied",
    },
    b,
    "carrier",
  );
  const counts = (values) =>
    Object.fromEntries(values.map((value, index) => [`count-${book.items[index].id}`, value]));
  save(
    "scope",
    {
      ...counts([5, 1, 1, 1]),
      boxBasis: "manual",
      plannedBoxes: 40,
      quotedBoxes: 40,
      "answer-shuttle": "included",
      "answer-elevator": "included",
      "answer-assembly": "included",
    },
    a,
  );
  save(
    "scope",
    {
      ...counts([3, 0, 2]),
      boxBasis: "manual",
      plannedBoxes: 50,
      quotedBoxes: 30,
      "answer-shuttle": "extra",
      "low-shuttle": 650,
      "high-shuttle": 1100,
      "answer-assembly": "excluded",
    },
    b,
  );
  save("choose", {}, a);
  const wire = JSON.parse(E.serialize(book), (_k, v) => {
    if (v?.id && v.occurredAt) v.occurredAt = times.get(v.id);
    return v;
  });
  return E.serialize(E.parseBook(JSON.stringify(wire, (_key, v) => map.get(v) ?? v)));
}
