import * as Bids from "./bids.mjs";
import * as I from "./codes.mjs";
import * as Row from "./offerrows.mjs";
import * as X from "./planning.mjs";
import * as R from "./records.mjs";

export function emptyAccess() {
  return { stairs: null, elevator: null, carryFeet: null, truck: "unknown" };
}
export const needs = (b) => b.worksheets?.needs[0] ?? null;
export const scope = (b, id) => R.lookup(b, "scopes", "offerId", id);
export const loose = (b) => b.items.filter((i) => i.disposition === "move" && i.type === "item");
export const boxes = (b) =>
  b.items.filter((i) => i.disposition === "move" && i.type === "box").length;
export function topics(value) {
  const all = new Set(value?.services ?? []);
  if (value)
    for (const end of [value.origin, value.destination]) {
      if (end.stairs > 0) all.add("stairs");
      if (end.elevator) all.add("elevator");
      if (end.carryFeet > 0) all.add("long_carry");
      if (end.truck === "limited") all.add("shuttle");
    }
  return Object.keys(R.SERVICE).filter((topic) => all.has(topic));
}
export function describe(end) {
  if (!end) return "";
  const parts = [];
  if (end.stairs !== null)
    parts.push(
      end.stairs
        ? `${end.stairs} flight${end.stairs === 1 ? "" : "s"} of stairs`
        : "no stair carry",
    );
  if (end.elevator !== null) parts.push(end.elevator ? "elevator needed" : "no elevator needed");
  if (end.carryFeet !== null) parts.push(`about ${end.carryFeet} ft from curb`);
  if (end.truck !== "unknown") parts.push(R.TRUCK[end.truck].toLowerCase());
  return parts.join(", ");
}
export function replanAccess(book, next) {
  const current = needs(book);
  if (!current) return;
  for (const [side, end] of [
    ["from", "origin"],
    ["to", "destination"],
  ]) {
    if (
      ["State", "City"].some(
        (k) => book.profile[side + k].toLowerCase() !== next[side + k].toLowerCase(),
      )
    )
      current[end] = emptyAccess();
  }
}

// Compose from a short allowlist. No address, item name, price, sticker,
// competitor details, contact log or pasted text enters the outgoing request.
export function requestDetails(book) {
  const p = book.profile,
    required = needs(book);
  const places = [],
    windows = [],
    access = [];
  for (const [label, side, key] of [
    ["Pickup", "from", "origin"],
    ["Delivery", "to", "destination"],
  ]) {
    const city = p[`${side}City`]?.trim();
    const allowed = I.city(city);
    const place = [allowed ? city : null, p[`${side}State`]].filter(Boolean).join(", ");
    if (place) places.push(`${label} in ${place}`);
    const day = p[`${label.toLowerCase()}On`];
    if (day) windows.push(`${label} · ${day}`);
    const details = describe(required?.[key]);
    if (details) access.push(`${label} · ${details}`);
  }
  const services = topics(required);
  if (services.length)
    access.push(
      `Please identify included services, rates, minimums and exclusions for the following.\n${services.map((k) => `• ${R.SERVICE[k]}.`).join("\n")}`,
    );
  const quantities = X.quantities(book),
    cartons = boxes(book);
  const pieces = loose(book).reduce((total, row) => total + (quantities.get(row.id) ?? 1), 0);
  const counts = [];
  if (pieces) counts.push(`${pieces} loose piece${pieces === 1 ? "" : "s"}`);
  if (cartons) counts.push(`${cartons} numbered carton${cartons === 1 ? "" : "s"}`);
  return {
    cities: places.join(". "),
    windows: windows.join("\n"),
    access: access.join("\n"),
    count: counts.length
      ? `My current list includes ${counts.join(" and ")}. Please confirm the full inventory with me.`
      : "",
  };
}
export function estimateRequest(book, opts = {}, labor = false) {
  const lines = [
    labor
      ? "Hello, could I get a written estimate for moving help only, without transportation?"
      : "Hello, could I arrange a survey and get a written moving estimate?",
  ];
  if (labor && (opts.loading || opts.unloading)) {
    const stages = [
      opts.loading ? "loading at pickup" : null,
      opts.unloading ? "unloading at delivery" : null,
    ].filter(Boolean);
    lines.push(`Please quote ${stages.join(" and ")} separately.`);
  }
  for (const [key, detail] of Object.entries(requestDetails(book)))
    if (detail && opts[key] === true) lines.push(detail);
  if (labor)
    lines.push(
      "Please list crew size, hours, minimums, equipment, materials, travel, waiting, exclusions and any extra charges.",
      "Who employs the crew and who gets paid? Please include a total, deposit, payment and cancellation terms and how injuries or damage are handled. Thank you.",
    );
  else
    lines.push(
      "Please include an itemized inventory with carton counts, service windows, estimate type, total, deposit, payment and cancellation terms, and loss and damage options.",
      "Please identify the company taking custody, the role and registration of each company and who receives payment. Thank you.",
    );
  return lines.join("\n\n");
}

const lookupTerm = (s, service) => s?.terms.find((t) => t.service === service);
export const priceRange = Bids.range;
export function termDescription(t) {
  if (!t) return "Unchecked";
  if (t.treatment !== "extra") return R.TREATMENT[t.treatment];
  return !t.low
    ? "Extra · price missing"
    : `Extra · ${priceRange(t.low.amountCents, t.high.amountCents)}`;
}
const numberOrUnknown = (value) =>
  value === null || value === undefined ? "Unchecked" : String(value);
function changes(b, o, current) {
  if (!o.baselineId) return [];
  const prior = scope(b, o.baselineId);
  if (!prior || !current)
    return prior || current
      ? [
          {
            name: "Scope review",
            from: prior ? "On file" : "Unchecked",
            to: current ? "On file" : "Unchecked",
          },
        ]
      : [];
  const rows = [];
  const before = new Map(prior.counts.map((c) => [c.itemId, c.quantity]));
  const after = new Map(current.counts.map((c) => [c.itemId, c.quantity]));
  // Identities, not array positions, govern revisions and subsequent corrections.
  const differing = loose(b).filter((i) => before.get(i.id) !== after.get(i.id));
  if (differing.length) {
    function values(map) {
      if (differing.length <= 4)
        return differing.map((i) => `#${i.number} · ${numberOrUnknown(map.get(i.id))}`).join(", ");
      const matched = differing.filter((i) => map.has(i.id));
      return `${matched.length} reviewed · ${matched.reduce((n, i) => n + map.get(i.id), 0)} units`;
    }
    rows.push({
      name: `Counts on ${differing.length} loose line${differing.length === 1 ? "" : "s"}`,
      from: values(before),
      to: values(after),
    });
  }
  if (prior.quotedBoxes !== current.quotedBoxes)
    rows.push({
      name: "Boxes quoted",
      from: numberOrUnknown(prior.quotedBoxes),
      to: numberOrUnknown(current.quotedBoxes),
    });
  for (const service of Object.keys(R.SERVICE)) {
    const from = termDescription(lookupTerm(prior, service));
    const to = termDescription(lookupTerm(current, service));
    if (from !== to) rows.push({ name: R.SERVICE[service], from, to });
  }
  return rows;
}

export function review(b, o) {
  const saved = scope(b, o.id),
    required = needs(b),
    wanted = topics(required);
  const list = loose(b);
  const amounts = X.quantities(b);
  const answers = new Map((saved?.counts ?? []).map((c) => [c.itemId, c.quantity]));
  const differences = [],
    unchecked = [];
  let matched = 0;
  for (const piece of list) {
    const count = answers.get(piece.id),
      expected = amounts.get(piece.id) ?? 1;
    if (count === undefined) unchecked.push(piece);
    else if (count !== expected) differences.push({ piece, count, expected });
    else matched++;
  }
  const excluded = answers.size - (list.length - unchecked.length);
  const quoted = saved?.quotedBoxes ?? null;
  const numbered = boxes(b);
  const planned = saved?.plannedBoxes ?? (numbered || null);
  const oldTerms = (saved?.terms ?? []).filter((t) => !wanted.includes(t.service));
  const services = wanted.map((service) => {
    const term = lookupTerm(saved, service);
    const open =
      term?.treatment !== "included" && !(term?.treatment === "extra" && term.low && term.high);
    return { service, term, open, summary: termDescription(term) };
  });
  const unknown = services.filter((t) => t.open);
  const priced = services.filter((t) => t.term?.low);
  const price = Bids.subtotal(o.terms, priced);
  const [low, high] = price.subtotal ?? [null, null];
  const additions = price.extras ? priceRange(...price.extras) : "None priced";
  const subtotal =
    low === null
      ? price.base === 0
        ? "Check the zero total"
        : "Base price missing"
      : priceRange(low, high);
  const findings = [],
    questions = [];
  if (differences.length) {
    findings.push(
      `Counts differ for ${differences.length} loose item line${differences.length === 1 ? "" : "s"}.`,
    );
    const empty = differences.filter((d) => d.count === 0).length;
    questions.push(
      `I found ${differences.length} different item count${differences.length === 1 ? "" : "s"}${empty ? `, including ${empty} omission${empty === 1 ? "" : "s"}` : ""}.`,
    );
  }
  if (unchecked.length) {
    questions.push(
      `I still need to check the quantity on ${unchecked.length} ${unchecked.length === 1 ? "line" : "lines"} of my inventory.`,
    );
    findings.push(
      `Check ${unchecked.length} loose item line${unchecked.length === 1 ? "" : "s"} against this bid.`,
    );
  }
  if (excluded)
    findings.push(
      `${excluded} previously checked line${excluded === 1 ? " is" : "s are"} outside today’s inventory.`,
    );
  if (quoted !== null && planned !== null && quoted !== planned) {
    findings.push(`Boxes · ${quoted} on the offer, ${planned} planned.`);
    questions.push(`Your list shows ${quoted} boxes. I expect ${planned}.`);
  } else if (quoted === null && planned !== null) {
    findings.push(`Check how many of your ${planned} boxes are included.`);
    questions.push(`How many of my ${planned} planned boxes are covered?`);
  } else if (quoted !== null && planned === null) {
    findings.push(`Confirm your planned count against the ${quoted} boxes on this offer.`);
    questions.push("Please confirm the box count and your rates for additional cartons.");
  }
  if (saved?.plannedBoxes !== null && saved?.plannedBoxes !== undefined && numbered > planned)
    findings.push(
      `Your numbered boxes (${numbered}) exceed this manual plan (${planned}). Recheck which count to use.`,
    );
  if (
    differences.length ||
    unchecked.length ||
    excluded ||
    (quoted !== null && planned !== null && quoted !== planned)
  )
    questions.push(
      "Please send an updated item-by-item list and confirm the full price in writing.",
    );
  if (unknown.length) {
    const labels = unknown.map((x) => R.SERVICE[x.service].toLowerCase()).join(", ");
    findings.push(`Check exclusions and prices for ${labels}.`);
    questions.push(
      `Please specify what is included, any exclusions and the full rates for ${labels}.`,
    );
  }
  if (oldTerms.length) {
    const labels = oldTerms.map((x) => R.SERVICE[x.service].toLowerCase()).join(", ");
    findings.push(`Outside your current needs and subtotal · ${labels}. Recheck those terms.`);
    questions.push(`Are there still any charges for ${labels} on the revised plan?`);
  }
  if (priced.length)
    questions.push(
      "Please confirm that the separately priced items are additional to the stated total and identify any overlap.",
    );
  const summary = [];
  if (list.length) summary.push(`${matched}/${list.length} loose counts match`);
  if (quoted !== null || planned !== null)
    summary.push(`${quoted ?? "?"}/${planned ?? "?"} boxes quoted`);
  if (wanted.length) summary.push(`${unknown.length} of ${wanted.length} services need details`);
  return {
    saved,
    required,
    matched,
    differences,
    unchecked,
    excluded,
    quoted,
    planned,
    services,
    oldTerms,
    additions,
    subtotal,
    low,
    high,
    priced,
    price,
    findings,
    questions,
    summary: summary.join(" · ") || "Check items and services",
    changes: changes(b, o, saved),
  };
}

export function discrepancyRequest(b, o, includeLabels = false) {
  const r = review(b, o);
  const parts = ["Hello, I’m checking the written scope of this offer.", ...r.questions];
  if (!r.questions.length)
    parts.push("Please confirm the inventory, services, exclusions and full price in writing.");
  if (includeLabels && r.differences.length)
    parts.push(
      `Please review these piece counts.\n${r.differences.map(({ piece, count, expected }) => `• ${piece.label} · ${count} on your list, ${expected} expected`).join("\n")}`,
    );
  parts.push("Thank you.");
  return parts.join("\n\n");
}

export const method =
  "The subtotal adds only the separate prices entered for your chosen services to the quote. It leaves out unclear prices, exclusions and changes to the load. A deposit isn’t added again. Confirm the actual total in writing.";

// Count fields are keyed by piece identity throughout a review. Names
// and rooms are for people, and need not be unique.
export function listTargets(b, field = () => "") {
  const amounts = X.quantities(b);
  const targets = loose(b).map((piece) => ({
    id: `count-${piece.id}`,
    label: piece.label,
    room: piece.room,
    expected: amounts.get(piece.id) ?? 1,
    filled: field(`count-${piece.id}`),
    number: piece.number,
  }));
  const planned = field("plannedBoxes");
  targets.push({
    id: Row.BOXES,
    label: "Boxes",
    room: "",
    expected:
      field("boxBasis") === "manual"
        ? /^[0-9]{1,6}$/u.test(planned) && Number(planned) <= 100000
          ? Number(planned)
          : null
        : boxes(b) || null,
    filled: field(Row.BOXES),
  });
  return targets;
}

export function scopeVersion(b, id) {
  const offer = b.offers.find((o) => o.id === id);
  if (!offer) Row.problem("stale");
  return JSON.stringify({
    offer,
    revisions: b.offers
      .filter((o) => o.baselineId === id)
      .map((o) => o.id)
      .sort(),
    scope: scope(b, id),
    needs: needs(b),
    targets: listTargets(b),
    cartons: b.items
      .filter((i) => i.disposition === "move" && i.type === "box")
      .map((i) => i.id)
      .sort(),
  });
}

export function suggestions(book, raw) {
  const targets = listTargets(book);
  const d = Row.begin(raw, targets);
  const byField = new Map(targets.map((t) => [t.id, t]));
  const candidates = d.rows
    .filter((r) => d.links.has(r.id))
    .map((r) => {
      const field = d.links.get(r.id);
      return { field, label: byField.get(field).label, quantity: r.count };
    });
  return { candidates, total: d.rows.length };
}
