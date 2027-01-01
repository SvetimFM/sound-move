// A payment stays on its source record. Traverse only explicitly linked,
// older versions of this offer. A break in the chain stays a break even
// when an older spelling turns up again after the change.
import * as Registration from "./registration.mjs";

function difference(before, after) {
  if (!Registration.sameName(before.vendor, after.vendor)) return "The company name changed.";
  if (before.role !== after.role) return "The company’s role changed.";
  if (!["broker", "carrier"].includes(after.role)) return "The company details are incomplete.";
  if (
    (before.carrier !== null || after.carrier !== null) &&
    !Registration.sameName(before.carrier, after.carrier)
  )
    return "The named carrier changed.";
  if (after.role === "broker" && !after.carrier) return "The company details are incomplete.";
  if (!before.identifier || !after.identifier) return "The company details are incomplete.";
  return Registration.sameReference(before.identifier, after.identifier)
    ? null
    : "The registration changed.";
}

export function trail(offers, id) {
  const included = new Set(),
    earlier = new Set();
  let boundary = null,
    reason = null;
  const positions = new Map(offers.map((o, idx) => [o.id, idx]));
  let index = positions.get(id);
  while (index !== undefined) {
    const current = offers[index];
    (boundary ? earlier : included).add(current.id);
    const prior = positions.get(current.baselineId);
    if (prior === undefined || prior >= index) break;
    if (!boundary) {
      reason = difference(offers[prior].terms, current.terms);
      if (reason) boundary = `Between offers #${prior + 1} and #${index + 1} · ${reason}`;
    }
    index = prior;
  }
  return { included, earlier, boundary, positions, reason };
}

export function summary(book, id) {
  const path = trail(book.offers, id);
  const selection = path.positions.has(id) ? `#${path.positions.get(id) + 1}` : null;
  const labels = new Map(),
    linked = [];
  let held = 0,
    linkedCents = 0;
  for (const row of book.entries) {
    if (row.kind !== "payment" && row.kind !== "refund") continue;
    const source = row.offerId;
    if (!path.positions.has(source)) labels.set(row.id, "Separate · No linked offer.");
    else if (!selection) labels.set(row.id, "No offer selected for comparison.");
    else if (path.included.has(source)) {
      linked.push(row);
      linkedCents += (row.kind === "refund" ? -1 : 1) * row.amount.amountCents;
      labels.set(
        row.id,
        source === id
          ? `Included · On offer ${selection}.`
          : `Included · Earlier terms for offer ${selection}.`,
      );
    } else if (path.earlier.has(source)) {
      held++;
      labels.set(row.id, `Left out of offer ${selection}. ${path.boundary}`);
    } else labels.set(row.id, "Separate · Another offer.");
  }
  const subject =
    held === 1 ? "One earlier receipt was left out." : `${held} earlier receipts were left out.`;
  const warning = held
    ? `${subject} ${path.boundary} Confirm credits with the independent office before paying again.`
    : null;
  return {
    review: held
      ? `${held === 1 ? "One earlier receipt" : `${held} earlier receipts`} would stay separate from this version. ${path.reason} Confirm any credits before paying again.`
      : null,
    count: labels.size,
    included: linked.length,
    held,
    labels,
    linked,
    linkedCents,
    warning,
  };
}
