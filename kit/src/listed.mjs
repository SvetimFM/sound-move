// This adapter can propose three transcriptions in a single, new recorded
// check. It cannot read a QuickMoverCheck session or add anything to a book.
import * as I from "./codes.mjs";
import * as Identity from "./identity.mjs";
import * as Registration from "./registration.mjs";

export function enabled(route) {
  return route === "washington" || route === "interstate";
}

export function read(route, raw) {
  return select(route, raw)?.record ?? null;
}
export function select(route, raw) {
  if (!enabled(route) || typeof raw !== "string") return null;
  const wa = route === "washington";
  const selection = Identity.selectListing(wa ? "wa" : "us", raw);
  if (!selection || selection.multiple) return selection;
  const { record } = selection;
  const { name, phone, kind, permit, accountInactive } = record;
  const number = wa ? record.number : `USDOT ${record.number}`;
  if (
    name.length > 160 ||
    !I.publicField(name) ||
    I.redact(name) !== name ||
    !I.publicField(number, true) ||
    I.redact(number) !== number ||
    (wa && permit?.temporary !== number.startsWith("THG"))
  )
    return null;
  return {
    record: Object.freeze({
      name,
      number,
      phone,
      kind,
      permit,
      accountInactive,
      route,
      stamp: record.stamp,
    }),
    multiple: null,
  };
}

// For a distinct carrier only the carrier's own paperwork can be compared.
export function paperNumber({ subject, terms }, fields) {
  return subject === "carrier" && Registration.separate(terms)
    ? fields.carrierPaper
    : terms.identifier;
}

const blank = (value) => value === undefined || value === null || /^ *$/.test(value);
const stop = (key) => ({ stop: key, notes: [], values: {} });
export function assess({ route, subject, terms }, listing, fields, includePhone = false) {
  if (!enabled(route)) return stop("unsupported");
  if (!listing || listing.route !== route) return stop("unreadable");
  const { name, number, phone, kind, permit } = listing;
  const role = subject === "carrier" ? "carrier" : terms.role;
  if (listing.accountInactive) return stop("inactive");
  if (kind === "negativeText" || permit?.active === false) return stop("restricted");
  if (
    (role === "broker" && ["carrierText", "permitText"].includes(kind)) ||
    (role === "carrier" && kind === "brokerText")
  )
    return stop("role");

  if (listing.stamp?.kind === "impossible") return stop("date");
  if (!blank(fields.permitLine)) return stop("row");
  if (!blank(fields.registeredName) && !Registration.sameName(fields.registeredName, name))
    return stop("name");
  if (!blank(fields.registration) && !Registration.sameReference(fields.registration, number))
    return stop("number");
  if (
    !blank(fields.phoneListed) &&
    phone &&
    Registration.comparePhone(fields.phoneListed, phone) !== "same"
  )
    return stop("phone");

  const business = subject === "carrier" ? terms.carrier : terms.vendor;
  if (!Registration.sameName(business, name)) return stop("business");
  const separate = subject === "carrier" && Registration.separate(terms);
  if (separate && Registration.sellerOverlap(terms.identifier, number)) return stop("seller");
  const written = paperNumber({ subject, terms }, fields);
  const notes = [];
  if (blank(written)) notes.push("paper");
  else if (!Registration.sameReference(written, number)) return stop("paper");

  if (permit?.temporary) notes.push("temporary");
  if (kind === "mixedText") notes.push("mixed");
  if (role === "unknown") notes.push("uncertain");
  if (!phone) notes.push("noPhone");
  else if (!blank(fields.phoneOffered)) {
    const comparison = Registration.comparePhone(fields.phoneOffered, phone);
    if (comparison === "different") {
      if (blank(fields.phoneListed) && !includePhone) return stop("compare");
      notes.push("different");
    } else if (comparison === "unknown") notes.push("partial");
  }

  const values = {};
  if (blank(fields.registeredName)) values.registeredName = name;
  if (blank(fields.registration)) values.registration = number;
  if (phone && includePhone && blank(fields.phoneListed)) values.phoneListed = phone;
  if (!Object.keys(values).length) return stop("filled");
  return { stop: null, notes, values };
}
