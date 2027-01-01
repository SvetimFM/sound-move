// Compare two transcriptions for a specific job. No registry access,
// authentication or finding of authority is implied.
import * as Identity from "./identity.mjs";

export function sameName(a, b) {
  const key = (x) =>
    typeof x === "string" &&
    x.length <= 640 &&
    /\p{Alphabetic}/u.test(x) &&
    !/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/u.test(x)
      ? x
          .normalize("NFC")
          .replace(/^ +| +$/g, "")
          .replace(/ +/g, " ")
          .toLowerCase()
      : null;
  const first = key(a);
  return !!first && first === key(b);
}

export function separate(t) {
  return Boolean(t.carrier && (t.role !== "carrier" || !sameName(t.vendor, t.carrier)));
}
function identifier(value) {
  if (typeof value !== "string" || value.length > 64 || /[^ -~]/.test(value)) return null;
  const parts = /^(T?HG|CC|US ?DOT|MC)[ -]?#? ?([0-9]{1,8})$/.exec(
    value.trim().replace(/ +/g, " ").toUpperCase(),
  );
  if (!parts || !/[1-9]/.test(parts[2])) return null;
  return { kind: parts[1].replace(" ", ""), digits: parts[2] };
}
// A matching household reference is weaker than an authority check.
// Preserve every separator on an unfamiliar printed number.
export function sameReference(a, b) {
  const first = identifier(a),
    second = identifier(b);
  if (first && second) return equal(first, second);
  return (
    typeof a === "string" &&
    a === b &&
    a.length <= 64 &&
    !/[^ -~]/.test(a) &&
    /[1-9]/.test(a) &&
    /^(?:[A-Za-z]{1,12}[ -]?)?[0-9]{1,12}$/.test(a)
  );
}
function supported(id, route, role) {
  if (!id) return false;
  if (route === "washington") return ["HG", "THG", "CC"].includes(id.kind) && id.digits.length >= 3;
  return route === "interstate" && (id.kind === "USDOT" || (id.kind === "MC" && role === "broker"));
}
const equal = (a, b) => a.kind === b.kind && a.digits === b.digits;
function couldBeSeller(value, listed) {
  if (!value) return false;
  const seller = identifier(value);
  if (seller && seller.kind !== listed.kind) return false;
  return value.replace(/\D/g, "").replace(/^0+/, "") === listed.digits.replace(/^0+/, "");
}
export function sellerOverlap(seller, registration) {
  const listed = identifier(registration);
  return !!listed && couldBeSeller(seller, listed);
}
export function hint(route, role) {
  if (route === "washington")
    return "Use the HG, THG or CC permit on the 207 household goods row. Keep the prefix and leading zeros. Check the term and status with UTC.";
  if (route === "interstate")
    return role === "broker"
      ? "Use the broker’s USDOT or MC number, including the prefix and leading zeros."
      : "Use the carrier’s USDOT number, including the prefix and leading zeros.";
  return "Confirm the route and applicable rules. Keep an observation until you can check the right registry.";
}
export function compare(t, c, route, carrierPaper) {
  const written = identifier(carrierPaper),
    listed = identifier(c.registration);
  const carrierNumberMatched =
    c.subject === "carrier" &&
    separate(t) &&
    supported(written, route, "carrier") &&
    supported(listed, route, "carrier")
      ? equal(written, listed)
      : null;
  return { carrierNumberMatched, issue: issue(t, c, route, carrierNumberMatched) };
}
export function issue(t, c, route, carrierNumberMatched = null) {
  const carrier = c.subject === "carrier",
    role = carrier ? "carrier" : t.role,
    tip = hint(route, role);
  if (!["washington", "interstate"].includes(route)) return tip;
  if (!sameName(carrier ? t.carrier : t.vendor, c.registeredName))
    return carrier
      ? "Compare the carrier’s full listed name with the carrier on this offer, including punctuation."
      : "Compare the full listed name with the company on this offer, including punctuation.";
  const listed = identifier(c.registration);
  if (!supported(listed, route, role)) return tip;
  if (carrier && separate(t)) {
    if (couldBeSeller(t.identifier, listed))
      return "That number also appears for the seller. Check the carrier’s own paperwork and independent listing.";
    if (carrierNumberMatched !== true)
      return carrierNumberMatched === false
        ? "The carrier’s written number differs from its listing. Record the discrepancy and ask the office."
        : "Enter the carrier’s number from its own paperwork as well as the independent listing. " +
            tip;
  } else {
    const printed = identifier(t.identifier);
    if (!supported(printed, route, role))
      return `Ask for a written offer with the company’s registration. ${tip}`;
    if (!equal(printed, listed))
      return "The listed number differs from the offer. Check the prefix and every digit, including zeros.";
    if (carrierNumberMatched !== null) return "Recheck which company is carrying the shipment.";
  }
  return null;
}

export function comparePhone(offered, independent) {
  const a = Identity.canonical("phone", offered),
    b = Identity.canonical("phone", independent);
  return !a || !b ? "unknown" : a === b ? "same" : "different";
}
export function phonePrompt(offered, independent) {
  const first = !/^ *$/.test(offered),
    other = !/^ *$/.test(independent);
  if (!first && !other) return null;
  if (first && !Identity.canonical("phone", offered))
    return "Check the phone on the offer. Use ten US digits without an extension, or clear both phone fields.";
  if (other && !Identity.canonical("phone", independent))
    return "Check the independent number. Use ten US digits without an extension, or clear both phone fields.";
  if (!first)
    return "Enter the phone on the offer or clear the independent number to skip this comparison.";
  if (!other)
    return "Enter the independent number or clear the phone on the offer to skip this comparison.";
  return null;
}
export function permitRow(raw) {
  const parsed = Identity.permitRow(raw);
  if (!parsed || parsed.temporary !== parsed.permit.startsWith("THG")) return null;
  return {
    status: parsed.status.toUpperCase(),
    permit: parsed.permit,
    temporary: parsed.temporary,
    authority: parsed.active ? "carrier_active" : "restricted",
  };
}

// A comparison stays local to a tab and the exact entry it refers to.
// Never store a second number or infer the decision from the saved check.
const comparisons = new WeakMap();
export function follow(book, next) {
  if (comparisons.has(book)) comparisons.set(next, comparisons.get(book));
}
export function keep(book, c, comparison) {
  if (comparison.carrierNumberMatched === null) return;
  const records = new Map(comparisons.get(book) ?? []);
  records.set(c.id, {
    offerId: c.offerId,
    registration: c.registration,
    registeredName: c.registeredName,
    source: c.source,
    matched: comparison.carrierNumberMatched,
  });
  comparisons.set(book, records);
}
export function evidence(book, c) {
  const pair = comparisons.get(book)?.get(c.id);
  if (
    !pair ||
    c.subject !== "carrier" ||
    pair.source !== c.source ||
    pair.offerId !== c.offerId ||
    pair.registration !== c.registration ||
    pair.registeredName !== c.registeredName
  )
    return null;
  return pair.matched;
}

// Editing the source details invalidates a favorable answer. A discrepancy
// remains selected until the resident explicitly reviews it.
export function edit({ terms, subject, route }, fields, key) {
  const changed = ["registeredName", "registration", "carrierPaper", "permitLine"].includes(key);
  const phone = ["phoneOffered", "phoneListed"].includes(key);
  let reset = false;
  if (changed) {
    if (fields.result.value === "matched") {
      fields.result.value = "unresolved";
      reset = true;
    }
    if (["broker_active", "carrier_active"].includes(fields.authority.value)) {
      fields.authority.value = "unclear";
      reset = true;
    }
  }
  if ((changed || phone || key === "authority") && fields.callback.value === "confirmed") {
    fields.callback.value = "unanswered";
    reset = true;
  }
  const row = {
    subject,
    registeredName: fields.registeredName.value,
    registration: fields.registration.value,
  };
  const paper = fields.carrierPaper?.value;
  const result = compare(terms, row, route, paper);
  const ready =
    fields.result.value === "matched" ||
    (row.registeredName.trim() && row.registration.trim() && (paper === undefined || paper.trim()));
  const prompt = reset ? "The details changed. Confirm your answers again." : "";
  return [prompt, ready ? result.issue : null].filter(Boolean).join(" ");
}
