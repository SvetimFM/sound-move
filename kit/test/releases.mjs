import * as E from "../src/engine.mjs";
import { decided } from "./decisions.mjs";
import { apply } from "./helpers.mjs";

// Use the same actions as the browser. Only fixture identity and time are fixed.
export function delivery() {
  const b = decided();
  let n = apply(b, "release", {
    offerId: b.selected,
    company: "Example Dispatch",
    kind: "location_refused",
    basis: "due_now",
    demand: "$7,250.01",
    offered: "$5,335.02",
    paid: "200.03",
    note: "Private dispatch detail",
  });
  const report = n.deliveryReports.reports[0];
  n = apply(n, "releaseContact", { kind: "office", detail: "El supervisor llamó." }, report.id);
  n = apply(n, "releaseContact", { kind: "partial", detail: "A carton is here." }, report.id);
  n = apply(
    n,
    "issue",
    { state: "submitted", remedy: "Confirm delivery of the rest", amount: "0.00" },
    report.id,
  );
  const wire = JSON.parse(E.serialize(n));
  const ids = new Map();
  [wire.reports[0], ...wire.contacts, ...wire.outcomes].forEach((item, i) => {
    ids.set(item.id, `a059af15-e80d-41f0-ab85-${String(i + 1).padStart(12, "0")}`);
    item.occurredAt = `2028-02-29T22:4${i}:12.12${i}Z`;
  });
  return `${JSON.stringify(wire, (_k, v) => ids.get(v) ?? v, 2)}\n`;
}
