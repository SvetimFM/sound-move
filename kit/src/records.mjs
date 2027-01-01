/**
 * A detailed download encloses the original itinerary verbatim. In memory each
 * optional worksheet is on that same move. Only wire() may produce a download.
 */
import * as I from "./codes.mjs";

const usd = new Intl.NumberFormat("en-US", { style: "currency", currency: "USD" });
export const dollars = (cents) => (cents === null ? "Not stated" : usd.format(cents / 100));
export const VERSION = "homer.seattle/2";
export const PLANNER = "homer.seattle/3";
export const MAIL = "homer.seattle/10";
export const SEPARATE = "homer.seattle/9";
export const INSPECTIONS = "homer.seattle/8";
export const SERVICES = "homer.seattle/7";
export const SHIFTS = "homer.seattle/6";
export const RELEASE = "homer.seattle/5";
export const DECISIONS = "homer.seattle/4";
export const STATUS = {
  unclear: "Still checking",
  carrier_active: "Active for household goods transport",
  broker_active: "Active for household goods brokerage",
  restricted: "Inactive or restricted",
};
export const CALLBACK = {
  unanswered: "No confirmation yet",
  confirmed: "Office confirmed offer and payee",
  denied: "Office disputed offer or payee",
};
export const PHONE = {
  unknown: "Phone not compared",
  same: "Same phone number",
  different: "Phone numbers differ",
};
export const TRUCK = {
  unknown: "Still checking",
  suitable: "Room for a large truck",
  limited: "Access is limited",
};
export const SERVICE = {
  stairs: "Flights of stairs",
  elevator: "Elevator access",
  long_carry: "Carry distance",
  shuttle: "Smaller truck or shuttle",
  assembly: "Disassembly and reassembly",
  packing: "Packing and materials",
  special_handling: "Special handling",
  additional_stop: "Extra pickup or stop",
  storage: "Storage and redelivery",
  waiting: "Waiting time",
  protection: "Loss and damage protection",
  fuel: "Travel, fuel and tolls",
};
export const TREATMENT = {
  unclear: "Unclear",
  included: "Included",
  extra: "Extra charge",
  excluded: "Excluded",
};
export const RENTAL = {
  truck: "Truck",
  trailer: "Trailer",
  container: "Moving container",
  labor: "Labor",
  storage: "Storage",
  other: "Other booking",
};

export function blank() {
  return {
    calls: [],
    measurements: [],
    sizes: [],
    needs: [],
    scopes: [],
    reservations: [],
    earlierDates: [],
    losses: [],
    placements: [],
  };
}
export function use(book) {
  book.worksheets ??= blank();
  return book.worksheets;
}
export function hasUtilities(book) {
  return (
    book.bookings.some((r) => ["services_old", "services_new"].includes(r.kind)) ||
    book.done.some((key) => ["services-old", "services-new"].includes(key))
  );
}
export function wire(book) {
  const { worksheets, planning, choices, deliveryReports, shifts, walks, separate, mail, ...move } =
    book;
  const withServices = hasUtilities(book);
  if (shifts || withServices || walks || separate || mail)
    return {
      format: mail
        ? MAIL
        : separate
          ? SEPARATE
          : walks
            ? INSPECTIONS
            : withServices
              ? SERVICES
              : SHIFTS,
      move,
      worksheets: worksheets ?? null,
      planning: planning ?? null,
      choices: choices ?? null,
      deliveryReports: deliveryReports ?? null,
      shifts: shifts ?? [],
      ...(mail
        ? { walks: walks ?? [], separate: separate ?? [], mail }
        : separate
          ? { walks: walks ?? [], separate }
          : walks
            ? { walks }
            : {}),
    };
  if (deliveryReports)
    return {
      format: RELEASE,
      move,
      worksheets: worksheets ?? null,
      planning: planning ?? null,
      choices: choices ?? null,
      ...deliveryReports,
    };
  if (choices) return { format: DECISIONS, move, worksheets, planning, choices };
  if (planning) return { format: PLANNER, move, worksheets, planning };
  return worksheets ? { format: VERSION, move, worksheets } : move;
}
export function put(book, key, field, value, row) {
  const sheets = use(book);
  sheets[key] = sheets[key].filter((r) => r[field] !== value);
  if (row) sheets[key].push(row);
}
export function lookup(book, key, field, value) {
  return book.worksheets?.[key]?.findLast((r) => r[field] === value) ?? null;
}
export function removePiece(book, id) {
  const s = book.worksheets;
  if (!s) return;
  for (const key of ["sizes", "placements"]) s[key] = s[key].filter((r) => r.itemId !== id);
  for (const row of s.scopes) row.counts = row.counts.filter((c) => c.itemId !== id);
}
export function detach(book, key, id, removed) {
  const s = book.worksheets;
  if (!s) return;
  if (key === "items") removePiece(book, id);
  s.calls = s.calls.filter((r) => book.checks.some((c) => c.id === r.checkId));
  s.scopes = s.scopes.filter((r) => r.offerId !== id);
  s.measurements = s.measurements.filter((r) => !removed.has(r.entryId));
  s.losses = s.losses.filter((r) => !removed.has(r.entryId));
  // A later correction can hide a placement. Erasing its only proof of
  // delivery must remove it completely, including any care date.
  const delivered = received(book);
  s.placements = s.placements.filter((r) => delivered.has(r.itemId));
}
function received(book) {
  const proof = new Set(
    book.conditions
      .filter((c) => c.status === "damaged" || c.status === "received")
      .map((c) => c.subjectId),
  );
  // Keep an earlier placement available for erasure after a correction.
  for (const r of book.separate ?? []) if (r.choice === "here") proof.add(r.subjectId);
  return proof;
}

export function readNumber(value, name, max, integral = false, min = integral ? 0 : 0.01) {
  const raw = (value ?? "").trim();
  if (!raw) return null;
  const pattern = integral ? /^[0-9]{1,8}$/ : /^[0-9]{1,8}(?:\.[0-9]{1,2})?$/;
  if (!pattern.test(raw) || Number(raw) < min || Number(raw) > max)
    throw new Error(
      `${name} needs ${integral ? "a whole number" : "a number with up to two decimal places"} from ${min} to ${max}. Leave it blank if unknown.`,
    );
  return Number(raw);
}
function decimal(value) {
  // Reparse the decimal representation. Math.floor(value * 100) loses
  // supported decimals such as 0.29.
  return Number.isFinite(value) && Number(value.toFixed(2)) === value;
}

export function validate(b, helpers) {
  const { fields, member, rows, flag, requireThat, moneyValue, dateValue, textValue } = helpers;
  const s = b.worksheets;
  fields(s, Object.keys(blank()).join(" "));
  const list = (values, max) => requireThat(Array.isArray(values) && values.length <= max);
  function distinct(values) {
    requireThat(
      new Set(values).size === values.length,
      "Check for a repeated line, service or worksheet.",
    );
  }
  function link(condition) {
    requireThat(condition, "A worksheet refers to a missing record or the wrong type of record.");
  }
  function bounded(n, max, integer = false, min = integer ? 0 : 0.01) {
    if (n === null) return;
    requireThat(
      (integer ? Number.isInteger(n) : decimal(n)) && n >= min && n <= max,
      `Check the value from ${min} to ${max}.`,
    );
  }
  function range(low, high, max) {
    bounded(low, max);
    bounded(high, max);
    requireThat(
      (low === null && high === null) || (low !== null && high !== null && low <= high),
      "Use a low and high value in order. For one value enter it twice.",
    );
  }
  function atLeast(...values) {
    requireThat(
      values.some((v) => v !== null),
      "Add at least one value.",
    );
  }
  function sheet(key, max, keys, check, unique = null) {
    rows(key, max, keys, check, s);
    if (unique) distinct(s[key].map((r) => r[unique]));
  }
  const loose = new Set(b.items.filter((i) => i.type === "item").map((i) => i.id));
  const checkIds = new Set(b.checks.map((c) => c.id));
  const offers = new Set(b.offers.map((o) => o.id));
  const requests = new Set(b.entries.filter((e) => e.kind === "extra_requested").map((e) => e.id));
  const problems = new Set(
    b.conditions.filter((c) => ["missing", "damaged"].includes(c.status)).map((c) => c.id),
  );
  list(s.calls, 240);
  for (const c of s.calls) {
    fields(c, "checkId inquiry");
    link(checkIds.has(c.checkId));
    fields(c.inquiry, "authority phone callback");
    member(c.inquiry.authority, STATUS);
    member(c.inquiry.phone, PHONE);
    member(c.inquiry.callback, CALLBACK);
  }
  distinct(s.calls.map((c) => c.checkId));
  sheet(
    "measurements",
    1040,
    "entryId volumeCuFt weightLb",
    (r) => {
      link(offers.has(r.entryId) || requests.has(r.entryId));
      bounded(r.volumeCuFt, 1000000);
      bounded(r.weightLb, 2000000);
      atLeast(r.volumeCuFt, r.weightLb);
    },
    "entryId",
  );
  sheet(
    "sizes",
    1000,
    "itemId lowCuFt highCuFt lowLb highLb longestIn",
    (r) => {
      link(loose.has(r.itemId));
      range(r.lowCuFt, r.highCuFt, 2000);
      range(r.lowLb, r.highLb, 5000);
      bounded(r.longestIn, 600);
      atLeast(r.lowCuFt, r.lowLb, r.longestIn);
    },
    "itemId",
  );
  sheet("needs", 1, "origin destination services", (r) => {
    for (const end of [r.origin, r.destination]) {
      fields(end, "stairs elevator carryFeet truck");
      bounded(end.stairs, 200, true);
      bounded(end.carryFeet, 100000, true);
      if (end.elevator !== null) flag(end.elevator);
      member(end.truck, TRUCK);
    }
    list(r.services, 12);
    for (const topic of r.services) member(topic, SERVICE);
    distinct(r.services);
  });
  sheet(
    "scopes",
    40,
    "offerId counts quotedBoxes boxBasis plannedBoxes terms",
    (r) => {
      link(offers.has(r.offerId));
      list(r.counts, 1000);
      for (const c of r.counts) {
        fields(c, "itemId quantity");
        link(loose.has(c.itemId));
        requireThat(c.quantity !== null);
        bounded(c.quantity, 10000, true);
      }
      distinct(r.counts.map((c) => c.itemId));
      bounded(r.quotedBoxes, 100000, true);
      bounded(r.plannedBoxes, 100000, true);
      requireThat(
        r.boxBasis === (r.plannedBoxes === null ? "numbered" : "manual"),
        "Use your numbered cartons or one planned total. Check the box count.",
      );
      list(r.terms, 12);
      for (const t of r.terms) {
        fields(t, "service treatment low high");
        member(t.service, SERVICE);
        member(t.treatment, TREATMENT);
        moneyValue(t.low);
        moneyValue(t.high);
        requireThat(
          (t.low === null && t.high === null) ||
            (t.treatment === "extra" && t.low && t.high && t.low.amountCents <= t.high.amountCents),
          `${SERVICE[t.service]} needs a low and high price in order for an extra. Otherwise leave both prices blank.`,
        );
      }
      distinct(r.terms.map((t) => t.service));
    },
    "offerId",
  );
  function city(v) {
    if (v === null) return;
    textValue(v, 80);
    requireThat(I.city(v), "Enter a city name only, or leave it blank.");
  }
  function window(w) {
    if (w === null) return;
    fields(w, "earliestOn latestOn flexibility");
    dateValue(w.earliestOn);
    dateValue(w.latestOn);
    requireThat(
      w.earliestOn &&
        w.latestOn &&
        w.earliestOn <= w.latestOn &&
        (w.flexibility === "unknown" || (w.flexibility === "exact" && w.earliestOn === w.latestOn)),
      "Check the booking window.",
    );
  }
  const current = new Set();
  sheet("reservations", 150, "supersedesId terms", (r) => {
    if (r.supersedesId !== null) link(current.delete(r.supersedesId));
    current.add(r.id);
    const t = r.terms;
    fields(
      t,
      "vendor kind equipment fromCity toCity startWindow endWindow coverage hours workers total",
    );
    textValue(t.vendor, 160);
    requireThat(
      I.publicField(t.vendor),
      "Use just the business name. Leave out phones, addresses and links.",
    );
    member(t.kind, RENTAL);
    textValue(t.equipment, 120, false);
    textValue(t.coverage, 350, false);
    city(t.fromCity);
    city(t.toCity);
    window(t.startWindow);
    window(t.endWindow);
    requireThat(
      !t.startWindow || !t.endWindow || t.startWindow.earliestOn <= t.endWindow.latestOn,
      "End of service can’t come before the start.",
    );
    bounded(t.hours, 500);
    bounded(t.workers, 100, true, 1);
    moneyValue(t.total);
  });
  const prior = new Map();
  sheet("earlierDates", 300, "kind previousOn", (r) => {
    requireThat(["pickup", "delivery"].includes(r.kind));
    dateValue(r.previousOn);
    link(r.previousOn && b.profile[`${r.kind}On`] && prior.get(r.kind) !== r.previousOn);
    prior.set(r.kind, r.previousOn);
  });
  for (const [key, value] of prior) link(b.profile[`${key}On`] !== value);
  sheet(
    "losses",
    1500,
    "entryId declaredValue replacementCost repairEstimate",
    (r) => {
      link(problems.has(r.entryId));
      atLeast(r.declaredValue, r.replacementCost, r.repairEstimate);
      moneyValue(r.declaredValue);
      moneyValue(r.replacementCost);
      moneyValue(r.repairEstimate);
    },
    "entryId",
  );
  const delivered = received(b);
  sheet("placements", 1000, "itemId room careOn", (r) => {
    link(loose.has(r.itemId) && delivered.has(r.itemId));
    textValue(r.room, 80);
    dateValue(r.careOn);
  });
}
