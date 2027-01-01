import * as E from "../src/engine.mjs";
import { apply } from "./helpers.mjs";

// Exercise actual form-to-record transitions. Normalize only the generated
// UUIDs and local clock stamps so one snapshot works in every time zone.
export function portableMove() {
  let b = E.blank();
  const first = {
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Portland",
    toState: "OR",
    pickup: "2028-02-27",
    delivery: "2028-02-29",
    method: "professional",
  };
  const save = (...args) => {
    b = apply(b, ...args);
  };
  save("profile", first);
  save("list", { room: "Salón", type: "item", lines: "Sillón azul\nSmall tool box" });
  save("list", { room: "Attic", type: "box", lines: "Winter gear" });
  const id = b.items[0].id;
  save(
    "size",
    { lowCuFt: "12.34", highCuFt: "15.25", lowLb: "48.9", highLb: "53.25", longestIn: "47.99" },
    id,
  );
  save("access", {
    originStairs: "2",
    originCarry: "80",
    originTruck: "limited",
    destinationElevator: "yes",
    destinationTruck: "suitable",
    "need-assembly": true,
  });
  save("offer", {
    vendor: "Example & Sons",
    kind: "estimate",
    role: "carrier",
    identifier: "USDOT 012345",
    total: "1,893.01",
    deposit: "228.55",
    quoteType: "binding",
    valuation: "unknown",
    written: true,
    surveyed: true,
    volumeCuFt: "15.25",
  });
  const offer = b.offers[0].id;
  save("choose", {}, offer);
  save(
    "check",
    {
      result: "matched",
      registeredName: "Example & Sons",
      registration: "USDOT 012345",
      authority: "carrier_active",
      phoneOffered: "206-555-0123",
      phoneListed: "+1 206 555 0168",
      callback: "denied",
    },
    offer,
    "company",
  );
  save(
    "scope",
    {
      boxBasis: "numbered",
      quotedBoxes: "0",
      [`count-${id}`]: "1",
      "answer-stairs": "extra",
      "low-stairs": "40.75",
      "high-stairs": "58.01",
      "answer-shuttle": "included",
    },
    offer,
  );
  save("book", { kind: "parking_origin", label: "Permit window", startOn: first.pickup });
  save("rental", {
    kind: "labor",
    vendor: "Example helpers",
    fromCity: "Seattle",
    startFirst: first.pickup,
    endFirst: first.pickup,
    total: "120.25",
    hours: "2.5",
    workers: "2",
  });
  save("profile", { ...first, pickup: "2028-02-28" });
  save(
    "entry",
    {
      kind: "payment",
      amount: "228.55",
      offerId: offer,
      reason: "Deposit",
      time: "2028-02-27T09:15",
    },
    "payment",
  );
  save(
    "entry",
    {
      kind: "extra_requested",
      amount: "235.99",
      offerId: offer,
      reason: "More space",
      time: "2028-02-28T09:15",
      volumeCuFt: "24.8",
    },
    "extra_requested",
  );
  save("observe", { status: "loaded", time: "2028-02-28T10:15" }, id, "pickup");
  save(
    "observe",
    { status: "damaged", time: "2028-02-29T12:15", detail: "Fabric torn" },
    id,
    "delivery",
  );
  const issue = E.issues(b).find((x) => x.kind === "damaged").id;
  save("loss", { declaredValue: "0", replacementCost: "651.25", repairEstimate: "224.13" }, issue);
  save("issue", { state: "open", remedy: "Repair", amount: "200.01" }, issue);
  save("placement", { room: "Café corner", careOn: "2028-03-01" }, id);
  save("stage", { stage: "delivery" });
  let tick = 0;
  const ids = new Map();
  const replace = (s) => {
    if (!ids.has(s))
      ids.set(s, `a031fc31-da9b-43cc-98fe-${String(ids.size + 1).padStart(12, "0")}`);
    return ids.get(s);
  };
  const raw = E.serialize(b)
    .replaceAll(/[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}/g, replace)
    .replaceAll(
      /"occurredAt":"[^"]+"/g,
      () =>
        `"occurredAt":"${new Date(Date.parse("2028-02-21T10:00:00.003Z") + 119 * ++tick).toISOString()}"`,
    );
  return E.serialize(E.parseBook(raw));
}
