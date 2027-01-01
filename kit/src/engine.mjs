/**
 * All durable records are plain data. No HTML, file handles, functions, or arbitrary links
 * in a move. The browser and iOS use the same Money, DateWindow and MoveTerms vocabulary.
 */

import * as Agenda from "./agenda.mjs";
import * as Aid from "./assistance.mjs";
import * as G from "./cautions.mjs";
import * as I from "./codes.mjs";
import * as Crew from "./crew.mjs";
import * as DateText from "./daychange.mjs";
import * as K from "./equipment.mjs";
import * as Locality from "./locality.mjs";
import * as M from "./measure.mjs";
import * as O from "./methods.mjs";
import * as X from "./planning.mjs";
import * as Receipts from "./receipts.mjs";
import * as R from "./records.mjs";
import * as Registration from "./registration.mjs";
import * as Release from "./releases.mjs";
import * as Rental from "./rentaldata.mjs";
import * as S from "./scope.mjs";
import * as Apart from "./separate.mjs";
import * as Services from "./services.mjs";
import * as Streets from "./streets.mjs";
import * as TagSearch from "./tagsearch.mjs";
import * as T from "./transport.mjs";

export const VERSION = "homer.seattle/1";
export const LIMIT = 3 * 1024 * 1024;
export const STATES = Locality.states;
export const METHOD = {
  professional: "Hire movers",
  self_move: "Move myself",
  rental: "Rent a truck",
  container: "Use a container",
};
export const STAGES = {
  planning: "Planning",
  pickup: "Pickup",
  transit: "On the way",
  delivery: "Delivery",
  closed: "At home",
};
export const ROLE = { unknown: "Role unknown", carrier: "Carrier", broker: "Broker" };
export const PRICE = {
  unknown: "Not stated",
  hourly: "Hourly",
  binding: "Binding",
  nonbinding: "Non-binding",
  binding_not_to_exceed: "Binding, not to exceed",
};
export const COVER = {
  unknown: "Not stated",
  released_value: "Released value",
  full_value: "Full value",
  other: "Other",
};
export const OFFER = { estimate: "Estimate", proposed: "Proposed change", agreed: "Agreed terms" };
export const RESULT = {
  unresolved: "Couldn’t confirm",
  discrepancy: "Details differ",
  matched: "I matched the details",
};
export const CASH = {
  extra_requested: "Extra charge requested",
  payment: "Payment made",
  refund: "Refund received",
  expense: "Other moving expense",
};
export const BOOK = {
  elevator_origin: "Elevator at pickup",
  elevator_destination: "Elevator at delivery",
  parking_origin: "Parking at pickup",
  parking_destination: "Parking at delivery",
  utility: "Utilities",
  services_old: "Old home · utility date",
  services_new: "New home · utility date",
  deposit: "Deposit deadline",
  reminder: "Other reminder",
  home_care: "Home maintenance",
};
export const JOURNAL = {
  crew: "Crew & truck",
  paperwork: "Paperwork",
  loading_started: "Loading started",
  loading_finished: "Loading finished",
  promise: "Promise",
  note: "Note",
};
export const STATUS = {
  loaded: "Loaded",
  withheld: Apart.kept,
  received: "Received",
  damaged: "Received damaged",
  missing: "Missing",
  unchecked: "Unchecked",
};
export const ISSUE = { open: "Open", submitted: "I submitted it", resolved: "Resolved" };
export const DISPOSITION = {
  move: "Taking it",
  donate: "Donate",
  sell: "Sell",
  storage: "Store separately",
  discard: "Discard",
};
export const SOURCE = { wa_utc: "Washington UTC", fmcsa: "FMCSA", other: "Other regulator" };
export const LINKS = {
  ...G.LINKS,
  ...K.links,
  wa: "https://www.utc.wa.gov/hiring-mover",
  waDirectory: "https://www.utc.wa.gov/companies?exposed_select_industry=568&page=0",
  impersonation:
    "https://www.fmcsa.dot.gov/mission/help/broker-and-carrier-fraud-and-identity-theft",
  guide: "https://www.utc.wa.gov/MovingGuide",
  waTariff: "https://www.utc.wa.gov/MovingCompanies",
  waHelp: Aid.sites.waHelp,
  federal: "https://ai.fmcsa.dot.gov/hhg/search.asp",
  federalGuide: "https://www.fmcsa.dot.gov/protect-your-move/select-mover",
  federalHelp: Aid.sites.federalHelp,
  federalLoss: "https://www.fmcsa.dot.gov/protect-your-move/what-if-problems",
  federalRefusal: Aid.sites.federalRefusal,
  federalFAQ: Aid.sites.federalFAQ,
  curb: "https://www.seattle.gov/transportation/permits-and-services/permits/parking-permits/temporary-no-parking-permits",
  container:
    "https://www.seattle.gov/transportation/permits-and-services/permits/storage-container-and-residential-dumpster-permits",
  utilities: "https://myutilities.seattle.gov/",
  usps: "https://www.usps.com/manage/forward.htm",
  reuse: "https://info.kingcounty.gov/services/recycling-garbage/solid-waste/what-do-i-do-with/",
};

export function route(p) {
  if (!STATES.includes(p.fromState) || !STATES.includes(p.toState))
    return {
      key: "unknown",
      source: "other",
      title: "Confirm which rules apply",
      help: "Ask the transport regulator where you start and finish. Choose both US states to see state or federal contacts for this route.",
    };
  if (p.fromState !== p.toState)
    return {
      key: "interstate",
      source: "fmcsa",
      title: "Check interstate authority",
      help: "Use the federal household goods search. Compare each legal name, USDOT number and phone. Check authority for the actual service and read the complaint history. Check a broker and its carrier separately.",
      search: "federal",
      guide: "federalGuide",
      complaint: "federalHelp",
      phone: Aid.phones.interstate,
    };
  if (p.fromState === "WA")
    return {
      key: "washington",
      source: "wa_utc",
      title: "Check the Washington permit",
      help: "For a move wholly within Washington, use the Utilities and Transportation Commission (UTC) list. Match the carrier’s permit, name and phone, then ask about complaints. A USDOT number alone doesn’t establish a Washington permit.",
      search: "wa",
      guide: "guide",
      complaint: "waHelp",
      phone: Aid.phones.washington,
    };
  return {
    key: "state",
    source: "other",
    title: "Check your state’s moving rules",
    help: "Ask your state’s transportation or consumer protection office which permits and complaint records cover your move.",
  };
}

export function lossGuidance(p) {
  const r = route(p);
  if (r.key === "washington")
    return {
      title: "Moving within Washington",
      body: "For a covered Washington move, file a written loss or damage claim with the mover within nine months of actual delivery. If the mover never delivers, the rule uses the originally scheduled delivery date. Check any disputed or expected delivery date with UTC right away. Identify the property, include a copy of the bill of lading and keep damaged goods for inspection. Pay proper moving charges before filing. Ask UTC about disputed demands.",
      source: "guide",
    };
  if (r.key === "interstate")
    return {
      title: "Moving between US states",
      body: "FMCSA says to file a written loss or damage claim with the mover within nine months of delivery. Request the carrier’s form and dispute settlement information. If nothing was delivered, ask about the applicable deadline right away.",
      source: "federalLoss",
    };
  return {
    title: "Check the filing deadline",
    body: "Ask the carrier and the transport regulator for the written claim process and deadlines for this trip. Explain if this is part of a longer move, a storage service or a rental.",
    source: null,
  };
}

// A half-entered address or date must not block a payment or offer record.
// The UI describes what is left out and holds this exact value until save.
export function quickStart(profile) {
  const b = blank();
  try {
    b.profile = Locality.accept(profile);
    return { base: validate(b), omitted: false };
  } catch {
    b.profile = {
      fromCity: "",
      toCity: "",
      pickupOn: null,
      deliveryOn: null,
      fromState: Locality.fallbackState(profile.fromCity, profile.fromState),
      toState: Locality.fallbackState(profile.toCity, profile.toState),
      method: Object.hasOwn(METHOD, profile.method) ? profile.method : "professional",
    };
    return { base: validate(b), omitted: true };
  }
}

export function place(city, state, fallback) {
  return [city, state].filter(Boolean).join(", ") || fallback;
}

export function trip(p) {
  return `${place(p.fromCity, p.fromState, "Origin open")} → ${place(p.toCity, p.toState, "Destination open")}`;
}

export function isSeattle(p, side) {
  return p[`${side}State`] === "WA" && p[`${side}City`].toLowerCase() === "seattle";
}

export const dollars = R.dollars;
export const amount = (cents) => ({ amountCents: cents, currency: "USD" });
export const priceText = (money) => dollars(money?.amountCents ?? null);
export const priceInput = (money) => (money ? (money.amountCents / 100).toFixed(2) : "");
export function readUSD(input, positive = false) {
  const s = input.trim().replace(/^\$/, "");
  if (!input.trim() && !positive) return null;
  const [whole, part = ""] = s.replaceAll(",", "").split(".");
  const cents = Number(whole) * 100 + Number(part.padEnd(2, "0"));
  requireThat(
    /^(?:[0-9]{1,7}|[0-9]{1,3}(?:,[0-9]{3}){1,2})(?:\.[0-9]{1,2})?$/.test(s) &&
      Number.isSafeInteger(cents) &&
      cents <= 999999999,
    "Use a USD amount up to $9,999,999.99 with no more than two decimal places.",
  );
  requireThat(!positive || cents > 0, "Enter an amount greater than zero.");
  return amount(cents);
}

export const dayLocal = (date = new Date()) =>
  [
    date.getFullYear(),
    String(date.getMonth() + 1).padStart(2, "0"),
    String(date.getDate()).padStart(2, "0"),
  ].join("-");
export const shiftDay = (day, offset) =>
  day
    ? new Date(Date.parse(`${day}T12:00:00Z`) + offset * 86400000).toISOString().slice(0, 10)
    : null;
export const dayName = (day, year = true) =>
  day
    ? new Intl.DateTimeFormat("en-US", {
        month: "short",
        day: "numeric",
        year: year ? "numeric" : undefined,
        timeZone: "UTC",
      }).format(new Date(`${day}T12:00:00Z`))
    : "Date open";
export const instant = (at) =>
  new Intl.DateTimeFormat("en-US", {
    year: "numeric",
    month: "short",
    day: "numeric",
    hour: "numeric",
    minute: "2-digit",
    timeZoneName: "short",
  }).format(new Date(at));
export const when = (start, end = null) =>
  !start
    ? "Not stated"
    : !end || start === end
      ? dayName(start)
      : `${dayName(start, start.slice(0, 4) !== end.slice(0, 4))} – ${dayName(end)}`;
export function windowOf(first, last) {
  if (!first && !last) return null;
  requireThat(first && (!last || first <= last), "Set a start date before or on its end date.");
  return { earliestOn: first, latestOn: last || first, flexibility: "unknown" };
}

export function blank() {
  return {
    format: VERSION,
    demo: false,
    profile: {
      fromCity: "",
      fromState: "",
      toCity: "",
      toState: "",
      pickupOn: null,
      deliveryOn: null,
      method: "professional",
    },
    stage: "planning",
    selected: null,
    offers: [],
    checks: [],
    bookings: [],
    done: [],
    items: [],
    journal: [],
    entries: [],
    conditions: [],
    updates: [],
  };
}
export function terms(vendor = "") {
  return {
    vendor,
    role: "unknown",
    carrier: null,
    identifier: null,
    quoteType: "unknown",
    total: null,
    deposit: null,
    pickup: null,
    delivery: null,
    valuation: "unknown",
    cancellationOn: null,
    terms: null,
    written: false,
    surveyed: false,
    cashOnly: false,
    blankFields: false,
  };
}
// Local record and calendar IDs only. Some contexts expose random bytes
// without randomUUID. RFC 9562 section 5.4 fixes six of the 128 bits for UUIDv4.
function recordID() {
  try {
    const source = globalThis.crypto;
    if (typeof source?.randomUUID === "function") return source.randomUUID();
    if (typeof source?.getRandomValues === "function") {
      const bytes = source.getRandomValues(new Uint8Array(16));
      bytes[6] = (bytes[6] & 0x0f) | 0x40;
      bytes[8] = (bytes[8] & 0x3f) | 0x80;
      const hex = Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
      return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
    }
  } catch {
    // The host may refuse access. Do not use a clock or a weaker source.
  }
  throw new Error(
    "This browser can’t create a new record or reminder. Keep this tab open. Try another browser or use the paper worksheet.",
  );
}

export function make(data, at = new Date()) {
  const id = recordID();
  return { id, occurredAt: at.toISOString(), ...data };
}
export const byId = (list, id) => list.find((row) => row.id === id) ?? null;
export const chosen = (b) => byId(b.offers, b.selected);
export const withMover = (b) => b.profile.method === "professional";

function requireThat(condition, message = "This copy has an invalid or incomplete record.") {
  if (!condition) throw new Error(message);
}
function fields(value, names) {
  requireThat(value && typeof value === "object" && !Array.isArray(value));
  const allowed = names.split(" ");
  requireThat(
    Object.keys(value).length === allowed.length && allowed.every((k) => Object.hasOwn(value, k)),
    "Unexpected or missing fields. Open a complete Homer Seattle copy.",
  );
}
function member(value, map) {
  requireThat(typeof value === "string" && Object.hasOwn(map, value));
}
function flag(...values) {
  requireThat(values.every((v) => typeof v === "boolean"));
}
function textValue(value, max, required = true) {
  if (!required && value === null) return;
  requireThat(
    typeof value === "string" &&
      value === value.trim() &&
      value.length > 0 &&
      Array.from(value).length <= max,
    `Check that required text is present and fits in ${max} characters.`,
  );
  // Disallow hidden controls, unpaired surrogates and changes of writing direction in exported text.
  requireThat(
    !/[\p{Cc}\p{Cs}\u202a-\u202e\u2066-\u2069]/u.test(value.replaceAll("\n", "")),
    "Remove hidden control characters or line breaks, then try again.",
  );
  requireThat(
    I.redact(value) === value,
    "Remove door, alarm or access codes before keeping a record.",
  );
}

// Apply the same check again at the last action. Reading a previously
// generated draft does not cover numbers later entered in the editor.
export function shareText(text) {
  requireThat(
    typeof text === "string" && text.trim() && text.length <= 200000,
    "Review the text first. Keep it to 200,000 characters or less.",
  );
  requireThat(
    !/[\p{Cc}\p{Cs}\u202a-\u202e\u2066-\u2069]/u.test(text.replace(/[\t\n\r]/gu, "")),
    "Remove hidden control characters before sharing this draft.",
  );
  requireThat(
    I.redact(text) === text,
    "Remove door, alarm or access codes before sharing. Your text is still here to edit.",
  );
  return text;
}
export function validDay(day) {
  return (
    typeof day === "string" &&
    /^(19|20|21)\d{2}-\d{2}-\d{2}$/.test(day) &&
    Number.isFinite(Date.parse(`${day}T00:00:00Z`)) &&
    shiftDay(day, 0) === day
  );
}
function dateValue(day) {
  if (day === null) return;
  requireThat(validDay(day), "Choose a real calendar date from 1900 to 2199.");
}
function windowValue(w) {
  if (w === null) return;
  fields(w, "earliestOn latestOn flexibility");
  dateValue(w.earliestOn);
  dateValue(w.latestOn);
  requireThat(
    w.earliestOn && w.latestOn && w.earliestOn <= w.latestOn && w.flexibility === "unknown",
    "A date range must end on or after it starts.",
  );
}
function moneyValue(m, required = false) {
  if (m === null && !required) return;
  fields(m, "amountCents currency");
  requireThat(
    m.currency === "USD" &&
      Number.isSafeInteger(m.amountCents) &&
      m.amountCents >= (required ? 1 : 0) &&
      m.amountCents <= 999999999,
    "Use USD amounts within the supported range.",
  );
}
function offerTerms(t) {
  fields(t, Object.keys(terms()).join(" "));
  textValue(t.vendor, 160);
  textValue(t.carrier, 160, false);
  textValue(t.identifier, 64, false);
  textValue(t.terms, 600, false);
  requireThat(
    I.publicField(t.vendor) && I.publicField(t.carrier) && I.publicField(t.identifier, true),
    "Keep only business names and registrations in those fields. Remove phone numbers, links, email and street addresses.",
  );
  member(t.role, ROLE);
  member(t.quoteType, PRICE);
  member(t.valuation, COVER);
  moneyValue(t.total);
  moneyValue(t.deposit);
  windowValue(t.pickup);
  windowValue(t.delivery);
  requireThat(
    !t.pickup || !t.delivery || t.pickup.earliestOn <= t.delivery.latestOn,
    "Delivery cannot end before pickup begins.",
  );
  dateValue(t.cancellationOn);
  flag(t.written, t.surveyed, t.cashOnly, t.blankFields);
}
export function suggestCounts(b, raw) {
  return S.suggestions(b, raw);
}
export function same(a, b) {
  const key = (s) => (s ?? "").toLowerCase().replace(/[^\p{L}\p{N}]/gu, "");
  return key(a) !== "" && key(a) === key(b);
}
export const ID = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
function validateProfile(p) {
  fields(p, "fromCity fromState toCity toState pickupOn deliveryOn method");
  for (const city of [p.fromCity, p.toCity]) {
    if (city !== "") textValue(city, 80);
    requireThat(
      !city || I.city(city),
      "Use city names only, or leave them blank. Leave out contacts and street addresses.",
    );
  }
  for (const state of [p.fromState, p.toState]) requireThat(state === "" || STATES.includes(state));
  member(p.method, METHOD);
  dateValue(p.pickupOn);
  dateValue(p.deliveryOn);
  requireThat(
    !p.pickupOn || !p.deliveryOn || p.pickupOn <= p.deliveryOn,
    "Delivery can’t be before pickup.",
  );
}
// Compatibility with original guide files. A personal note may be read
// even if it no longer meets the requirements for a fresh comparison.
function historicalNote(t, c) {
  const expected = c.subject === "carrier" ? t.carrier : t.vendor;
  return (
    (same(expected, c.registeredName) || Registration.sameName(expected, c.registeredName)) &&
    /\d/.test(c.registration || "") &&
    (c.subject === "carrier" || !t.identifier || same(t.identifier, c.registration))
  );
}
export function validate(book) {
  const detailed = book && Object.hasOwn(book, "worksheets");
  const extended = detailed && Object.hasOwn(book, "planning");
  const decided = extended && Object.hasOwn(book, "choices");
  fields(
    book,
    Object.keys(blank()).join(" ") +
      (detailed ? " worksheets" : "") +
      (extended ? " planning" : "") +
      (decided ? " choices" : "") +
      (book && Object.hasOwn(book, "deliveryReports") ? " deliveryReports" : "") +
      (book && Object.hasOwn(book, "shifts") ? " shifts" : "") +
      (book && Object.hasOwn(book, "walks") ? " walks" : "") +
      (book && Object.hasOwn(book, "separate") ? " separate" : "") +
      (book && Object.hasOwn(book, "mail") ? " mail" : ""),
  );
  requireThat(
    book.format === VERSION,
    "Choose a Homer Seattle version 1, 2, 3, 4, 5, 6, 7, 8, 9 or 10 file.",
  );
  flag(book.demo);
  validateProfile(book.profile);
  member(book.stage, STAGES);
  const ids = new Set();
  function rows(key, limit, names, check, holder = book) {
    const list = holder[key];
    requireThat(
      Array.isArray(list) && list.length <= limit,
      `This file supports up to ${limit} ${key}.`,
    );
    for (const row of list) {
      fields(row, `id occurredAt ${names}`);
      requireThat(
        typeof row.id === "string" && ID.test(row.id) && !ids.has(row.id),
        "Duplicate or invalid record identity.",
      );
      requireThat(
        typeof row.occurredAt === "string" &&
          row.occurredAt.length === 24 &&
          Number.isFinite(Date.parse(row.occurredAt)) &&
          new Date(row.occurredAt).toISOString() === row.occurredAt &&
          /^(19|20|21)\d{2}/.test(row.occurredAt),
        "Check the record’s time.",
      );
      check(row);
      ids.add(row.id);
    }
  }
  const offers = new Map();
  rows("offers", 40, "kind baselineId terms", (o) => {
    member(o.kind, OFFER);
    offerTerms(o.terms);
    requireThat(
      o.baselineId === null || offers.has(o.baselineId),
      "The earlier version of this quote is missing.",
    );
    offers.set(o.id, o);
  });
  const usable = (id) => id === null || (offers.has(id) && offers.get(id).kind !== "proposed");
  requireThat(
    usable(book.selected) && (withMover(book) || book.selected === null),
    "Select an estimate or agreed terms.",
  );
  rows("checks", 240, "offerId source subject result registeredName registration", (c) => {
    const t = offers.get(c.offerId)?.terms;
    requireThat(t && (c.subject === "company" || (c.subject === "carrier" && t.carrier)));
    member(c.source, SOURCE);
    member(c.result, RESULT);
    textValue(c.registeredName, 160, false);
    textValue(c.registration, 64, false);
    requireThat(
      I.publicField(c.registeredName) && I.publicField(c.registration, true),
      "Use only the official company name and registration. Compare phone numbers below.",
    );
    if (c.result === "matched")
      requireThat(
        historicalNote(t, c),
        "For a match, use the official name and number for this party. Choose “Details differ” for a discrepancy.",
      );
  });
  const bookings = new Map();
  rows("bookings", 300, "kind label startOn endOn supersedesId", (b) => {
    member(b.kind, BOOK);
    textValue(b.label, 120);
    dateValue(b.startOn);
    dateValue(b.endOn);
    requireThat(b.startOn && b.endOn && b.startOn <= b.endOn, "Check your reservation dates.");
    requireThat(b.supersedesId === null || bookings.get(b.supersedesId) === b.kind);
    bookings.delete(b.supersedesId);
    if (utilityHome(b.kind)) {
      requireThat(
        b.startOn === b.endOn &&
          b.label === BOOK[b.kind] &&
          !Array.from(bookings.values()).includes(b.kind),
        "Check the utility date and its earlier versions.",
      );
    }
    bookings.set(b.id, b.kind);
  });
  requireThat(
    Array.isArray(book.done) &&
      book.done.length <= 500 &&
      new Set(book.done).size === book.done.length,
  );
  // Old tasks can be hidden by a method change, move closure or a superseded
  // booking. Preserve them, but never accept arbitrary completion keys.
  const allowed = new Set([
    "check-shortlist",
    "agreement-shortlist",
    "transport",
    "compare",
    "access",
    "utilities",
    "services-old",
    "services-new",
    "address",
    "curb-pickup",
    "curb-delivery",
    "post-pickup",
    "post-delivery",
    "container-pickup",
    "container-delivery",
    "reuse",
    "supplies",
    "essentials",
    "before",
    "pickup",
    "delivery",
    "receipts",
    "unpack",
    "warranties",
  ]);
  for (const offer of book.offers) {
    if (offer.kind !== "proposed") {
      for (const prefix of ["check-", "agreement-", "cancel-"]) allowed.add(prefix + offer.id);
    }
  }
  for (const booking of book.bookings)
    if (!utilityHome(booking.kind) || bookings.has(booking.id))
      allowed.add(`booking-${booking.id}`);
  if (decided) {
    O.validate(book, { fields, member, requireThat, moneyValue });
    for (const key of O.taskKeys(book.choices, book.profile.method)) allowed.add(key);
  }
  for (const key of book.done) requireThat(allowed.has(key));
  validateMail(book);
  const tags = new Set(),
    pieces = new Set();
  rows("items", 1000, "number label room type fragile packed disposition", (item) => {
    requireThat(
      Number.isInteger(item.number) &&
        item.number >= 1 &&
        item.number <= 9999 &&
        !tags.has(item.number),
      "Use a unique tag from 1 to 9999.",
    );
    tags.add(item.number);
    textValue(item.label, 120);
    textValue(item.room, 60);
    requireThat(["item", "box"].includes(item.type));
    member(item.disposition, DISPOSITION);
    flag(item.fragile, item.packed);
    if (item.disposition === "move") pieces.add(item.id);
    else requireThat(!item.packed, "Unpack this line before leaving it behind.");
  });
  rows("journal", 500, "kind detail", (n) => {
    member(n.kind, JOURNAL);
    textValue(n.detail, 500);
  });
  const issueIDs = new Set();
  rows("entries", 1000, "kind amount reason offerId", (e) => {
    member(e.kind, CASH);
    moneyValue(e.amount, true);
    textValue(e.reason, 300);
    requireThat(usable(e.offerId) && (e.kind !== "expense" || e.offerId === null));
    if (e.kind === "extra_requested") issueIDs.add(e.id);
  });
  rows("conditions", 3000, "subjectId status detail offerId", (c) => {
    requireThat(
      pieces.has(c.subjectId) && usable(c.offerId),
      "A truck record must refer to a moving piece and an existing offer, if selected.",
    );
    member(c.status, STATUS);
    textValue(c.detail, 400, false);
    if (["damaged", "missing"].includes(c.status)) issueIDs.add(c.id);
  });
  rows("updates", 1500, "entryId state remedy amount", (u) => {
    requireThat(issueIDs.has(u.entryId), "This issue no longer exists.");
    member(u.state, ISSUE);
    textValue(u.remedy, 300, false);
    moneyValue(u.amount);
  });
  Apart.validate(book, rows, requireThat);
  if (Object.hasOwn(book, "walks")) {
    requireThat(
      Array.isArray(book.walks) && book.walks.length > 0,
      "This copy needs at least one rental room record.",
    );
    rows("walks", Rental.maximum, "walk", ({ walk }) => {
      requireThat(
        !Rental.issue(walk, validDay),
        "Check the rental room entries. Remove private codes, addresses and contacts.",
      );
    });
  }
  if (Object.hasOwn(book, "shifts")) {
    requireThat(
      Array.isArray(book.shifts) && book.shifts.length > 0,
      "This file needs a crew log.",
    );
    rows("shifts", 30, "shift", ({ shift }) => {
      Crew.check(shift);
      requireThat(
        usable(shift.offerId),
        "Review which estimate or agreement goes with this crew log.",
      );
    });
  }
  if (Object.hasOwn(book, "deliveryReports"))
    Release.validate(book, {
      rows,
      fields,
      member,
      moneyValue,
      requireThat,
      textValue,
      usable,
      issue: ISSUE,
    });
  if (detailed)
    R.validate(book, { fields, member, rows, flag, requireThat, moneyValue, dateValue, textValue });
  if (extended)
    X.validate(book, { fields, member, rows, flag, dateValue, textValue, method: METHOD });
  if (book.separate) Apart.quantities(book, X.quantities(book), requireThat);
  requireThat(
    new TextEncoder().encode(JSON.stringify(R.wire(book))).length <= LIMIT,
    "This copy would exceed 3 MB. Save a copy and remove unnecessary records.",
  );
  return book;
}

// A file is an untrusted report. Remember its preexisting checks for this
// session only. A later in-person check receives its own ID and date.
const imported = new WeakMap();
export function serialize(book) {
  return JSON.stringify(R.wire(validate(book)));
}

// The two decoders can choose different values if an object has two fields
// with the same name. Scan after the native JSON parser checked the grammar.
// Ignore braces inside strings and recognize escaped property names.
export function unambiguous(raw) {
  const stack = [];
  for (let i = 0; i < raw.length; i++) {
    const c = raw[i];
    if (c === "{" || c === "[") {
      requireThat(stack.length < 32, "This copy is too deeply nested.");
      stack.push(c === "{" ? new Set() : null);
    } else if (c === "}" || c === "]") stack.pop();
    else if (c === '"') {
      const start = i;
      for (i++; i < raw.length && raw[i] !== '"'; i++) if (raw[i] === "\\") i++;
      let j = i + 1;
      while (j < raw.length && " \r\n\t".includes(raw[j])) j++;
      if (raw[j] === ":") {
        const key = JSON.parse(raw.slice(start, i + 1));
        const seen = stack.at(-1);
        requireThat(
          seen && !seen.has(key),
          "A record contains two fields with the same name. Choose a fresh copy.",
        );
        seen.add(key);
      }
    }
  }
}

export function parseBytes(bytes) {
  requireThat(
    bytes?.byteLength > 0 && bytes.byteLength <= LIMIT,
    "Choose a nonempty Homer copy no larger than 3 MB.",
  );
  let raw;
  try {
    raw = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
  } catch {
    throw new Error("Choose an unmodified UTF-8 copy. Some characters were damaged.");
  }
  return parseBook(raw);
}
export function parseBook(raw) {
  requireThat(
    typeof raw === "string" && new TextEncoder().encode(raw).length <= LIMIT,
    "Choose a file no larger than 3 MB.",
  );
  let obj;
  try {
    obj = JSON.parse(raw);
  } catch {
    throw new Error("This isn’t a readable Homer copy. Choose the .json file you downloaded.");
  }
  unambiguous(raw);
  const names = Object.keys(blank()).join(" ");
  const withMail = obj?.format === R.MAIL;
  const withPersonal = obj?.format === R.SEPARATE || withMail;
  const withRooms = obj?.format === R.INSPECTIONS || withPersonal;
  const withServices = obj?.format === R.SERVICES || withRooms;
  if (obj?.format === R.RELEASE || obj?.format === R.SHIFTS || withServices) {
    const withTime = obj.format === R.SHIFTS || withServices;
    fields(
      obj,
      withTime
        ? "format move worksheets planning choices deliveryReports shifts" +
            (withRooms ? " walks" : "") +
            (withPersonal ? " separate" : "") +
            (withMail ? " mail" : "")
        : "format move worksheets planning choices reports contacts outcomes",
    );
    fields(obj.move, names);
    const {
      move,
      worksheets,
      planning,
      choices,
      reports,
      contacts,
      outcomes,
      shifts,
      walks,
      separate,
      mail,
    } = obj;
    requireThat(
      (planning === null || worksheets !== null) && (choices === null || planning !== null),
      "Expected the whole move with all worksheets.",
    );
    const deliveryReports = withTime ? obj.deliveryReports : { reports, contacts, outcomes };
    obj = { ...move };
    if (worksheets !== null) obj.worksheets = worksheets;
    if (planning !== null) obj.planning = planning;
    if (choices !== null) obj.choices = choices;
    if (deliveryReports !== null) obj.deliveryReports = deliveryReports;
    if (withPersonal) {
      requireThat(Array.isArray(walks));
      if (withMail) {
        requireThat(Array.isArray(separate));
        obj.mail = mail;
      }
      if (!withMail || separate.length) obj.separate = separate;
    }
    if (withRooms && (!withPersonal || walks.length)) obj.walks = walks;
    if (withServices) requireThat(Array.isArray(shifts));
    if (withTime && (!withServices || shifts.length > 0)) obj.shifts = shifts;
  } else if (obj?.format === R.DECISIONS) {
    fields(obj, "format move worksheets planning choices");
    fields(obj.move, names);
    obj = { ...obj.move, worksheets: obj.worksheets, planning: obj.planning, choices: obj.choices };
  } else if (obj?.format === R.PLANNER) {
    fields(obj, "format move worksheets planning");
    fields(obj.move, names);
    obj = { ...obj.move, worksheets: obj.worksheets, planning: obj.planning };
  } else if (obj?.format === R.VERSION) {
    fields(obj, "format move worksheets");
    fields(obj.move, names);
    obj = { ...obj.move, worksheets: obj.worksheets };
  } else {
    requireThat(
      obj?.format === VERSION,
      "Choose a Homer Seattle version 1, 2, 3, 4, 5, 6, 7, 8, 9 or 10 file.",
    );
    fields(obj, names);
  }
  validate(obj);
  requireThat(
    withRooms || R.hasUtilities(obj) === withServices,
    "Check the saved version of this utility plan.",
  );
  imported.set(obj, new Set([...obj.checks, ...(obj.planning?.costs ?? [])].map((c) => c.id)));
  return obj;
}

export const importedOption = (book, row) => imported.get(book)?.has(row.id) === true;

// Only these broad, explicitly reviewed steps may survive this visit.
// A manual whole-reminder check can also exist without any saved steps.
export const addressGroups = Object.freeze(["post", "senders", "records"]);
export function setAddressTask(book, done) {
  book.done = book.done.filter((k) => k !== "address");
  if (done) book.done.push("address");
  delete book.mail;
  mailSessions.delete(book);
}
function validateMail(book) {
  if (!Object.hasOwn(book, "mail")) return;
  const rows = book.mail;
  requireThat(
    Array.isArray(rows) &&
      rows.length > 0 &&
      rows.length <= addressGroups.length &&
      addressGroups.filter((k) => rows.includes(k)).every((k, i) => rows[i] === k) &&
      new Set(rows).size === rows.length &&
      rows.every((k) => addressGroups.includes(k)) &&
      book.done.includes("address") === (rows.length === addressGroups.length),
    "Check the saved mail review. It can only contain the three general steps.",
  );
}
// A check for the old location or start day cannot follow a new one.
// Use offer dates only while they supply that end of the trip. A different
// carrier on the same days is not a new postal instruction.
export function addressContext(book) {
  const p = book.profile;
  const terms = chosen(book)?.terms;
  const place = (value) => value.trim().normalize("NFC").toLowerCase();
  const day = (on, w) => on || (w ? [w.earliestOn, w.latestOn, w.flexibility] : null);
  return JSON.stringify([
    place(p.fromCity),
    p.fromState,
    place(p.toCity),
    p.toState,
    day(p.pickupOn, terms?.pickup),
    day(p.deliveryOn, terms?.delivery),
  ]);
}
const mailSessions = new WeakMap();
export function mailSession(book) {
  if (!mailSessions.has(book)) mailSessions.set(book, {});
  return mailSessions.get(book);
}
function followMail(book, next) {
  const active = mailSessions.has(book);
  const done = book.done.includes("address");
  if ((active || done || book.mail) && addressContext(book) !== addressContext(next)) {
    setAddressTask(next, false);
  } else if (
    active &&
    (book.stage !== next.stage ||
      done !== next.done.includes("address") ||
      (book.mail ?? []).join() !== (next.mail ?? []).join())
  ) {
    mailSessions.delete(next);
  }
}

// A check describes the bag for this journey. A changed estimate can
// widen the gap even if the first scheduled day is unchanged. Compare
// both ends and the source, independently of appointment notes and bills.
export function essentialsVersion(book) {
  const p = book.profile;
  const terms = chosen(book)?.terms;
  const bounds = (w) => (w ? [w.earliestOn, w.latestOn, w.flexibility] : null);
  return JSON.stringify([
    p.fromCity,
    p.fromState,
    p.toCity,
    p.toState,
    p.method,
    p.pickupOn,
    p.deliveryOn,
    book.selected,
    bounds(terms?.pickup),
    bounds(terms?.delivery),
  ]);
}
// Transient identity survives edits to this in-memory copy. An imported
// copy, even byte-for-byte identical, starts a separate review session.
const journeys = new WeakMap();
export function localJourney(book) {
  if (!journeys.has(book)) journeys.set(book, {});
  return journeys.get(book);
}
export function reopenEssentials(book) {
  journeys.delete(book);
  book.done = book.done.filter((k) => k !== "essentials");
}
export function update(book, change) {
  const next = structuredClone(book);
  if (journeys.has(book)) journeys.set(next, journeys.get(book));
  if (mailSessions.has(book)) mailSessions.set(next, mailSessions.get(book));
  if (imported.has(book)) imported.set(next, imported.get(book));
  if (resolved.has(book)) resolved.set(next, resolved.get(book));
  Registration.follow(book, next);
  change(next);
  O.refresh(book, next);
  X.updateReferences(book, next);
  followMail(book, next);
  if (
    (journeys.has(book) || book.done.includes("essentials")) &&
    essentialsVersion(book) !== essentialsVersion(next)
  )
    reopenEssentials(next);
  if (
    journeys.has(book) &&
    (book.stage !== next.stage ||
      book.done.includes("essentials") !== next.done.includes("essentials"))
  )
    journeys.delete(next);
  // A completion applies at one stop, with one set of recorded details.
  // Never reopen unrelated tasks just because another item was updated.
  for (const [side, stop] of [
    ["from", "pickup"],
    ["to", "delivery"],
  ]) {
    const home = side === "from" ? "old" : "new";
    const checks = utilityKeys(book, home);
    if (
      book.done.some((k) => checks.has(k)) &&
      utilityVersion(book, home) !== utilityVersion(next, home)
    )
      next.done = next.done.filter((k) => !checks.has(k));
    const keys = [`post-${stop}`, `curb-${stop}`, `container-${stop}`];
    if (
      book.done.some((k) => keys.includes(k)) &&
      streetVersion(book, side) !== streetVersion(next, side)
    )
      next.done = next.done.filter((k) => !keys.includes(k));
  }
  return validate(next);
}

export function startCrew(book, mark, part = "whole_move") {
  const row = make({ shift: Crew.start(mark, part) }, new Date(mark.enteredAt));
  return update(book, (next) => {
    next.shifts ??= [];
    next.shifts.push(row);
  });
}

// Suggestions are selectable single rates, never permission to use the
// rest of a worksheet as an observed shift. Keep this review out of the file.
export function crewRates(book, log) {
  if (!Crew.canReuse(log.bill) || !book.planning?.costs?.length) return [];
  if (
    log.offerId &&
    !X.latestOffers(book).some((o) => o.id === log.offerId && o.kind !== "proposed")
  )
    return [];
  const live = new Set(T.current(book).map((r) => r.id));
  const choices = [];
  book.planning.costs.forEach((row, index) => {
    const sheet = row.sheet;
    if (
      sheet.offerId !== log.offerId ||
      row.changed.length ||
      importedOption(book, row) ||
      !sheet.reservationIds.every((id) => live.has(id))
    )
      return;
    const stamp = JSON.stringify(row);
    sheet.lines.forEach((line, i) => {
      const terms = Crew.plannedTerms(line, log.part);
      if (terms)
        choices.push({
          id: `${row.id}-${i}`,
          stamp,
          title: `${index + 1} · ${sheet.title} · line ${i + 1}`,
          terms,
          part: log.part,
          offerId: log.offerId,
        });
    });
  });
  return choices;
}

function checkCrewRate(book, row, action) {
  requireThat(
    action.checked === true,
    "Check the rate, time rule and minimum against the written terms for this shift.",
  );
  const active = crewRates(book, row.shift).find((x) => x.id === action.source.id);
  requireThat(
    active &&
      JSON.stringify(active) === JSON.stringify(action.source) &&
      action.type === "details" &&
      action.part === active.part &&
      action.offerId === active.offerId &&
      Object.entries(active.terms).every(
        ([key, value]) => JSON.stringify(action.bill[key]) === JSON.stringify(value),
      ),
    "This worksheet or move changed. Return to the log and review a current rate.",
  );
}

// Commit against exactly the log visible when the editor opened. A help
// detour or an unrelated change is harmless. An older bill draft is not.
export function editCrew(book, prior, action, at = new Date()) {
  const current = byId(book.shifts ?? [], prior?.id);
  requireThat(
    current && JSON.stringify(current) === JSON.stringify(prior),
    "This log changed. Reopen it and review the latest marks.",
  );
  if (action.source) checkCrewRate(book, current, action);
  return update(book, (next) => {
    if (action.type === "erase") {
      next.shifts = next.shifts.filter((row) => row.id !== current.id);
      if (!next.shifts.length) delete next.shifts;
      return;
    }
    const row = byId(next.shifts, current.id);
    row.shift = Crew.change(row.shift, action);
    row.occurredAt = at.toISOString();
  });
}

export const tag = (item) =>
  `${item.type === "box" ? "Box" : "Item"} ${String(item.number).padStart(2, "0")}`;
export const offerLabel = (offer) =>
  offer
    ? `${offer.terms.vendor} · ${OFFER[offer.kind]} · ${priceText(offer.terms.total)}`
    : "No linked offer";
export function offerReference(b, offer) {
  const at = offer ? b.offers.findIndex((x) => x.id === offer.id) : -1;
  return at >= 0 ? `#${at + 1} · ${offerLabel(b.offers[at])}` : offerLabel(null);
}
const span = (w) => when(w?.earliestOn, w?.latestOn);
export function termRows(t) {
  return [
    ["Company", t.vendor],
    ["Role", ROLE[t.role]],
    ["Carrier", t.carrier ?? "Not named"],
    ["Registration", t.identifier ?? "Not stated"],
    ["Total", priceText(t.total)],
    ["Pricing", PRICE[t.quoteType]],
    ["Deposit", priceText(t.deposit)],
    ["Pickup", span(t.pickup)],
    ["Delivery", span(t.delivery)],
    ["Valuation", COVER[t.valuation]],
    ["Cancel by", when(t.cancellationOn)],
    ["Other terms", t.terms ?? "Not stated"],
    ["Written estimate", t.written ? "Yes" : "Unconfirmed"],
    ["Survey", t.surveyed ? "Yes" : "Unconfirmed"],
    ["Cash only", t.cashOnly ? "Yes" : "Not flagged"],
    ["Blank fields", t.blankFields ? "Yes" : "Not flagged"],
  ];
}
export function differences(from, to) {
  const before = termRows(from);
  return termRows(to).flatMap(([name, value], i) => {
    if (before[i][1] !== value) return [{ name, from: before[i][1], to: value }];
    const key = { Carrier: "carrier", Registration: "identifier", "Other terms": "terms" }[name];
    const mark = (v) => (v === null ? "No entry" : `“${v}”`);
    if (key && from[key] !== to[key]) return [{ name, from: mark(from[key]), to: mark(to[key]) }];
    return [];
  });
}

// Keep just a comparison for this specific inquiry. No raw number belongs in
// a check or download. Unknown includes extensions, short and non-US numbers.
export const comparePhone = Registration.comparePhone;
export const permitRow = Registration.permitRow;
export function inquiry(b, c) {
  return c ? (R.lookup(b, "calls", "checkId", c.id)?.inquiry ?? null) : null;
}
export function historyLabel(b, o, c) {
  if (c.result !== "matched") return RESULT[c.result];
  if (imported.get(b)?.has(c.id)) return "Reported match · imported, recheck";
  const trip = route(b.profile);
  if (
    c.source !== trip.source ||
    Registration.issue(o.terms, c, trip.key, Registration.evidence(b, c))
  )
    return "Earlier comparison · recheck";
  return RESULT[c.result];
}
export function callSummary(b, c) {
  const call = inquiry(b, c);
  const matched = c ? Registration.evidence(b, c) : null;
  return call
    ? [
        R.STATUS[call.authority],
        R.PHONE[call.phone],
        R.CALLBACK[call.callback],
        matched === null
          ? null
          : matched
            ? "Carrier paperwork matched the listed number"
            : "Carrier number differed from the paperwork",
      ]
        .filter(Boolean)
        .join(" · ")
    : null;
}
// The file stores what was observed. An explicit resolution lives only
// in this tab and applies to the IDs reviewed for this offer and party.
// An imported file can neither assert nor transfer a resolution.
const resolved = new WeakMap();
function findings(c, call, role, numberMatched) {
  // Only structured responses set priority. A public name, note or field
  // containing "disputed" cannot change the order of these checks.
  const concerns = [];
  if (call?.callback === "denied")
    concerns.push({ rank: 0, detail: "The office you called disputed the offer or payee." });
  if (call?.authority === "restricted")
    concerns.push({
      rank: 1,
      detail: "You found inactive or restricted authority for this service.",
    });
  if (call?.phone === "different")
    concerns.push({ rank: 2, detail: "The offered phone differs from the independent listing." });
  if (
    (role === "carrier" && call?.authority === "broker_active") ||
    (role === "broker" && call?.authority === "carrier_active")
  )
    concerns.push({ rank: 3, detail: "The listed authority differs from the role on the offer." });
  if (numberMatched === false)
    concerns.push({
      rank: 4,
      detail: "The carrier’s written registration differs from the listing.",
    });
  if (c?.result === "discrepancy" && !concerns.length)
    concerns.push({
      rank: 4,
      detail: "Resolve the difference in the company record before committing.",
    });
  return concerns;
}
function permitFor(role, call, trip) {
  return (
    (role === "carrier" &&
      call?.authority === "carrier_active" &&
      ["washington", "interstate"].includes(trip.key)) ||
    (role === "broker" && call?.authority === "broker_active" && trip.key === "interstate")
  );
}
function complete(book, terms, c, call, role, trip, numberMatched) {
  return (
    c.result === "matched" &&
    !Registration.issue(terms, c, trip.key, numberMatched) &&
    c.source === trip.source &&
    (c.subject === "carrier" ? Boolean(terms.carrier) : Boolean(terms.identifier)) &&
    !imported.get(book)?.has(c.id) &&
    permitFor(role, call, trip) &&
    call?.phone === "same" &&
    call.callback === "confirmed"
  );
}
function issuesFor(book, offer, subject) {
  const open = new Map(),
    terms = offer.terms,
    role = subject === "carrier" ? "carrier" : terms.role,
    trip = route(book.profile),
    decisions = resolved.get(book);
  const calls = new Map((book.worksheets?.calls ?? []).map((r) => [r.checkId, r.inquiry]));
  for (const c of book.checks) {
    if (c.offerId !== offer.id || c.subject !== subject) continue;
    const call = calls.get(c.id);
    const numberMatched = Registration.evidence(book, c);
    const details = findings(c, call, role, numberMatched);
    if (details.length) open.set(c.id, details);
    else if (decisions?.has(c.id) && complete(book, terms, c, call, role, trip, numberMatched))
      for (const id of decisions.get(c.id)) open.delete(id);
  }
  const ids = [...open.keys()];
  const name = subject === "carrier" ? terms.carrier : terms.vendor;
  const alerts = [...open.entries()]
    .reverse()
    .flatMap(([checkId, details]) =>
      details.map(({ rank, detail }) => ({
        rank,
        detail,
        name,
        subject,
        checkId,
        offerId: offer.id,
        imported: !!imported.get(book)?.has(checkId),
        summary: `${name} · ${detail}`,
      })),
    )
    .sort((x, y) => x.rank - y.rank);
  return {
    ids,
    alerts,
    concerns: [...new Set(alerts.map((a) => a.detail))],
    imported: ids.some((id) => imported.get(book)?.has(id)),
  };
}
export function addCheck(book, c, call, resolve, carrierPaper = null) {
  const offer = byId(book.offers, c.offerId);
  requireThat(offer, "Check the current offer.");
  const terms = offer.terms,
    role = c.subject === "carrier" ? "carrier" : terms.role;
  const trip = route(book.profile);
  const comparison = Registration.compare(terms, c, trip.key, carrierPaper);
  // A conflict is still worth recording when the identity is incomplete.
  // Do not turn an attempt at closure into a successful save.
  if (c.result === "matched" && comparison.issue) {
    if (!resolve && findings(c, call, role, comparison.carrierNumberMatched).length)
      c.result = "discrepancy";
    else
      throw new Error(
        (resolve ? "To close earlier concerns, check both sources. " : "") +
          comparison.issue +
          " Choose “Couldn’t confirm” to keep an incomplete check or “Details differ” for a discrepancy.",
      );
  }
  if (comparison.carrierNumberMatched === false) c.result = "discrepancy";
  if (resolve) {
    const ids = issuesFor(book, offer, c.subject).ids;
    requireThat(
      ids.length && complete(book, terms, c, call, role, trip, comparison.carrierNumberMatched),
      "To close earlier concerns, match the offer and official record, authority and both phones. Confirm the offer and payee with the listed office. You can record an incomplete check by leaving the last box clear.",
    );
    const decisions = new Map(resolved.get(book) ?? []);
    decisions.set(c.id, ids);
    resolved.set(book, decisions);
  }
  Registration.keep(book, c, comparison);
  book.checks.push(c);
  R.use(book).calls.push({ checkId: c.id, inquiry: call });
}

export const hasResolvedCheck = (book) => book.checks.some((c) => resolved.get(book)?.has(c.id));
function priorAlerts(book, offer) {
  const found = [],
    seen = new Set([offer.id]);
  for (
    let old = byId(book.offers, offer.baselineId);
    old && !seen.has(old.id);
    old = byId(book.offers, old.baselineId)
  ) {
    seen.add(old.id);
    for (const side of reviewsCarrier(book, old) ? ["company", "carrier"] : ["company"]) {
      for (const alert of issuesFor(book, old, side).alerts)
        found.push({ ...alert, summary: `Earlier offer · ${alert.summary}` });
    }
  }
  return found;
}

export function authority(book, o, subject, now = new Date()) {
  const check = book.checks.findLast((c) => c.offerId === o.id && c.subject === subject);
  const age = check ? +now - Date.parse(check.occurredAt) : -1;
  const name = subject === "carrier" ? o.terms.carrier : o.terms.vendor;
  const role = subject === "carrier" ? "carrier" : o.terms.role;
  const trip = route(book.profile);
  const call = inquiry(book, check);
  const { concerns, imported: past, alerts } = issuesFor(book, o, subject);
  const fromFile = Boolean(check && imported.get(book)?.has(check.id));
  const registrationIssue =
    check?.result === "matched"
      ? Registration.issue(o.terms, check, trip.key, Registration.evidence(book, check))
      : null;
  const current = Boolean(
    check &&
      trip.key !== "unknown" &&
      check.source === trip.source &&
      check.result === "matched" &&
      !fromFile &&
      age >= 0 &&
      age <= 30 * 86400000 &&
      !registrationIssue &&
      concerns.length === 0,
  );
  const gaps = [];
  if (registrationIssue) gaps.push(registrationIssue);
  if (!current)
    gaps.push(
      fromFile || past ? "Recheck the imported record with the official source." : `${trip.title}.`,
    );
  const permit = permitFor(role, call, trip);
  if (!permit && call?.authority !== "restricted")
    gaps.push(
      trip.key === "washington"
        ? "Ask UTC about the household goods permit for this service."
        : "Confirm current authority for this role and route.",
    );
  if (!call || call.phone === "unknown")
    gaps.push("Compare the phone against an independent listing.");
  if (!call || call.callback === "unanswered")
    gaps.push("Call the independently listed office to confirm the offer, crew and payee.");
  const label = concerns.length
    ? fromFile || past
      ? "Check the discrepancy · Recheck imported notes"
      : "Check the discrepancy"
    : !check
      ? "Not checked"
      : fromFile
        ? "Imported · recheck"
        : check.result === "unresolved"
          ? "You couldn’t confirm"
          : !current
            ? "Check again"
            : gaps.length
              ? "Details matched · checks remain"
              : "You recorded a match";
  return { check, current, label, fromFile, name, call, concerns, gaps, alerts, registrationIssue };
}

export function handoff(book, o = chosen(book), now = new Date()) {
  if (!o)
    return {
      concerns: [],
      gaps: withMover(book)
        ? ["Confirm the legal name, registration, crew and payee before handoff."]
        : [],
    };
  const { alerts, gaps } = versionCheck(book, o, now);
  const ordered = [...alerts, ...priorAlerts(book, o)].sort((x, y) => x.rank - y.rank);
  const first = ordered[0];
  const result = { concerns: [...new Set(ordered.map((a) => a.summary))], gaps };
  if (first) result.alert = { ...first, contextId: o.id };
  return result;
}

// Review the exact version only. A comparison can identify any older
// discrepancies by the record number still visible in the offer list.
export function versionCheck(book, o, now = new Date()) {
  const t = o.terms;
  const parties = [authority(book, o, "company", now)];
  if (reviewsCarrier(book, o)) parties.push(authority(book, o, "carrier", now));
  const conflicts = X.companyConflicts(book, o, route(book.profile).key, same);
  const alerts = parties.flatMap((row) => row.alerts);
  if (conflicts.length) {
    const leadIds = X.related(book, o).map((l) => l.id);
    for (const detail of conflicts)
      alerts.push({ rank: 5, detail, summary: detail, name: t.vendor, offerId: o.id, leadIds });
  }
  alerts.sort((x, y) => x.rank - y.rank);
  const concerns = [...new Set(alerts.map((a) => a.summary))];
  const gaps = parties.flatMap((row) => row.gaps.map((v) => `${row.name} · ${v}`));
  if (!t.identifier) gaps.push("Request the company registration on the written offer.");
  if (t.role !== "carrier" && !t.carrier)
    gaps.push("Identify and check the company taking custody.");
  if (t.role === "carrier" && secondParty(t))
    gaps.push("Resolve why the paperwork names two different carriers.");
  if (t.role === "unknown") gaps.push("Clarify whether the company is a broker or a carrier.");
  return { parties, concerns, gaps, alerts };
}
export const secondParty = Registration.separate;
// Preserve an existing carrier check even when both printed names match.
export const reviewsCarrier = (book, o) =>
  secondParty(o.terms) ||
  Boolean(
    o.terms.carrier && book.checks.some((c) => c.offerId === o.id && c.subject === "carrier"),
  );
export function offerReview(book, o, now = new Date()) {
  const t = o.terms,
    flags = [],
    requests = [];
  const previous = byId(book.offers, o.baselineId);
  const scope = S.review(book, o);
  const changes = previous
    ? [...differences(previous.terms, t), ...scope.changes, ...M.changes(book, previous, o)]
    : [];
  function note(label, question) {
    flags.push(label);
    requests.push(question);
  }
  if (changes.length)
    requests.push(
      "Please explain the changes to " +
        changes.map((x) => x.name.toLowerCase()).join(", ") +
        " and send revised terms in writing.",
    );
  const company = authority(book, o, "company", now);
  const custody = handoff(book, o, now);
  flags.push(...custody.concerns);
  if (X.companyConflicts(book, o, route(book.profile).key, same).length)
    requests.push(
      "Please confirm the legal name, trading name, registration number, role and actual carrier in writing.",
    );
  if (!company.current && company.concerns.length === 0)
    note(
      company.check?.result === "discrepancy"
        ? "Resolve the difference in the company record before committing."
        : `${route(book.profile).title}.`,
      "Please confirm the legal name, registration and phone of the company on this offer.",
    );
  if (company.concerns.length)
    requests.push(
      "Please identify the office that issued this offer and confirm the legal payee in writing.",
    );
  if (company.current) flags.push(...company.gaps);
  else if (company.registrationIssue) flags.push(company.registrationIssue);
  if (!t.identifier)
    note(
      "The registration is missing from the offer.",
      "Please include the applicable permit or registration on the offer.",
    );
  if (t.role === "unknown")
    note("Clarify the company’s role.", "Are you acting as a broker or a carrier?");
  if (t.role !== "carrier" && !t.carrier)
    note(
      "The carrier isn’t named.",
      "Who will physically transport my goods? Please identify the carrier and provide its registration and phone.",
    );
  if (reviewsCarrier(book, o)) {
    if (t.role === "carrier" && secondParty(t))
      note(
        "Two carrier names appear here.",
        "Why is another company listed as the carrier, and who takes custody?",
      );
    const carrier = authority(book, o, "carrier", now);
    if (carrier.current) flags.push(...carrier.gaps.map((text) => `${carrier.name} · ${text}`));
    if (carrier.registrationIssue) flags.push(carrier.registrationIssue);
    if (!carrier.current)
      note(
        `Check ${t.carrier} separately.`,
        "Please confirm the legal name, registration and phone of the actual carrier.",
      );
    requests.push("Please notify me in writing before changing carriers.");
  }
  if (t.blankFields)
    note(
      "Review blank fields before signing.",
      "Please send a complete document and explain any blanks.",
    );
  if (t.cashOnly)
    note(
      "Confirm the cash-only request independently.",
      "What payment methods do you accept? How will I get a receipt?",
    );
  if (!t.written || !t.surveyed || !t.total)
    note(
      "Confirm the inventory, services and total in writing.",
      "Please send a written estimate based on a survey. Include the inventory and any stairs, carry, shuttle or packing fees.",
    );
  if (["hourly", "nonbinding", "unknown"].includes(t.quoteType))
    note(
      "The price can change.",
      "What determines the final charge? How will we document and agree to any increase before the work?",
    );
  if (!t.deposit)
    note(
      "The deposit isn’t stated.",
      "Is there a deposit? If so, how much, when and on what refund terms?",
    );
  else if (t.deposit.amountCents > 0)
    note(
      `Check how the ${priceText(t.deposit)} deposit is credited.`,
      "When does the deposit become nonrefundable? How will it be credited?",
    );
  if (t.total && t.deposit && t.deposit.amountCents > t.total.amountCents)
    note("The deposit exceeds the stated total.", "Why is the deposit larger than the total?");
  if (!t.cancellationOn)
    note(
      "Confirm the cancellation deadline.",
      "What are the deadlines and fees for changes or cancellation?",
    );
  if (t.valuation !== "full_value")
    note(
      "Review loss and damage protection.",
      "Please confirm the valuation options, limits, exclusions and claims process.",
    );
  if (!t.delivery || !t.pickup)
    note(
      "Confirm both service windows.",
      "What are the earliest and latest dates for pickup and delivery?",
    );
  flags.push(...scope.findings);
  requests.push(...scope.questions);
  if (!requests.length)
    requests.push("Please reconfirm the attached terms and the actual carrier.");
  return {
    scope,
    changes,
    alert: custody.alert,
    flags,
    questions: `Hello,\n\nCould you confirm the following in writing before I commit?\n\n${requests.map((q) => `• ${q}`).join("\n")}\n\nThank you.`,
  };
}

export function chain(book, id) {
  return Receipts.trail(book.offers, id).included;
}
export function receipts(book, id = book.selected) {
  return Receipts.summary(book, id);
}

export function balance(book, id = book.selected) {
  const links = chain(book, id);
  const reference = byId(book.offers, id)?.terms.total?.amountCents ?? null;
  let paid = 0,
    linked = 0,
    extras = 0,
    expenses = 0,
    otherCount = 0;
  for (const row of book.entries) {
    const cents = row.amount.amountCents;
    if (row.kind === "extra_requested") extras += cents;
    else if (row.kind === "expense") expenses += cents;
    else {
      const signed = row.kind === "payment" ? cents : -cents;
      paid += signed;
      if (links.has(row.offerId)) linked += signed;
      else otherCount++;
    }
  }
  return {
    reference,
    paid,
    linked,
    extras,
    expenses,
    otherCount,
    difference: reference === null ? null : reference - linked,
  };
}

export const observation = (row) => (row?.count ? X.summary(row.count) : STATUS[row?.status]);

/** Conditions are chronological by entry, independent of editable event times.
 * A partial loading report has the legacy status "unchecked" but must never
 * replace a delivery report. Only a correction with the same loss can keep an
 * existing remedy and evidence attached to the current issue. */
export function cargo(book) {
  const groups = new Map(),
    personalHistory = Apart.histories(book),
    amounts = X.quantities(book);
  const counts = new Map((book.planning?.counts ?? []).map((c) => [c.conditionId, c]));
  for (const n of book.conditions) {
    if (!groups.has(n.subjectId)) groups.set(n.subjectId, []);
    const count = counts.get(n.id);
    groups.get(n.subjectId).push(count ? { ...n, count } : n);
  }
  const lines = book.items
    .filter((i) => i.disposition === "move")
    .map((item) => {
      const notes = groups.get(item.id) ?? [],
        quantity = amounts.get(item.id) ?? 1;
      let pickup = null,
        delivery = null,
        first = null;
      for (const row of notes) {
        if (row.count?.point === "pickup" || ["loaded", "withheld"].includes(row.status))
          pickup = row;
        else {
          if (
            delivery?.status !== row.status ||
            delivery?.count?.tally.missing !== row.count?.tally.missing ||
            delivery?.count?.tally.damaged !== row.count?.tally.damaged
          )
            first = row;
          delivery = row;
        }
      }
      const status = delivery?.status ?? "unchecked";
      const issue = ["missing", "damaged"].includes(status) ? first : null;
      const loadedUnits = pickup?.count?.tally.present ?? Number(pickup?.status === "loaded");
      const arrived =
        delivery?.count?.tally.present ?? Number(["received", "damaged"].includes(status));
      const missing = delivery?.count?.tally.missing ?? Number(status === "missing");
      const damaged = delivery?.count?.tally.damaged ?? Number(status === "damaged");
      return {
        item,
        quantity,
        notes,
        pickup,
        delivery,
        status,
        issue,
        ...Apart.state(
          personalHistory.get(item.id),
          pickup,
          delivery,
          quantity,
          arrived === quantity,
        ),
        loadedUnits,
        arrived,
        missing,
        damaged,
        loaded: loadedUnits === quantity,
        received: arrived === quantity,
        partial: arrived > 0 && arrived < quantity,
        partialPickup: loadedUnits > 0 && loadedUnits < quantity,
      };
    });
  const expected = lines.filter((l) => !l.withheld);
  const count = (key) => expected.reduce((n, l) => n + l[key], 0);
  const total = count("quantity"),
    received = count("arrived"),
    missing = count("missing");
  return {
    lines,
    total,
    loaded: count("loadedUnits"),
    received,
    missing,
    damaged: count("damaged"),
    unchecked: total - received - missing,
    held: lines.reduce((n, l) => n + (l.withheld ? l.quantity : 0), 0),
    personal: lines.reduce((n, l) => n + (l.personal ? l.quantity : 0), 0),
    separateConflicts: lines.filter((l) => l.separateConflict).length,
    partial: lines.reduce((n, l) => n + (l.partial ? l.arrived : 0), 0),
    partialPickup: lines.some((l) => l.partialPickup),
  };
}

// All household searches use the same printed tags as the original list.
// The new room is a second visible label for received pieces only.
// Index once on an edit, then reuse it for each key in the local screen.
export function homeIndex(book) {
  const histories = new Map();
  for (const row of book.worksheets?.placements ?? []) {
    if (!histories.has(row.itemId)) histories.set(row.itemId, []);
    histories.get(row.itemId).push(row);
  }
  const settled = [],
    care = [],
    waiting = [],
    load = cargo(book);
  const keys = new Map();
  const stickers = new Map();
  for (const entry of book.planning?.stickers ?? []) {
    for (const code of entry.codes) {
      stickers.set(code, stickers.has(code) ? null : entry.subjectId);
    }
  }
  for (const line of load.lines) {
    const item = line.item;
    const history = line.atHome ? (histories.get(item.id) ?? []) : [];
    const latest = history.at(-1);
    const room = latest?.room ?? item.room;
    keys.set(item.id, {
      type: item.type,
      number: item.number,
      label: TagSearch.fold(item.label),
      room: TagSearch.fold(room === item.room ? room : `${item.room} ${room}`),
    });
    const detail = { item, line, room, latest, history };
    if (line.atHome) {
      histories.delete(item.id);
      settled.push(detail);
      if (latest?.careOn) care.push(detail);
    } else {
      const unchecked = line.withheld ? 0 : line.quantity - line.arrived - line.missing;
      waiting.push({ item, line, unchecked });
    }
  }
  // Show the things a person can still count first, then reports and
  // pieces kept separately. The original list order breaks ties.
  const priority = (row) => (row.unchecked ? 0 : row.line.withheld ? 2 : 1);
  waiting.sort((a, b) => priority(a) - priority(b));
  const hidden = [...histories.keys()].map((id) => byId(book.items, id)).filter(Boolean);
  care.sort(
    (a, b) => a.latest.careOn.localeCompare(b.latest.careOn) || a.item.number - b.item.number,
  );
  const common = {
    settled,
    care,
    hidden,
    unchecked: load.unchecked,
    missing: load.missing,
    kept: load.held,
    personal: load.personal,
    separateConflicts: load.separateConflicts,
    partial: load.partial,
    hasStickers: stickers.size > 0,
    canCheck: book.stage === "delivery" || book.stage === "closed",
    total: load.lines.length,
  };
  return (text = "", sticker = false, offLoad = false) => {
    const q = TagSearch.query(text);
    let message = null,
      target = null;
    if (sticker) {
      if (!text.trim()) message = "Enter the mover’s sticker, including any leading zeros.";
      else {
        try {
          const code = X.code(text);
          target = stickers.get(code);
          if (!target)
            message = stickers.has(code)
              ? "Several assignments use this sticker. Check the original list."
              : "No exact sticker match. Check the prefix and zeros.";
        } catch {
          message = "Check the short number printed on the mover’s sticker.";
        }
      }
    } else if (q.invalid) message = "Check the tag number or shorten your search.";
    const include = ({ item, line }) =>
      !message &&
      (!offLoad || line.reviewSeparate) &&
      (sticker ? item.id === target : TagSearch.matches(keys.get(item.id), q));
    const rooms = new Map();
    let boxes = 0,
      pieces = 0;
    for (const detail of settled) {
      if (!include(detail)) continue;
      const key = detail.room.trim().toLowerCase();
      if (!rooms.has(key)) rooms.set(key, { room: detail.room, items: [] });
      rooms.get(key).items.push(detail);
      if (detail.item.type === "box") boxes++;
      else pieces += detail.line.quantity;
    }
    const pending = waiting.filter(include);
    const remaining = { box: 0, item: 0 },
      absent = { box: 0, item: 0 },
      keptAside = { box: 0, item: 0 };
    for (const { item, line, unchecked } of pending) {
      remaining[item.type] += unchecked;
      absent[item.type] += line.missing;
      if (line.withheld) keptAside[item.type] += line.quantity;
    }
    return {
      ...common,
      message:
        message ??
        (offLoad && !pending.length && !rooms.size
          ? "No matching off-load lines. Clear the search and filters to see everything."
          : null),
      found: pieces + boxes,
      boxes,
      pieces,
      pending,
      remaining,
      absent,
      keptAside,
      groups: [...rooms.values()].sort((a, b) => a.room.localeCompare(b.room)),
    };
  };
}
export function home(book, query = "") {
  return homeIndex(book)(query);
}

export function issues(book) {
  const list = [];
  const pending = Release.pending(book);
  const updates = new Map(
    [...book.updates, ...(book.deliveryReports?.outcomes ?? [])].map((u) => [u.entryId, u]),
  );
  function add(source, title, kind, line = null) {
    const update = updates.get(source.id);
    list.push({
      id: source.id,
      source,
      ...(kind === "release" ? { revision: Release.revision(book, source.id) } : {}),
      title,
      kind,
      line,
      update,
      state: update?.state ?? "open",
      offer: byId(book.offers, source.offerId),
    });
  }
  for (const row of book.deliveryReports?.reports ?? [])
    add(row, Release.current(book, row, updates.get(row.id)?.state ?? "open").title, "release");
  for (const row of book.entries)
    if (row.kind === "extra_requested") add(row, `${priceText(row.amount)} requested`, "extra");
  for (const line of cargo(book).lines)
    if (line.issue)
      add(line.issue, `${tag(line.item)} · ${observation(line.delivery)}`, line.status, line);
  return list.sort(
    (a, b) =>
      (a.state === "resolved") - (b.state === "resolved") ||
      (b.id === pending?.id) - (a.id === pending?.id) ||
      b.source.occurredAt.localeCompare(a.source.occurredAt),
  );
}

export function linkedPayments(book, offer) {
  if (!offer) return [];
  const linked = chain(book, offer.id);
  return book.entries.filter(
    (e) => linked.has(e.offerId) && ["payment", "refund"].includes(e.kind),
  );
}

export function draft(
  book,
  issue,
  { includeNotes = false, includePayments = false, includeLoss = false, ...other } = {},
) {
  // An old form cannot draft a lost piece that has since arrived or pull an
  // outdated payee or note into a letter for a different revision.
  const active = issues(book).find((i) => i.id === issue?.id && i.state !== "resolved");
  requireThat(
    active,
    "This issue has been resolved, removed or superseded. Review the current report.",
  );
  const { source, title, offer, line, update } = active;
  if (line) Apart.requireOrdinary(line);
  const release = active.kind === "release";
  if (release) Release.requireCurrent(book, active.id, issue.revision);
  const parts = [
    book.demo ? "EXAMPLE ONLY · Fictional records" : null,
    `Draft for review · ${release ? "Delivery status request" : title}`,
    "Hello,",
    "I’m writing about my move.",
  ].filter(Boolean);
  const gaps = [];
  if (offer) {
    parts.push(
      `My record of the offer — ${offerLabel(offer)}. Recorded ${instant(offer.occurredAt)}.`,
    );
    if (release) parts.push(`Role on the offer · ${ROLE[offer.terms.role]}.`);
    if (offer.terms.carrier) parts.push(`Named carrier — ${offer.terms.carrier}.`);
    if (offer.terms.identifier)
      parts.push(`Registration on the offer — ${offer.terms.identifier}.`);
    if (offer.terms.pickup) parts.push(`Pickup window · ${span(offer.terms.pickup)}.`);
    if (offer.terms.delivery) parts.push(`Delivery window · ${span(offer.terms.delivery)}.`);
  } else gaps.push("Identify the company and attach the relevant terms.");
  if (release) {
    const request = Release.draft(book, active, { includeNotes, ...other }, instant);
    parts.push(...request.lines);
    gaps.push(...request.gaps);
  } else if (line) {
    parts.push(`${tag(line.item)} — ${line.item.label}.`);
    function observed(label, row) {
      const detail = includeNotes && row.detail ? ` — ${row.detail}` : "";
      parts.push(`${label} · ${instant(row.occurredAt)} · ${observation(row)}${detail}`);
    }
    if (line.restored) {
      parts.push(
        "Pickup · I put this line back on my shipment list. I have no confirmed loading record here.",
      );
      gaps.push("Find pickup evidence for this piece.");
    } else if (line.pickup) observed("Pickup", line.pickup);
    else gaps.push("Find pickup evidence for this piece.");
    observed("First reported", source);
    if (line.delivery.id !== source.id) observed("Latest report", line.delivery);
    if (line.quantity > 1) {
      if (line.missing)
        parts.push(
          `Please trace the ${line.missing} missing piece${line.missing === 1 ? "" : "s"} and confirm the delivery arrangements.`,
        );
      if (line.damaged)
        parts.push(
          `Please confirm how you will handle the damage to ${line.damaged} received piece${line.damaged === 1 ? "" : "s"}.`,
        );
      if (line.partialPickup)
        gaps.push("Recheck the partial pickup against the original inventory and receipts.");
      if (line.quantity !== line.arrived + line.missing)
        gaps.push("Check the remaining pieces. Unchecked pieces are not reported as missing.");
    } else
      parts.push(
        line.status === "missing"
          ? "Please trace this piece and confirm when it can be delivered."
          : "Please confirm how you will handle the reported damage.",
      );
    if (includeLoss) {
      const values = M.lossRows(M.loss(book, active.id));
      if (values.length)
        parts.push(
          (line.quantity > 1
            ? "Combined values for this report\n"
            : "My records for this piece\n") +
            values.map(([label, price]) => `${label} · ${price}`).join("\n"),
        );
    }
    if (!update?.amount)
      gaps.push(
        "Confirm the remedy and value. Check whether receipts or a repair estimate are required.",
      );
    gaps.push(
      "Attach the relevant inventory, pickup and delivery records and any photos. No photos are embedded here.",
    );
  } else {
    parts.push(
      `On ${instant(source.occurredAt)}, I was asked for an additional ${priceText(source.amount)}.`,
    );
    if (includeNotes) parts.push(`My note — ${source.reason}`);
    const measure = M.comparison(book, source);
    parts.push(...measure.text);
    if (measure.note && offer) gaps.push(measure.note);
    if (measure.gap) gaps.push(measure.gap);
    parts.push(
      "Please send a written breakdown of this request, including the work, rates, quantities, timing, approval and the provision you rely on. Please show the original amount, all credits and the revised total. This request for information does not authorize new charges.",
    );
    gaps.push(
      "Check the request, original estimate, agreed changes and receipts against your records.",
    );
  }
  const payments = linkedPayments(book, offer);
  if (includePayments && payments.length) {
    parts.push(
      "My records of payments and refunds linked to these terms\n" +
        payments
          .map((row) => `${instant(row.occurredAt)} · ${CASH[row.kind]} · ${priceText(row.amount)}`)
          .join("\n"),
    );
    parts.push(
      `Net paid on these terms · ${dollars(balance(book, offer.id).linked)}. Please reconcile this with your receipts.`,
    );
  }
  if (!line && !release && !payments.length)
    gaps.push(
      "No payment or refund is linked here. Find any receipts and confirm the amount already paid.",
    );
  if (update?.remedy) parts.push(`Requested outcome — ${update.remedy}`);
  if (update?.amount) parts.push(`Amount I’m requesting — ${priceText(update.amount)}.`);
  parts.push("Please acknowledge receipt and confirm next steps in writing. Thank you.");
  return { text: parts.join("\n\n"), gaps };
}

export function reservations(book) {
  const older = new Set(book.bookings.map((b) => b.supersedesId));
  return book.bookings.filter((b) => !older.has(b.id));
}
export function dates(book) {
  const terms = chosen(book)?.terms;
  const pickup = book.profile.pickupOn || terms?.pickup?.earliestOn || null;
  const delivery = book.profile.deliveryOn || terms?.delivery?.earliestOn || null;
  return { pickup, delivery };
}

function exactDay(b, kind) {
  const day = b.profile[`${kind}On`],
    offer = chosen(b)?.terms[kind];
  if (day) return day;
  return offer?.flexibility === "exact" && offer.earliestOn === offer.latestOn
    ? offer.earliestOn
    : null;
}
export function dateRequest(b, text) {
  const prior = { pickup: exactDay(b, "pickup"), delivery: exactDay(b, "delivery") };
  return DateText.read(text, prior, { check: textValue, valid: validDay, shift: shiftDay });
}
// The day-only API never guesses a year or chooses a week.
export function proposeDates(b, text) {
  const found = {};
  for (const request of dateRequest(b, text)) {
    if (request.requested || request.inferred)
      throw new Error("Confirm the calendar date and year first.");
    found[request.kind] = request.choices[0];
  }
  if (found.delivery && found.pickup && found.pickup > found.delivery)
    throw new Error("Check the order of the proposed dates.");
  return found;
}
// A read-only view of planning dates. No need to duplicate the whole
// inventory or change a single reminder for each nearby weekday.
export function dayImpact(b, profile) {
  const copy = { ...b, profile: { ...profile } };
  if (!withMover(copy)) copy.selected = null;
  const after = dates(copy);
  const issues = dateConflicts(copy);
  const invalid = issues.some((issue) => issue.id === "order");
  const previous = new Set(dateConflicts(b).map((r) => r.id));
  const messages = issues.map((r) => r.message);
  return {
    invalid,
    after,
    messages,
    added: issues.filter((r) => !previous.has(r.id)).map((r) => r.message),
    continuing: issues.filter((r) => previous.has(r.id)).map((r) => r.message),
  };
}
export function choiceImpact(b, selection, choice, draft = b.profile) {
  if (
    !["pickup", "delivery"].includes(selection.kind) ||
    !validDay(choice) ||
    !selection.choices.includes(choice)
  )
    throw new Error("Read the date request again.");
  const profile = { ...draft, [`${selection.kind}On`]: choice };
  return dayImpact(b, profile);
}
function applyProfile(b, next) {
  validateProfile(next);
  S.replanAccess(b, next);
  b.profile = { ...next };
  if (!withMover(b)) b.selected = null;
}
// Clearing an endpoint restores the selected offer's window. Compare
// against its last possible delivery day before saving either change.
function checkDayOrder(changes, impact) {
  if (changes.length && impact.invalid)
    throw new Error(
      "Delivery ends before pickup. Check both dates, including the selected offer’s window.",
    );
}
export function changeProfile(b, next, allowErase = false) {
  validateProfile(next);
  checkDayOrder(T.changes(b, next), dayImpact(b, next));
  T.saveDates(b, next, allowErase, make);
  applyProfile(b, next);
}
export function previewProfile(book, next) {
  const changes = T.changes(book, next);
  validateProfile(next);
  const impact = dayImpact(book, next);
  checkDayOrder(changes, impact);
  const { after, messages, added, continuing } = impact;
  const reply = [];
  if (changes.length) {
    reply.push(
      "Hello, please keep my current arrangements in place. I’m checking a proposed change.",
    );
    for (const change of changes) {
      const old = exactDay(book, change.kind);
      const newDay = after[change.kind];
      const action = old ? ` from ${dayName(old)}` : "";
      if (change.to)
        reply.push(
          `• Can we keep the original plan instead of changing ${change.kind}${action} to ${dayName(newDay)}?`,
        );
      else
        reply.push(`• Please reconfirm the ${change.kind} window before I change my arrangements.`);
    }
    if (messages.length)
      reply.push(
        "I need to check existing reservations. What alternatives are available if the proposed dates do not work?",
      );
    reply.push(
      "What are the arrival windows, charges and effects on the rest of the move? Please wait for my written confirmation before changing my booking.",
    );
  }
  return { changes, messages, added, continuing, after, reply: reply.join("\n\n") };
}

export function conflicts(book, showDetails = true) {
  return dateConflicts(book, showDetails).map((r) => r.message);
}
function dateConflicts(book, showDetails = true) {
  const warnings = [],
    current = chosen(book)?.terms;
  const note = (id, message) => warnings.push({ id, message });
  const { pickup, delivery } = dates(book);
  const deliveryEnd = book.profile.deliveryOn || current?.delivery?.latestOn || delivery;
  if (pickup && deliveryEnd && pickup > deliveryEnd)
    note("order", "Delivery comes before pickup. Check the dates and your offer.");
  else if (pickup && delivery && pickup > delivery)
    note(
      "overlap",
      "The delivery window opens before pickup. Confirm the actual days with the carrier.",
    );
  for (const [key, side, day] of [
    ["pickup", "origin", pickup],
    ["delivery", "destination", delivery],
  ]) {
    const w = current?.[key];
    const changed = w && day && (day < w.earliestOn || day > w.latestOn);
    if (changed)
      note(`offer-${key}`, `Your ${key} date falls outside the offer’s window of ${span(w)}.`);
    for (const b of reservations(book)) {
      if (!b.kind.endsWith(`_${side}`)) continue;
      if (
        (day && (day < b.startOn || day > b.endOn)) ||
        (w && (b.startOn > w.earliestOn || b.endOn < w.latestOn))
      ) {
        note(
          `access-${b.id}`,
          `${showDetails ? b.label : BOOK[b.kind]} covers ${when(b.startOn, b.endOn)}. Confirm access for ${key}${changed ? ` on ${when(day)}. The offer says ${span(w)}` : w ? ` throughout ${span(w)}` : ` on ${when(day)}`}.`,
        );
      }
    }
  }
  for (const r of T.current(book)) {
    const t = r.terms;
    for (const issue of T.issues(t, { pickup, delivery: deliveryEnd }))
      note(`rental-${r.id}-${issue}`, `${showDetails ? t.vendor : R.RENTAL[t.kind]} · ${issue}`);
  }
  return warnings;
}

export function daysOpen(book) {
  const window = chosen(book)?.terms;
  return (
    ["pickup", "delivery"].some((k) => {
      const when = window?.[k];
      return (
        !book.profile[`${k}On`] &&
        (when?.flexibility !== "exact" || when.earliestOn !== when.latestOn)
      );
    }) || conflicts(book).length > 0
  );
}
function streetFacts(book, side) {
  const from = side === "from";
  const kind = from ? "pickup" : "delivery";
  const occupied = from ? "parking_origin" : "parking_destination";
  const parking = reservations(book).filter((x) => x.kind === occupied);
  const boxes = T.current(book).filter((x) => x.terms.kind === "container");
  const offered = chosen(book)?.terms[kind];
  const start = book.profile[`${kind}On`];
  const list = [start, offered?.earliestOn, ...parking.map((x) => x.startOn)];
  if (from) list.push(...boxes.map((x) => x.terms.startWindow?.earliestOn));
  const day = list.filter(Boolean).sort()[0] ?? null;
  const container = book.profile.method === "container" || boxes.length > 0;
  return { day, container, parking, offered, start, boxes: from ? boxes : [] };
}
function streetVersion(book, side) {
  const p = book.profile;
  return JSON.stringify([
    p[`${side}City`].trim().toLowerCase(),
    p[`${side}State`],
    p.method,
    book.selected,
    streetFacts(book, side),
  ]);
}
export function streetStops(book) {
  if (!book) return [];
  return ["from", "to"]
    .filter((side) => isSeattle(book.profile, side))
    .map((side) => {
      const { day, container } = streetFacts(book, side);
      return { stop: side === "from" ? "pickup" : "delivery", day, container };
    });
}
// A date the resident supplies for one home takes priority over an
// early planning suggestion. Never copy a truck date into a utility record.
export function startUtilityNow(task, today) {
  const suggested = task.key === "services-old" || task.key === "services-new";
  return suggested && !task.done && task.day && task.day < today
    ? Services.words.startNow[0]
    : null;
}
export function utilityHome(kind) {
  return kind === "services_old" ? "old" : kind === "services_new" ? "new" : null;
}
export const utilityTitle = (home) =>
  home === "old" ? "Confirm final bills at the old home" : "Confirm service at the new home";

export function utilityStop(book, home) {
  requireThat(home === "old" || home === "new");
  const kind = `services_${home}`;
  const last = book && reservations(book).find((r) => r.kind === kind);
  const truck = book ? dates(book)[home === "old" ? "pickup" : "delivery"] : null;
  const date = last?.startOn ?? null;
  return {
    home,
    kind,
    date,
    truck,
    reminder: shiftDay(date ?? truck, -14),
    bookingID: last?.id ?? null,
  };
}

function utilityKeys(book, home) {
  const active = utilityStop(book, home);
  return new Set([
    `services-${home}`,
    ...(active.bookingID ? [`booking-${active.bookingID}`] : []),
  ]);
}
export function reopenUtilities(book) {
  const keys = new Set([...utilityKeys(book, "old"), ...utilityKeys(book, "new")]);
  book.done = book.done.filter((k) => !keys.has(k));
}
function utilityVersion(book, home) {
  const side = home === "old" ? "from" : "to";
  const trip = home === "old" ? "pickup" : "delivery";
  return JSON.stringify([
    book.profile[`${side}City`].trim().toLowerCase(),
    book.profile[`${side}State`],
    book.profile[`${trip}On`],
    chosen(book)?.terms[trip],
    book.bookings.filter((r) => utilityHome(r.kind) === home).map((r) => r.id),
    utilityStop(book, home),
  ]);
}

export function reviewUtilityDay(book, home, day) {
  requireThat(book && validDay(day), "Choose a real calendar day between 1900 and 2199.");
  const stop = utilityStop(book, home);
  requireThat(day !== stop.date, "This date is already on the timeline.");
  return { stop, day, source: book, version: utilityVersion(book, home) };
}
export function addUtilityDay(next, review, current) {
  const { stop, day, source, version } = review;
  requireThat(
    source === current &&
      version === utilityVersion(next, stop.home) &&
      JSON.stringify(utilityStop(next, stop.home)) === JSON.stringify(stop),
    "This plan changed. Review the latest date first.",
  );
  requireThat(validDay(day) && day !== stop.date, "Choose a different calendar day.");
  next.bookings.push(
    make({
      kind: stop.kind,
      label: BOOK[stop.kind],
      startOn: day,
      endOn: day,
      supersedesId: stop.bookingID,
    }),
  );
}

export function tasks(book) {
  const p = book.profile,
    routeInfo = route(p);
  const { pickup, delivery } = dates(book);
  // A follow-up belongs after the latest possible arrival. Earlier planning
  // checks still start from the first day. An explicit day replaces the window.
  const deliveredBy = book.profile.deliveryOn || chosen(book)?.terms.delivery?.latestOn || null;
  const list = [],
    done = new Set(book.done);
  function add(key, title, day, section = null, link = null, booking = null) {
    list.push({ key, title, day, section, link, booking, done: done.has(key) });
  }
  if (book.stage === "closed") {
    add("unpack", "Check fragile pieces as you unpack", shiftDay(deliveredBy, 2), "items");
    add(
      "warranties",
      "Keep appliance models, receipts and warranty dates",
      shiftDay(deliveredBy, 7),
    );
  } else {
    if (withMover(book)) {
      const suffix = book.selected || "shortlist";
      add(`check-${suffix}`, routeInfo.title, shiftDay(pickup, -28), "movers", routeInfo.search);
      add(
        "compare",
        "Compare written bids for the same belongings",
        shiftDay(pickup, -21),
        "movers",
      );
      add(
        `agreement-${suffix}`,
        "Read the final agreement against the estimate",
        shiftDay(pickup, -14),
        "movers",
      );
      const cancel = chosen(book)?.terms.cancellationOn;
      if (cancel)
        add(`cancel-${suffix}`, "Review cancellation terms before the deadline", cancel, "movers");
    } else
      add("transport", "Line up transport, equipment and help", shiftDay(pickup, -14), "transport");
    const local = isSeattle(p, "from") || isSeattle(p, "to");
    const a = book.choices;
    if (a) {
      const desk = withMover(book) ? "movers" : "transport";
      for (const key of O.taskKeys(a, p.method)) {
        switch (key) {
          case "plan-load":
            add(
              key,
              withMover(book)
                ? "Confirm loading and unloading with the crew in writing"
                : "Reserve loading and unloading help at both homes",
              shiftDay(pickup, -21),
              desk,
            );
            break;
          case "plan-pack":
            add(
              key,
              a.packing === "mover"
                ? "Confirm the packing day, materials and crew"
                : "Agree which pieces you pack and which the crew packs",
              shiftDay(pickup, -21),
              desk,
            );
            break;
          case "plan-days":
            if (daysOpen(book))
              add(key, "Set specific pickup and delivery days", shiftDay(pickup, -28));
            break;
          case "plan-place":
            add(key, "Confirm container space and permission at both homes", shiftDay(pickup, -28));
            break;
          case "plan-driver":
            add(key, "Confirm a driver who can handle the vehicle", shiftDay(pickup, -21), desk);
            break;
          case "plan-vehicle":
            add(key, "Check vehicle access and the largest item", shiftDay(pickup, -21), desk);
            break;
        }
      }
    }
    if (a?.packing !== "mover")
      add("supplies", "Gather boxes, labels and packing materials", shiftDay(pickup, -21), "items");
    add("access", "Reserve elevators and check building access", shiftDay(pickup, -15));
    if (local)
      add(
        "reuse",
        "Find drop-offs for things you’re leaving behind",
        shiftDay(pickup, -14),
        "items",
        "reuse",
      );
    add(
      "address",
      book.mail
        ? `Review mail and address changes · ${book.mail.length} of 3 reviewed`
        : "Review mail forwarding and update senders",
      shiftDay(pickup, -14),
    );
    if (done.has("utilities"))
      add("utilities", "Earlier joint utility reminder", shiftDay(pickup, -10));
    for (const { stop, day, container } of streetStops(book)) {
      const url = container ? "container" : "curb";
      if (container)
        add(
          `container-${stop}`,
          `Check Seattle Street Use for the container at ${stop}`,
          shiftDay(day, -21),
          null,
          url,
        );
      else
        add(`curb-${stop}`, `Check Seattle curb space at ${stop}`, shiftDay(day, -14), null, url);
      const note = container
        ? "Confirm any reserved space and notice before container placement"
        : "Check the 72-hour sign target if reserving an unpaid Seattle space";
      add(`post-${stop}`, `${note} · ${stop}`, shiftDay(day, Streets.noticeOffset(day)), null, url);
    }
    add(
      "essentials",
      "Keep keys, medicines, documents and first-night supplies with you",
      shiftDay(pickup, -1),
    );
    add("before", "Photograph condition before loading", shiftDay(pickup, -1), "truck");
    add(
      "pickup",
      withMover(book)
        ? "Match the crew and paperwork, then check each piece"
        : "Check what goes on the truck",
      pickup,
      "truck",
    );
    add("delivery", "Check arrivals and note any damage", delivery, "truck");
    add("receipts", "Reconcile receipts and payments", deliveredBy, "money");
  }
  for (const home of ["old", "new"]) {
    const stop = utilityStop(book, home);
    if (book.stage !== "closed" || stop.date)
      add(`services-${home}`, utilityTitle(home), stop.reminder);
  }
  for (const b of reservations(book)) add(`booking-${b.id}`, b.label, b.startOn, null, null, b);
  return list.sort(
    (a, b) => Number(a.done) - Number(b.done) || (a.day || "z").localeCompare(b.day || "z"),
  );
}

// The timeline and export use the same currently selected windows.
// Recording a single day overrides only the matching end of an offer.
function tasksWithWindows(book) {
  const terms = chosen(book)?.terms;
  function windowFor(kind) {
    return book.profile[`${kind}On`] ? null : terms?.[kind];
  }
  const rows = tasks(book).map((t) => {
    const last =
      t.booking?.endOn ??
      (["pickup", "delivery"].includes(t.key) ? windowFor(t.key)?.latestOn : null);
    return last && last !== t.day ? { ...t, last } : t;
  });
  return { pickup: windowFor("pickup"), rows };
}

// A view, never serialized. Keep contact-log and equipment dates as links.
// They have their own revision history, and no portable check-off event.
export function agenda(book, today = dayLocal()) {
  const plan = dates(book);
  const { pickup, rows } = tasksWithWindows(book);
  const planning = book.stage === "planning";
  const linked = planning
    ? [
        ...X.schedule(book).map(({ key, day, safeTitle, lead }) => ({
          key: `lead-${key}-${lead.id}`,
          day,
          safeTitle,
          title: `${safeTitle} · ${lead.profile.name}`,
          section: "companies",
          ref: lead.id,
        })),
        ...T.current(book).flatMap((r) =>
          [r.terms.startWindow, r.terms.endWindow].flatMap((w, i) => {
            if (!w) return [];
            const safeTitle = T.serviceNames[r.terms.kind][i];
            return [
              {
                key: `reservation-${i === 0 ? "start" : "end"}-${r.id}`,
                day: w.earliestOn,
                last: w.latestOn,
                safeTitle,
                title: `${safeTitle} · ${r.terms.vendor}`,
                section: "transport",
                ref: r.id,
              },
            ];
          }),
        ),
      ]
    : [];
  // Stable merge keeps each original checklist row in the same relative
  // position in date order. No checkmark or revision depends on ranking.
  const combined = linked.length
    ? [...rows, ...linked].sort(
        (a, b) => Number(!!a.done) - Number(!!b.done) || (a.day || "z").localeCompare(b.day || "z"),
      )
    : rows;
  const result = Agenda.arrange(combined, {
    today,
    pickup: plan.pickup,
    last: pickup?.latestOn,
    exact: !pickup || (pickup.flexibility === "exact" && pickup.earliestOn === pickup.latestOn),
    planning,
    conflict: planning && conflicts(book).length > 0,
    chosen: !!book.selected,
  });
  if (!result.active) result.dated = rows.filter((t) => !t.done);
  return { ...result, total: rows.length };
}

function firstAction(schedule, today) {
  const due = schedule.near.find((t) => !["pickup", "delivery", "receipts"].includes(t.key));
  const cancel = schedule.cancellation;
  const focus = cancel && (!due || cancel.day <= due.day) ? cancel : due;
  if (focus) {
    const title = focus === cancel ? "Check the cancellation terms" : focus.title;
    const tip =
      focus === cancel
        ? "Confirm the cutoff and method in the agreement."
        : "Confirm the time and any changes directly.";
    return {
      title,
      detail: `${Agenda.timing(focus, today, when)}. ${tip}`,
      section: focus.section ?? "plan",
      task: focus.key,
      ref: focus.ref,
    };
  }
  const step = schedule.first[0];
  if (!step) return null;
  const rule = Agenda.preparation(step.key);
  return { title: step.title, detail: rule.tip, section: step.section ?? "plan", task: step.key };
}
export function priority(book, today = dayLocal(), now = new Date(), schedule = null) {
  const open = issues(book).filter((i) => i.state !== "resolved"),
    load = cargo(book),
    planned = dates(book);
  const flags = [];
  const pending = Release.pending(book);
  const request =
    book.stage === "planning" && !pending
      ? open.find((i) => i.kind === "extra" && i.state === "open")
      : null;
  const other = open.find((i) => i.id !== pending?.id && i.id !== request?.id);
  if (other)
    flags.push(
      other.kind === "release"
        ? Release.prompt(book, other.source)
        : {
            title: other.title,
            incident: other.id,
            detail: "Review your notes and prepare a request.",
            section: "issues",
          },
    );
  if (book.stage !== "closed" && conflicts(book).length)
    flags.push({ title: "Check access and dates", detail: conflicts(book)[0], section: "plan" });
  const offer = chosen(book) ?? book.offers.at(-1);
  const alert =
    withMover(book) &&
    offer &&
    book.stage !== "closed" &&
    (book.stage === "planning" || chosen(book))
      ? handoff(book, offer, now).alert
      : null;
  if (alert) {
    flags.unshift({
      title: "Before handoff or payment",
      detail: alert.summary,
      section: "movers",
      alert,
    });
  } else if (withMover(book) && book.stage === "planning" && offer) {
    const finding = offerReview(book, offer, now).flags[0];
    if (finding) flags.push({ title: offer.terms.vendor, detail: finding, section: "movers" });
  }
  if (book.stage === "closed" && load.unchecked)
    flags.push({
      title: "Still unchecked",
      detail: `Review ${load.unchecked} unchecked piece(s) as you unpack.`,
      section: "truck",
    });
  if (pending) {
    const step = Release.prompt(book, pending);
    if (book.stage === "closed") flags.unshift(step);
    else {
      if (book.stage === "pickup" || book.stage === "delivery")
        flags.unshift(
          book.stage === "pickup"
            ? {
                title: "Check the load",
                detail: `${load.loaded} of ${load.total} loaded.`,
                section: "truck",
              }
            : {
                title: "Check what arrived",
                detail: `${load.received} of ${load.total} received · ${load.unchecked} unchecked.`,
                section: "truck",
              },
        );
      return { ...step, flags: flags.slice(0, 3) };
    }
  }
  function next(title, detail, section) {
    return { title, detail, section, flags: flags.slice(0, 3) };
  }
  if (book.stage === "closed")
    return next(
      "Welcome home",
      "Your room list is ready. Check loose ends while you unpack.",
      "items",
    );
  if (book.stage === "pickup")
    return next(
      "Check the load",
      `${load.loaded} of ${load.total} loaded. Record changes and keep the paperwork.`,
      "truck",
    );
  if (book.stage === "transit")
    return next(
      "Confirm delivery",
      planned.delivery ? dayName(planned.delivery) : "Ask for the delivery window in writing.",
      "truck",
    );
  if (book.stage === "delivery")
    return next(
      "Check what arrived",
      `${load.received} of ${load.total} received · ${load.unchecked} unchecked.`,
      "truck",
    );
  if (request)
    return {
      ...next(
        request.title,
        "Ask for the work, price and authorization in writing. This request is separate from any payment.",
        "issues",
      ),
      request: request.id,
    };
  if (planned.pickup && planned.pickup <= today)
    return next("Ready for pickup?", "Check who’s at the truck and record what leaves.", "truck");
  const list = schedule ?? agenda(book, today);
  const agendaStep = firstAction(list, today);
  if (agendaStep) return { ...agendaStep, flags: flags.slice(0, 3) };
  const clash = flags.find((f) => f.section === "plan");
  if (list.active && clash)
    return { ...clash, dateConflict: true, flags: flags.filter((f) => f !== clash).slice(0, 3) };
  if (!load.lines.length && !offer)
    return next(
      "Start with one room",
      "List what will travel. Give every carton its own line.",
      "items",
    );
  if (withMover(book) && !book.selected)
    return next(
      offer ? "Check the offer" : "Compare movers",
      "Identify who takes custody and ask for the same services in writing.",
      "movers",
    );
  if (!load.lines.length)
    return next("List your belongings", "Check what’s included, one room at a time.", "items");
  const task = tasks(book).find((t) => !t.done);
  return next(
    task?.title ?? "Review your dates",
    task ? Agenda.timing(task, today, when) : "Check your reservations and upcoming commitments.",
    task?.section ?? "plan",
  );
}

/** Explicit deletion detaches payments and revisions; never silently assign them to a new offer. */
export function forget(book, key, id) {
  requireThat(
    [
      "offers",
      "items",
      "journal",
      "entries",
      "checks",
      "conditions",
      "bookings",
      "updates",
    ].includes(key) && byId(book[key], id),
  );
  const booking = key === "bookings" ? byId(book.bookings, id) : null;
  book[key] = book[key].filter((r) => r.id !== id);
  const removed = new Set([id]);
  if (key === "offers") {
    if (book.selected === id) book.selected = null;
    book.checks = book.checks.filter((c) => c.offerId !== id);
    for (const o of book.offers) if (o.baselineId === id) o.baselineId = null;
    for (const row of [
      ...book.entries,
      ...book.conditions,
      ...(book.deliveryReports?.reports ?? []),
      ...(book.shifts ?? []).map((row) => row.shift),
    ])
      if (row.offerId === id) row.offerId = null;
  }
  if (key === "bookings") {
    for (const b of book.bookings)
      if (b.supersedesId === id)
        b.supersedesId = utilityHome(booking.kind) ? booking.supersedesId : null;
  }
  if (key === "items") {
    for (const c of book.conditions) if (c.subjectId === id) removed.add(c.id);
    book.conditions = book.conditions.filter((c) => c.subjectId !== id);
  }
  book.updates = book.updates.filter((u) => !removed.has(u.entryId));
  book.done = book.done.filter((k) => !k.endsWith(id));
  Apart.removeDependents(book, removed);
  R.detach(book, key, id, removed);
  X.detach(book, key, id, removed);
}

export function example(day = dayLocal()) {
  const b = blank();
  const pickup = shiftDay(day, 12);
  b.demo = true;
  Object.assign(b.profile, {
    fromCity: "Seattle",
    fromState: "WA",
    toCity: "Bellevue",
    toState: "WA",
    pickupOn: pickup,
    deliveryOn: pickup,
  });
  const first = make({
    kind: "estimate",
    baselineId: null,
    terms: {
      ...terms("Maple & Pine · Example"),
      role: "carrier",
      total: amount(168000),
      deposit: amount(0),
      quoteType: "binding",
      written: true,
      surveyed: true,
      identifier: "DEMO-024",
      valuation: "full_value",
      terms: "Includes stairs and floor protection.",
      cancellationOn: shiftDay(pickup, -5),
      pickup: windowOf(pickup),
      delivery: windowOf(pickup),
    },
  });
  b.offers.push(
    first,
    make({
      kind: "estimate",
      baselineId: null,
      terms: {
        ...terms("Harbor Desk · Example"),
        role: "broker",
        total: amount(109000),
        deposit: amount(58000),
        cashOnly: true,
      },
    }),
    make({
      kind: "proposed",
      baselineId: first.id,
      terms: {
        ...first.terms,
        total: amount(192000),
        valuation: "released_value",
        delivery: windowOf(pickup, shiftDay(pickup, 2)),
        terms: "Long carry billed separately.",
      },
    }),
  );
  b.selected = first.id;
  b.bookings.push(
    make({
      kind: "elevator_origin",
      label: "Reserve the freight elevator",
      startOn: shiftDay(pickup, -1),
      endOn: shiftDay(pickup, -1),
      supersedesId: null,
    }),
  );
  for (const [number, label, room, type, fragile, packed] of [
    [1, "Blue dishes and bowls", "Kitchen", "box", true, true],
    [2, "Cookbooks", "Kitchen", "box", false, false],
    [3, "Oak table", "Dining room", "item", false, false],
    [4, "Floor lamp", "Living room", "item", true, false],
  ])
    b.items.push(make({ number, label, room, type, fragile, packed, disposition: "move" }));
  b.entries.push(
    make({
      kind: "expense",
      amount: amount(3450),
      reason: "Tape and packing paper",
      offerId: null,
    }),
  );
  return validate(b);
}

export function calendarRows(book) {
  return datedRows(book, tasksWithWindows(book).rows);
}
function datedRows(book, rows) {
  const care = home(book).care.map((r) => ({
    key: "care",
    day: r.latest.careOn,
    safeTitle: "Home care reminder",
  }));
  return [
    ...rows.filter((t) => t.day && !t.done),
    ...T.reminders(book),
    ...X.schedule(book).map(({ key, day, safeTitle }) => ({ key, day, safeTitle })),
    ...care,
  ];
}

// Keep records, booking keys and user-entered text out of the preview
// and the file. The only retained labels are locally defined task names.
function calendarTitle(t) {
  let title = "Review moving plan";
  if (t.safeTitle) title = t.safeTitle;
  else if (t.booking) title = BOOK[t.booking.kind] ?? "Check reservation";
  else if (t.key === "services-old" || t.key === "services-new")
    title = utilityTitle(t.key.slice("services-".length));
  else if (t.link === "curb" || t.link === "container") {
    const side = t.key.endsWith("-pickup") ? "pickup" : "delivery";
    const check = t.key.startsWith("post-")
      ? t.link === "container"
        ? "Check container notice"
        : "Check sign timing"
      : t.link === "container"
        ? "Check container permit"
        : "Check curb space";
    title = `${check} at ${side}`;
  } else if (t.key.startsWith("cancel-")) title = "Check cancellation deadline";
  else if (t.key.startsWith("check-")) title = "Check mover registration";
  else if (t.key.startsWith("plan-"))
    title =
      {
        "plan-load": "Check loading help",
        "plan-pack": "Confirm packing arrangements",
        "plan-days": "Confirm moving dates",
        "plan-place": "Check container space",
        "plan-driver": "Confirm driver",
        "plan-vehicle": "Check vehicle",
      }[t.key] ?? title;
  else if (t.key === "compare") title = "Compare written estimates";
  else if (t.key === "transport") title = "Confirm transport and help";
  else if (t.key === "essentials") title = "Set aside essentials";
  else if (t.key === "reuse") title = "Plan drop-offs";
  else if (t.key === "unpack") title = "Check fragile items";
  else if (t.key === "warranties") title = "Gather warranty records";
  else if (t.key.startsWith("agreement-")) title = "Check the final agreement";
  else if (t.key === "supplies") title = "Gather packing supplies";
  else if (t.section === "movers") title = "Review moving paperwork";
  else if (t.key === "pickup") title = "Check load at pickup";
  else if (t.key === "delivery") title = "Check delivery";
  else if (t.key === "before") title = "Take before photos";
  else if (t.section === "money") title = "Check receipts";
  else if (t.section === "items") title = "Check packing list";
  else if (t.key === "address") title = "Update mailing address";
  else if (t.key === "utilities") title = "Arrange utilities";
  else if (t.key === "access") title = "Check building access";
  return title;
}

function snapshot(book, today) {
  const rows = tasksWithWindows(book).rows;
  const undated = rows.filter((t) => !t.day && !t.done).length;
  const earlier = [],
    upcoming = [];
  for (const row of datedRows(book, rows)) {
    const last = row.last ?? row.day;
    const group = last < today ? earlier : upcoming;
    group.push(Object.freeze({ day: row.day, last, title: calendarTitle(row) }));
  }
  const compare = (a, b) =>
    a.day.localeCompare(b.day) ||
    a.last.localeCompare(b.last) ||
    a.title.localeCompare(b.title, "en");
  return Object.freeze({
    today,
    undated,
    conflicts: conflicts(book).length > 0,
    upcoming: Object.freeze(upcoming.sort(compare)),
    earlier: Object.freeze(earlier.sort(compare)),
  });
}

// Dates and titles displayed for review are exactly the values that
// enter the .ics. Reopen a changed plan or a review that crossed midnight.
export class CalendarReview {
  #book;
  #plan;
  constructor(book, today = dayLocal()) {
    this.#book = book;
    this.#plan = snapshot(book, today);
  }
  get plan() {
    return this.#plan;
  }
  count(includeEarlier = false) {
    return this.#plan.upcoming.length + (includeEarlier ? this.#plan.earlier.length : 0);
  }
  export(book, includeEarlier = false, now = new Date()) {
    const today = dayLocal(now);
    requireThat(
      book === this.#book &&
        this.#plan.today === today &&
        JSON.stringify(this.#plan) === JSON.stringify(snapshot(book, today)),
      "The dates or move changed. Close this review and check the calendar again.",
    );
    const { earlier, upcoming } = this.#plan;
    return writeCalendar(includeEarlier ? [...upcoming, ...earlier] : upcoming, now);
  }
}

// Programmatic full snapshot, including earlier dates as in prior versions.
export function calendar(book, now = new Date()) {
  return new CalendarReview(book, dayLocal(now)).export(book, true, now);
}

function writeCalendar(rows, now) {
  const stamp = (date) => date.replaceAll("-", "");
  const lines = [
    "BEGIN:VCALENDAR",
    "VERSION:2.0",
    "PRODID:-//Homer//Seattle v1//EN",
    "CALSCALE:GREGORIAN",
  ];
  requireThat(rows.length, "Choose a date or add a dated reminder before exporting.");
  const written = now
    .toISOString()
    .replace(/[-:]/g, "")
    .replace(/\.\d{3}/, "");
  for (const t of rows) {
    const uid = recordID();
    lines.push(
      "BEGIN:VEVENT",
      `UID:${uid}@homer.invalid`,
      `DTSTAMP:${written}`,
      `DTSTART;VALUE=DATE:${stamp(t.day)}`,
      `DTEND;VALUE=DATE:${stamp(shiftDay(t.last, 1))}`,
      `SUMMARY:${t.title}`,
      "TRANSP:TRANSPARENT",
      "CLASS:PRIVATE",
      "END:VEVENT",
    );
  }
  return [...lines, "END:VCALENDAR", ""].join("\r\n");
}
