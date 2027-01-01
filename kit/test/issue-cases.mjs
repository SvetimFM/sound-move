import * as E from "../src/engine.mjs";
import { apply, reopen } from "./helpers.mjs";

export function many(count = 100, pairs = 5, varied = false) {
  const copy = apply(E.blank(), "release", {
    kind: "both_refused",
    company: "Hidden Freight",
    note: "Private original",
    demand: "987.54",
    offered: "25.12",
  });
  copy.profile.fromState = "WA";
  copy.profile.toState = "OR";
  const history = copy.deliveryReports;
  const [template] = history.reports;
  history.reports = [];
  for (let i = 1; i <= count; i++) {
    const id = crypto.randomUUID();
    const occurredAt = new Date(Date.UTC(2027, 0, 1, 12, i)).toISOString();
    history.reports.push({ ...template, id, occurredAt });
    const state = varied ? (i % 6 === 0 ? "resolved" : i % 5 === 0 ? "submitted" : "open") : "open";
    for (let j = 1; j <= pairs; j++) {
      const contact = {
        kind: j === 1 ? "correction" : "office",
        detail: `Private call ${i} · ${j}.`,
      };
      history.contacts.push(E.make({ reportId: id, contact }, new Date(occurredAt)));
      history.outcomes.push(
        E.make(
          { entryId: id, state, remedy: `Private outcome ${i} · ${j}.`, amount: null },
          new Date(occurredAt),
        ),
      );
    }
  }
  return reopen(copy);
}
export function varied() {
  const b = apply(
    many(8, 2, true),
    "entry",
    { kind: "extra_requested", amount: "14.20", reason: "Private wait", time: "2027-03-10T12:30" },
    "extra_requested",
  );
  const item = E.make({
    type: "box",
    label: "Böwls",
    disposition: "move",
    number: 12,
    room: "Café",
    packed: true,
    fragile: true,
  });
  b.items.push(item);
  b.conditions.push(
    E.make({ subjectId: item.id, status: "missing", detail: "Private window", offerId: null }),
  );
  return reopen(b);
}
