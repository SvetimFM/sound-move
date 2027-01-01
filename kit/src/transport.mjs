import * as R from "./records.mjs";

export const serviceNames = {
  truck: ["Collect truck", "Return truck"],
  trailer: ["Collect trailer", "Return trailer"],
  container: ["Receive empty container", "Confirm container collection"],
  labor: ["Meet helpers", "Finish work"],
  storage: ["Start storage", "End storage"],
  other: ["Service starts", "Service ends"],
};
export function all(b) {
  return b.worksheets?.reservations ?? [];
}
export function current(b) {
  const older = new Set(all(b).map((r) => r.supersedesId));
  return all(b).filter((r) => !older.has(r.id));
}
export function earlier(b, id) {
  const items = new Map(all(b).map((r) => [r.id, r]));
  const list = [];
  let row = items.get(id);
  while (row?.supersedesId && items.has(row.supersedesId)) {
    items.delete(row.id);
    row = items.get(row.supersedesId);
    if (row) list.push(row);
  }
  return list;
}
export function totals(b) {
  const rows = current(b).map((r) => r.terms);
  const priced = rows.filter((t) => t.total);
  return {
    known: priced.length ? priced.reduce((sum, t) => sum + t.total.amountCents, 0) : null,
    missing: rows.length - priced.length,
    count: rows.length,
  };
}
export function erase(b, id, chain = false) {
  const record = all(b).find((r) => r.id === id);
  if (!record) throw new Error("This reservation no longer exists.");
  const removed = new Set([id]);
  if (chain) {
    if (!current(b).includes(record)) throw new Error("Check the latest booking.");
    for (const r of earlier(b, id)) removed.add(r.id);
  }
  b.worksheets.reservations = all(b).filter((r) => !removed.has(r.id));
  for (const r of all(b)) if (r.supersedesId === id) r.supersedesId = record.supersedesId;
}

export function issues(t, { pickup, delivery }) {
  const messages = [];
  const lastStart = t.startWindow?.latestOn;
  const firstEnd = t.endWindow?.earliestOn;
  if (lastStart && firstEnd && lastStart > firstEnd)
    messages.push("Service windows overlap. Confirm actual start and end times.");
  if (["truck", "trailer", "container"].includes(t.kind) && pickup) {
    if (lastStart && lastStart > pickup)
      messages.push("Equipment may arrive after loading starts.");
    if (firstEnd && firstEnd < pickup) messages.push("Equipment may be due back before loading.");
  }
  if (
    ["truck", "trailer"].includes(t.kind) &&
    delivery &&
    firstEnd &&
    firstEnd < delivery &&
    (!pickup || firstEnd >= pickup)
  )
    messages.push("Equipment may be due back before delivery is complete.");
  if (
    t.kind === "labor" &&
    t.startWindow &&
    pickup &&
    delivery &&
    (lastStart < pickup || t.startWindow.earliestOn > delivery)
  )
    messages.push(
      "Helpers are booked outside the move dates. Check whether this covers packing, loading or unloading.",
    );
  return messages;
}
export function questions(t) {
  const items = [];
  if (!t.total) items.push("What is the full price with taxes and required deposits?");
  if (!t.startWindow) items.push("When will the service start?");
  if (!t.endWindow && ["truck", "trailer", "container", "storage"].includes(t.kind))
    items.push("When does the rental or storage period end?");
  switch (t.kind) {
    case "truck":
    case "trailer":
      items.push(
        "Which days and miles are included? What are the rates for extra time, mileage, fuel or a different return location?",
      );
      break;
    case "container":
    case "storage":
      items.push(
        "What do drop-off, collection, storage, access, redelivery and cancellation cost?",
      );
      break;
    case "labor":
      if (!t.hours || !t.workers) items.push("How many workers and hours are included?");
      items.push("What are the minimum hours, travel charges, stairs and overtime rates?");
      break;
    default:
      items.push("Which services, changes and additional charges does this include?");
  }
  items.push(
    "Which policy covers the equipment and which covers the belongings? Please identify exclusions for packing, loading, transit, storage and unloading, any deductible and how to report a loss.",
  );
  return items;
}
export function reminders(b) {
  return current(b).flatMap((r) =>
    [r.terms.startWindow, r.terms.endWindow].flatMap((w, i) =>
      w
        ? [
            {
              day: w.earliestOn,
              last: w.latestOn,
              key: `rental-${i}`,
              safeTitle: serviceNames[r.terms.kind][i],
            },
          ]
        : [],
    ),
  );
}

export function previous(b) {
  return b.worksheets?.earlierDates ?? [];
}
export function changes(b, next) {
  return ["pickup", "delivery"].flatMap((kind) => {
    const key = `${kind}On`,
      from = b.profile[key],
      to = next[key];
    return from === to ? [] : [{ kind, from, to }];
  });
}
export function saveDates(b, next, confirmed, make) {
  for (const { kind, from, to } of changes(b, next)) {
    if (!from) continue;
    if (to) R.use(b).earlierDates.push(make({ kind, previousOn: from }));
    else {
      if (!confirmed)
        throw new Error("Confirm clearing this day and its earlier dates, or choose a new date.");
      if (b.worksheets) b.worksheets.earlierDates = previous(b).filter((row) => row.kind !== kind);
    }
  }
}
