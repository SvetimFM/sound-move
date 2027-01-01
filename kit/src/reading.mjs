import * as I from "./codes.mjs";
import * as E from "./engine.mjs";
import * as Paperwork from "./paperwork.mjs";
import * as Amounts from "./pricerows.mjs";
import * as Schedule from "./schedulecheck.mjs";

export const fields = {
  vendor: "Company",
  role: "Role",
  carrier: "Carrier",
  identifier: "Registration",
  total: "Total",
  quoteType: "Pricing",
  deposit: "Deposit",
  pickup: "Pickup",
  delivery: "Delivery",
  valuation: "Valuation",
  cancellationOn: "Cancel by",
  terms: "Other terms",
  cashOnly: "Cash only",
};
const aliases = new Map(
  Object.entries(Paperwork.labels).flatMap(([key, labels]) =>
    labels.map((label) => [
      label,
      { type: "quoteType", cancel: "cancellationOn", cash: "cashOnly" }[key] ?? key,
    ]),
  ),
);
const topics = Object.entries(Paperwork.topics).map(([key, t]) => [
  key,
  new RegExp(`(?:^| )(?:(?:${t.phrases.join("|")}))(?= |$)`),
]);
const utf8 = new TextEncoder();
function passage(groups, raw, line) {
  if (raw.length < 4) return true;
  if (utf8.encode(raw).length > 4096) return false;
  const original = raw.trim();
  const words = original.toLowerCase().replace(/[^a-z0-9]+/g, " ");
  if (words.length < 4) return true;
  for (const [topic, pattern] of topics) {
    if (!pattern.test(words)) continue;
    const group = groups.get(topic) ?? { topic, count: 0, passages: [] };
    group.count++;
    if (group.passages.length < 3) {
      const show =
        [...original].length <= 280 && I.publicField(original) && I.redact(original) === original;
      group.passages.push({ line, excerpt: show ? original : null });
    }
    groups.set(topic, group);
  }
  return true;
}
function date(y, m, d) {
  const day = `${y}-${String(m).padStart(2, "0")}-${d.padStart(2, "0")}`;
  if (!/^(?:19|20|21)\d\d-\d\d-\d\d$/.test(day) || !Number.isFinite(Date.parse(`${day}T12:00:00Z`)))
    return null;
  return E.shiftDay(day, 0) === day ? day : null;
}
function numeric(s) {
  const iso = /^([0-9]{4})-([0-9]{2})-([0-9]{2})$/.exec(s);
  if (iso) return date(iso[1], iso[2], iso[3]);
  const us = /^([0-9]{1,2})\/([0-9]{1,2})\/([0-9]{4})$/.exec(s);
  return us ? date(us[3], us[1], us[2]) : null;
}
const named = new RegExp(Paperwork.patterns.named);
const compact = new RegExp(Paperwork.patterns.compact);
function byName(m, d, y) {
  const month = Paperwork.months.findIndex((value) => value === m || value.slice(0, 3) === m);
  return month === -1 ? null : date(y, month + 1, d);
}
function namedDay(value) {
  const groups = named.exec(value);
  return groups ? byName(groups[1], groups[2], groups[3]) : null;
}
function dates(raw, single) {
  if (utf8.encode(raw).length > 150) return null;
  const text = raw.toLowerCase().replaceAll(" through ", " to ").replaceAll(" — ", " to ");
  const short = compact.exec(text);
  if (short && !single) {
    const start = byName(short[1], short[2], short[5]);
    const end = byName(short[3] || short[1], short[4], short[5]);
    return start && end && start <= end ? E.windowOf(start, end) : null;
  }
  const parts = text.replaceAll(" – ", " to ").replaceAll(" - ", " to ").split(" to ");
  if (parts.length > 2 || (single && parts.length > 1)) return null;
  let values = parts.map((s) => numeric(s.trim()));
  if (!values.every(Boolean)) values = parts.map(namedDay);
  if (!values.every(Boolean) || values[0] > values.at(-1)) return null;
  return single ? values[0] : E.windowOf(values[0], values.at(-1));
}
function price(raw) {
  const value = /^usd /i.test(raw)
    ? raw.slice(4)
    : / usd$/i.test(raw)
      ? raw.slice(0, -4)
      : raw.startsWith("$")
        ? raw
        : null;
  if (!value) return null;
  try {
    return E.readUSD(value);
  } catch {
    return null;
  }
}
function parse(field, label, value) {
  const lower = value.toLowerCase();
  switch (field) {
    case "vendor":
    case "carrier":
      if (
        [...value].length > 160 ||
        !/\p{L}/u.test(value) ||
        !I.publicField(value) ||
        ["unknown", "n/a", "tbd", "none", "not stated", "not assigned", "pending"].includes(lower)
      )
        return null;
      return value;
    case "identifier":
      if (
        !I.publicField(value, true) ||
        !/^[A-Za-z0-9-]{1,44}$/.test(value) ||
        !/[0-9]/.test(value)
      )
        return null;
      if (/^(?:mc|us)/.test(label)) {
        if (!/^[0-9]{1,12}$/.test(value)) return null;
        return `${label.startsWith("mc") ? "MC" : "USDOT"} ${value}`;
      }
      return value;
    case "total":
    case "deposit":
      return price(value);
    case "pickup":
    case "delivery":
    case "cancellationOn":
      return dates(value, field === "cancellationOn");
    case "role":
      if (["carrier", "motor carrier"].includes(lower)) return "carrier";
      return lower === "broker" ? "broker" : null;
    case "quoteType":
      if (["binding", "hourly"].includes(lower)) return lower;
      if (["nonbinding", "non-binding", "non binding"].includes(lower)) return "nonbinding";
      if (
        ["binding not to exceed", "binding, not to exceed", "binding not-to-exceed"].includes(lower)
      )
        return "binding_not_to_exceed";
      return null;
    case "valuation":
      if (["full value", "full value protection"].includes(lower)) return "full_value";
      if (["released value", "released value protection"].includes(lower)) return "released_value";
      return null;
    case "terms":
      return I.publicField(value) ? value : null;
    case "cashOnly":
      return ["cash only", "cash payments only"].includes(lower) ? true : null;
    default:
      return null;
  }
}
// Untrusted text stays outside the book. A caller can only prefill a separate,
// editable form. Preserve open questions and never choose between conflicting lines.
export function read(raw) {
  if (typeof raw !== "string" || !raw.trim())
    throw new Error("Paste some text or use manual entry.");
  if (raw.length > 200000 || utf8.encode(raw).length > 200000)
    throw new Error("Use up to 200 KB of text. Review longer documents by hand.");
  const found = new Map(),
    groups = new Map(),
    overflow = new Set();
  let skipped = 0;
  for (const [i, original] of raw.split(/\r\n|[\n\r\v\f\u0085\u2028\u2029]/u).entries()) {
    const colon = original.indexOf(":");
    const label =
      colon >= 0 && colon < 64
        ? original.slice(0, colon).replaceAll("#", "").trim().toLowerCase().replace(/\s+/g, " ")
        : "";
    const field = aliases.get(label);
    let accepted = false;
    if (field) {
      const bucket = found.get(field) ?? [];
      if (bucket.length >= 5) overflow.add(field);
      else {
        const text = original.slice(colon + 1).trim();
        const safe =
          [...text].length <= 600 && !/[\p{Cc}\p{Cf}\p{Cs}]/u.test(text) && I.redact(text) === text;
        const value = safe && text ? parse(field, label, text) : null;
        accepted = value !== null && field !== "terms";
        const excerpt =
          safe && (value !== null || I.publicField(text, field === "identifier"))
            ? original.trim()
            : null;
        bucket.push({ value, excerpt, line: i + 1 });
        found.set(field, bucket);
      }
    }
    if (!accepted && !passage(groups, original, i + 1)) skipped++;
  }
  // The form reader looks for "Label: value". Another plausible total
  // can be printed without a colon or on a separate line. Such evidence
  // may veto a suggestion but cannot prefill an unreviewed field.
  const prices = Amounts.scan(raw);
  const dateIssues = Schedule.scan(
    raw,
    ["pickup", "delivery", "cancellationOn"].flatMap((field) =>
      (found.get(field) ?? []).filter((r) => r.value !== null).map(({ line }) => ({ field, line })),
    ),
  );
  const blockedDates = new Set(dateIssues.map((i) => i.field));
  const terms = E.terms(),
    hints = [],
    unresolved = [];
  for (const field of Object.keys(fields)) {
    const data = found.get(field);
    if (!data) continue;
    const value = data[0].value;
    const use =
      !overflow.has(field) &&
      !prices.blocked.includes(field) &&
      !blockedDates.has(field) &&
      value !== null &&
      data.every(
        (row) =>
          JSON.stringify(row.value)?.normalize("NFC") === JSON.stringify(value).normalize("NFC"),
      );
    if (use) terms[field] = value;
    else unresolved.push(field);
    for (const { line, excerpt } of use ? [data[0]] : data)
      hints.push({ field, line, excerpt, used: use });
  }
  return {
    terms,
    prices,
    dateIssues,
    hints,
    unresolved,
    skipped,
    sections: topics.flatMap(([k]) => (groups.has(k) ? [groups.get(k)] : [])),
  };
}

function shift(a, b) {
  return a && b ? (Date.parse(b.latestOn) - Date.parse(a.latestOn)) / 86400000 : null;
}
function explain(name, next, days) {
  if (!next) return `The previous ${name.toLowerCase()} dates need confirmation.`;
  if (!days) return `${name} details changed.`;
  return `${name} ends ${Math.abs(days)} ${Math.abs(days) === 1 ? "day" : "days"} ${days > 0 ? "later" : "earlier"}.`;
}
function stamp(w) {
  return !w
    ? "unconfirmed"
    : w.earliestOn === w.latestOn
      ? w.earliestOn
      : `${w.earliestOn} – ${w.latestOn}`;
}
export function sameField(key, a, b) {
  const x = a?.[key],
    y = b?.[key];
  if (x === null || y === null || x === undefined || y === undefined) return x === y;
  if (key === "total" || key === "deposit")
    return x.amountCents === y.amountCents && x.currency === y.currency;
  if (key === "pickup" || key === "delivery")
    return stamp(x) === stamp(y) && x.flexibility === y.flexibility;
  return typeof x === "string" && typeof y === "string"
    ? x.normalize("NFC") === y.normalize("NFC")
    : x === y;
}
export function compare(old, next, today = E.dayLocal(), reading = null) {
  const differs = (key) => old && !sameField(key, old, next);
  const cents = old?.total && next.total ? next.total.amountCents - old.total.amountCents : null;
  const pickup = shift(old?.pickup, next.pickup),
    delivery = shift(old?.delivery, next.delivery);
  const cancel = next.cancellationOn;
  const status = !cancel
    ? "unstated"
    : cancel === today
      ? "today"
      : cancel < today
        ? "past"
        : "upcoming";
  const questions = [];
  function add(topic, reason) {
    if (!questions.some((row) => row.topic === topic))
      questions.push({ topic, reason, ask: Paperwork.topics[topic].ask });
  }
  if (["vendor", "role", "carrier", "identifier"].some(differs))
    add("parties", "Company details differ. Check the carrier and payee independently.");
  const cost = [];
  if (next.blankFields) cost.push("You noted blanks to sign. Ask for a complete copy.");
  if (next.cashOnly) cost.push("You noted a cash-only request. Verify it with the office.");
  if (cents)
    cost.push(`The total is ${E.dollars(Math.abs(cents))} ${cents > 0 ? "higher" : "lower"}.`);
  else if (differs("total"))
    cost.push(next.total ? "A total has been added." : "The previous total needs confirmation.");
  if (differs("quoteType")) cost.push("The type of estimate changed.");
  if (differs("cashOnly") && !next.cashOnly)
    cost.push("Confirm the accepted payment methods again.");
  if (cost.length) add("payment", cost.join(" "));
  if (status === "past")
    add("refund", "Your recorded cancellation date has passed. Check what options remain.");
  if (status === "today")
    add("refund", "Your recorded cancellation date is today. Check the cutoff time.");
  const shifts = [];
  if (differs("pickup")) shifts.push(explain("Pickup", next.pickup, pickup));
  if (differs("delivery")) shifts.push(explain("Delivery", next.delivery, delivery));
  if (shifts.length) add("dates", shifts.join(" "));
  if (differs("deposit") || differs("cancellationOn"))
    add(
      "refund",
      "Deposit or cancellation details differ. Confirm the deadline and any credit in writing.",
    );
  if (differs("valuation"))
    add("protection", "The recorded loss protection changed. Check the actual selection.");
  if (differs("terms")) add("extras", "The written notes differ. Read the full exclusions.");
  if (!next.total || next.quoteType === "unknown")
    add("payment", "Confirm the total and how it can change.");
  if (
    !next.vendor ||
    next.role === "unknown" ||
    !next.identifier ||
    (next.role === "broker" && !next.carrier)
  ) {
    add("parties", "Confirm the parties, roles and registrations.");
  }
  if (!next.pickup || !next.delivery) add("dates", "Confirm both service windows in writing.");
  if (!next.deposit || !cancel)
    add("refund", "Check the deposit, refund conditions and deadlines.");
  if (next.valuation !== "full_value")
    add("protection", "Review the valuation choice and what it covers.");
  for (const section of reading?.sections ?? [])
    add(section.topic, "A passage mentions this topic. Check its context.");
  const notes = [];
  if (differs("total")) {
    notes.push(
      cents !== null
        ? `I have ${E.priceText(old.total)} in the earlier copy and ${E.priceText(next.total)} in the new one. What accounts for the difference?`
        : "Please confirm which total applies.",
    );
  }
  if (differs("deposit")) {
    notes.push(
      old?.deposit && next.deposit
        ? `Why did the listed deposit change from ${E.priceText(old.deposit)} to ${E.priceText(next.deposit)}?`
        : "Please confirm the required deposit, due date and how it will be credited.",
    );
  }
  for (const key of ["pickup", "delivery"]) {
    if (differs(key)) {
      notes.push(
        `${fields[key]} was ${stamp(old[key])} and is now ${stamp(next[key])}. Which window can you commit to?`,
      );
    }
  }
  if (differs("cancellationOn") && cancel)
    notes.push(`What cutoff time and refund terms apply on ${cancel}?`);
  if (reading?.unresolved.length)
    notes.push(
      `Please clarify the entries for ${reading.unresolved.map((key) => fields[key]).join(", ")}.`,
    );
  if (next.blankFields) notes.push("Please complete the blank fields before I consider signing.");
  notes.push(
    ...questions
      .filter(
        ({ topic }) =>
          !(topic === "dates" && shifts.length) &&
          !(topic === "refund" && differs("cancellationOn") && cancel),
      )
      .slice(0, 3)
      .map((row) => row.ask),
  );
  if (!notes.length)
    notes.push("Please confirm the carrier, price, service dates and inclusions in writing.");
  return {
    cents,
    pickup,
    delivery,
    status,
    priorities: questions.slice(0, 3),
    request: `Hello,\n\nCould you clarify the following in writing?\n\n${notes.map((note) => `• ${note}`).join("\n")}\n\nPlease send the complete terms for review. This request does not accept a change.\n\nThank you.`,
  };
}
