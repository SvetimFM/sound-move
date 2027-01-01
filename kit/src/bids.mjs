import * as X from "./planning.mjs";
import * as R from "./records.mjs";

export const omission = {
  reference: "Recheck the earlier version. Its history is incomplete.",
  proposed: "A proposed change stays with the original comparison.",
  unwritten: "Ask for a written estimate.",
  blanks: "Resolve blank fields before relying on this version.",
  amount: "Check the total. No positive written amount is available.",
  carrier: "Identify the company and who will transport your goods.",
};
export const overlap = {
  revision: "These are versions of one offer.",
  registration: "The registration numbers overlap.",
  company: "The company names overlap.",
  carrier: "A carrier name appears on both offers.",
  possible:
    "These offers may be connected through a trading name, a shortlist entry or other paperwork.",
};

const money = (m) =>
  m?.currency === "USD" &&
  Number.isSafeInteger(m.amountCents) &&
  m.amountCents >= 0 &&
  m.amountCents <= 999999999;
function excluded(o) {
  const t = o.terms;
  if (!["estimate", "agreed"].includes(o.kind)) return "proposed";
  if (!t.written) return "unwritten";
  if (t.blankFields) return "blanks";
  if (!money(t.total) || t.total.amountCents === 0) return "amount";
  if (
    !/\p{L}/u.test(t.vendor) ||
    !(t.role === "carrier" || (t.role === "broker" && /\p{L}/u.test(t.carrier ?? "")))
  )
    return "carrier";
  return null;
}

const offerKey = (id) => `offer/${id}`;
const nameKeys = (name) => (name ? X.keys({ name: name.normalize("NFC") }) : []);
const number = (value) => {
  const normalized = value
    ?.normalize("NFC")
    .toUpperCase()
    .replace(/[^\p{L}\p{N}]/gu, "");
  return normalized && /\p{N}/u.test(normalized) ? `number/${normalized}` : null;
};
function keys(o) {
  const t = o.terms,
    company = nameKeys(t.vendor),
    carrier = nameKeys(t.carrier),
    registration = number(t.identifier);
  return {
    company,
    carrier,
    registration,
    all: new Set(
      [
        ...company,
        ...carrier,
        registration,
        offerKey(o.id),
        o.baselineId && offerKey(o.baselineId),
      ].filter(Boolean),
    ),
  };
}
function alias(lead) {
  return new Set([
    ...X.identity(lead.profile).flatMap(nameKeys),
    ...X.identifiers(lead.profile).map(number).filter(Boolean),
    ...lead.offerIds.map(offerKey),
  ]);
}

// Visit each association once. Follow revisions and possible aliases
// for counting purposes only. Checks, payments and terms stay independent.
function components(rows) {
  const index = new Map();
  rows.forEach((row, i) => {
    for (const key of row) {
      if (!index.has(key)) index.set(key, []);
      index.get(key).push(i);
    }
  });
  const result = Array(rows.length).fill(-1);
  for (const [i, group] of result.entries()) {
    if (group >= 0) continue;
    const stack = [i];
    result[i] = i;
    while (stack.length) {
      const n = stack.pop();
      for (const key of rows[n]) {
        const members = index.get(key);
        if (!members) continue;
        index.delete(key);
        for (const m of members) {
          if (result[m] >= 0) continue;
          result[m] = i;
          stack.push(m);
        }
      }
    }
  }
  return result;
}
function revisionRoots(records) {
  const roots = new Map();
  for (const id of records.keys()) {
    let step = id;
    const path = new Set();
    while (!roots.has(step) && records.has(step) && !path.has(step)) {
      path.add(step);
      const parent = records.get(step).baselineId;
      if (!parent) {
        roots.set(step, step);
        break;
      }
      step = parent;
    }
    for (const key of path) roots.set(key, roots.get(step) ?? null);
  }
  return roots;
}

export function providers(book) {
  const offers = book.offers,
    records = new Map(offers.map((o) => [o.id, o])),
    roots = revisionRoots(records);
  const terms = new Map(offers.map((o) => [o.id, keys(o)]));
  const owner = components([
    ...offers.map((o) => terms.get(o.id).all),
    ...X.leads(book).map(alias),
  ]);
  const outside = new Map(),
    eligible = new Map(),
    relation = new Map();
  offers.forEach((o, i) => {
    const g = owner[i];
    relation.set(o.id, g);
    const omit = roots.get(o.id) ? excluded(o) : "reference";
    if (omit) {
      outside.set(o.id, omit);
      return;
    }
    if (!eligible.has(g)) eligible.set(g, new Set());
    eligible.get(g).add(o.id);
  });
  const groups = [...eligible.values()];
  const common = (a, b) => {
    const x = terms.get(a),
      y = terms.get(b);
    if (a === b || !x || !y || relation.get(a) !== relation.get(b)) return null;
    if (roots.get(a) && roots.get(a) === roots.get(b)) return "revision";
    if (x.registration && x.registration === y.registration) return "registration";
    if (x.company.some((n) => y.company.includes(n))) return "company";
    if (
      x.carrier.some((n) => y.carrier.includes(n) || y.company.includes(n)) ||
      y.carrier.some((n) => x.company.includes(n))
    )
      return "carrier";
    return "possible";
  };
  const repeated = records.size - outside.size - groups.length;
  const summary = groups.length
    ? `${groups.length} apparent provider${groups.length === 1 ? "" : "s"} with ${groups.length === 1 ? "a written total" : "written totals"}`
    : "No comparable written totals yet";
  return { groups, outside, repeated, common, summary };
}

// One subtotal for the worksheet and the comparison. Both endpoints
// are integer cents. A written zero remains visible but needs checking.
const cents = (x) => Number.isSafeInteger(x) && x >= 0 && x <= 999999999;
export function price(value, charges) {
  const base = cents(value) ? value : null;
  if (
    charges.length > Object.keys(R.SERVICE).length ||
    charges.some(([a, b]) => !cents(a) || !cents(b) || a > b)
  )
    return { base, extras: null, subtotal: null };
  const sum = charges.reduce(([a, b], [x, y]) => [a + x, b + y], [0, 0]);
  return {
    base,
    extras: charges.length ? sum : null,
    subtotal: base ? sum.map((x) => x + base) : null,
  };
}
export function subtotal(terms, priced) {
  return price(
    money(terms.total) ? terms.total.amountCents : null,
    priced.map(({ term }) =>
      money(term.low) && money(term.high)
        ? [term.low.amountCents, term.high.amountCents]
        : [-1, -1],
    ),
  );
}
export const range = (lo, hi) =>
  lo === null ? "Not stated" : lo === hi ? R.dollars(lo) : `${R.dollars(lo)}–${R.dollars(hi)}`;

function differenceLabel(shape, lo, hi) {
  switch (shape) {
    case "equal":
      return "Same subtotal";
    case "sameRange":
      return "Same range of subtotals";
    case "above":
      return `B is ${range(lo, hi)} higher`;
    case "below":
      return `B is ${range(-hi, -lo)} lower`;
    case "touches":
      return hi === 0
        ? `B is equal or up to ${R.dollars(-lo)} lower`
        : `B is equal or up to ${R.dollars(hi)} higher`;
    case "overlaps":
      return `B ranges from ${R.dollars(-lo)} below A to ${R.dollars(hi)} above A`;
    default:
      return "Check both totals and separate charges first";
  }
}
function headline(shape, flip) {
  if (flip) return "The lower quote has the higher subtotal.";
  if (["sameRange", "touches", "overlaps"].includes(shape)) return "The subtotals overlap.";
  if (shape === "unknown") return "Check the missing or zero amount.";
  if (shape === "equal") return "Compare the work behind the same subtotal.";
  return "Compare the amounts on paper.";
}

export function difference(a, b) {
  const quoted = a.base && b.base ? b.base - a.base : null;
  const quoteText =
    quoted === null
      ? "Confirm both written totals"
      : quoted === 0
        ? "Same quoted price"
        : `B is ${R.dollars(Math.abs(quoted))} ${quoted > 0 ? "higher" : "lower"}`;
  let shape = "unknown",
    known = null;
  if (quoted !== null && a.subtotal && b.subtotal) {
    const [ax, ay] = a.subtotal,
      [bx, by] = b.subtotal,
      lo = bx - ay,
      hi = by - ax;
    known = [lo, hi];
    if (lo > 0) shape = "above";
    else if (hi < 0) shape = "below";
    else if (ax === bx && ay === by) shape = ax === ay ? "equal" : "sameRange";
    else if (lo === 0 || hi === 0) shape = "touches";
    else shape = "overlaps";
  }
  const reverses = (quoted < 0 && shape === "above") || (quoted > 0 && shape === "below");
  return {
    quoted,
    known,
    shape,
    reverses,
    quoteText,
    knownText: differenceLabel(shape, known?.[0], known?.[1]),
    message: headline(shape, reverses),
  };
}
export const method =
  "Start with each written total. Add only separate prices entered for the services you selected. Keep deposits out. Compare B’s low end with A’s high end and B’s high end with A’s low end. These subtotals leave out exclusions, unpriced work and changes to the load. Confirm full charges in writing.";
