// One link per decision. The guide is edited in a single tab. Order in
// the array is review order, even when a resident corrects a clock time.
// A later pickup has its own ID and cannot inherit an earlier arrival.
export const labels = Object.freeze({
  here: "Brought home separately",
  apart: "Home confirmation withdrawn",
  shipment: "Returned to shipment list · pickup unconfirmed",
});
export const kept = "Kept off the load";
export const conflict = "Pickup and delivery disagree. Review the separate line first.";

export function validate(book, rows, requireThat) {
  if (!Object.hasOwn(book, "separate")) return;
  requireThat(
    Array.isArray(book.separate) && book.separate.length > 0,
    "This copy needs at least one personal check.",
  );
  const picks = new Map();
  for (let i = 0; i < book.conditions.length; i++) {
    const row = book.conditions[i];
    if (row.status === "withheld") picks.set(row.id, { subject: row.subjectId, i });
  }
  const last = new Map();
  rows("separate", 3000, "subjectId pickupId expected choice", (r) => {
    const pickup = picks.get(r.pickupId);
    requireThat(
      pickup &&
        pickup.subject === r.subjectId &&
        Number.isInteger(r.expected) &&
        r.expected >= 1 &&
        r.expected <= 500 &&
        typeof r.choice === "string" &&
        Object.hasOwn(labels, r.choice),
      "Check the original off-load observation and the whole quantity.",
    );
    const old = last.get(r.subjectId);
    requireThat(!old || old.i <= pickup.i, "Check the order of the pickup decisions.");
    const previous = old?.i === pickup.i ? old.choice : null;
    requireThat(
      previous !== "shipment" &&
        previous !== r.choice &&
        (r.choice !== "apart" || previous === "here"),
      "Check the order of the separate arrivals.",
    );
    last.set(r.subjectId, { i: pickup.i, choice: r.choice });
  });
}
export function quantities(book, amounts, requireThat) {
  for (const row of book.separate ?? [])
    requireThat(
      (amounts.get(row.subjectId) ?? 1) === row.expected,
      "The personal check must cover the whole line.",
    );
}

export function histories(book) {
  const map = new Map();
  for (const row of book.separate ?? []) {
    if (!map.has(row.subjectId)) map.set(row.subjectId, []);
    map.get(row.subjectId).push(row);
  }
  return map;
}

export function state(history = [], pickup, delivery, quantity, received) {
  const last = history.at(-1);
  const current = last && last.pickupId === pickup?.id && last.expected === quantity ? last : null;
  const restored = current?.choice === "shipment";
  const reviewSeparate = pickup?.status === "withheld" && !restored;
  const separateConflict = reviewSeparate && !!delivery;
  const withheld = reviewSeparate && !delivery;
  const personal = withheld && current?.choice === "here";
  return {
    separate: history,
    restored,
    reviewSeparate,
    separateConflict,
    withheld,
    personal,
    atHome: personal || (received && !separateConflict),
  };
}

export function requireOrdinary(line) {
  if (line.reviewSeparate)
    throw new Error("Review this separate line before putting it back on the shipment list.");
}

export function allow(line, stage) {
  if (!line?.reviewSeparate) return [];
  if (line.separateConflict) return ["shipment"];
  if (line.personal) return ["apart", "shipment"];
  if (["delivery", "closed"].includes(stage)) return ["here", "shipment"];
  return ["shipment"];
}

export function decision(line, stage, form) {
  const choice = form.get("choice");
  if (form.getAll("choice").length !== 1 || !allow(line, stage).includes(choice))
    throw new Error("Choose a current option for this separate line.");
  if (
    choice === "here" &&
    line.quantity > 1 &&
    (form.getAll("count").length !== 1 || form.get("count") !== String(line.quantity))
  )
    throw new Error(
      `Count exactly ${line.quantity} pieces before confirming this whole group. Keep a partial set separate.`,
    );
  if (form.get("confirmed") !== "on" || form.getAll("confirmed").length !== 1)
    throw new Error("Confirm your choice after checking the line.");
  return { subjectId: line.item.id, pickupId: line.pickup.id, expected: line.quantity, choice };
}

export function removeDependents(book, removed) {
  if (!book.separate) return;
  book.separate = book.separate.filter(
    (r) => !removed.has(r.pickupId) && !removed.has(r.subjectId),
  );
  if (!book.separate.length) delete book.separate;
}
