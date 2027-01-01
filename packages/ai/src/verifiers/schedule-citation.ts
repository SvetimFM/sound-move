import type { DateWindow, QuoteExtraction } from "@homer/contracts";
import { normalizeWhitespace, type PageSlice } from "../page-markers";
import * as Words from "../schedule-patterns";

type Stop = "pickupWindow" | "deliveryWindow";
type Role = Stop | "deadline";
const stops: Stop[] = ["pickupWindow", "deliveryWindow"];
const all: Role[] = [...stops, "deadline"];
const words = Object.fromEntries(
  Object.entries(Words).map(([k, v]) => [k, new RegExp(`\\b(?:${v})\\b`)]),
) as Record<keyof typeof Words, RegExp>;
const labels = new Map<string, Role>();
for (const s of Words.pickupLabels.split("|")) labels.set(s, "pickupWindow");
for (const s of Words.deliveryLabels.split("|")) labels.set(s, "deliveryWindow");
for (const s of Words.deadlineLabels.split("|")) labels.set(s, "deadline");
const substitutions = new Map<string, string>();
for (let i = 0; i < Words.folds.length; i += 2)
  substitutions.set(Words.folds.charAt(i), Words.folds.charAt(i + 1));

// Only for withholding support. This spelling can never provide a value,
// corroborate a line or return an excerpt in a report.
function affected(raw: string, previous: Role): Role[] {
  const text = raw.toLowerCase().normalize("NFKD");
  let unsafe = /[\p{Cf}\p{Cs}\p{Cc}]/u.test(text.replaceAll("\t", " "));
  const folded = text
    .replace(/[\p{Cf}\p{Cs}\p{M}\p{Cc}]/gu, (ch) => (ch === "\t" ? " " : ""))
    .replace(/[^\p{ASCII}]/gu, (ch) => {
      const next = substitutions.get(ch);
      if (next) unsafe = true;
      return next ?? ch;
    })
    .replace(/[^a-z0-9]+/g, " ")
    .trim();
  const has = (pattern: RegExp) => pattern.test(folded);
  if (!folded || (!unsafe && has(words.notice))) return [];
  const named: Role[] = [];
  if (has(words.pickup)) named.push("pickupWindow");
  if (has(words.delivery) && !folded.includes("empty container")) named.push("deliveryWindow");
  const deadline = has(words.deadline);
  if (deadline) named.push("deadline");
  const day =
    has(words.day) ||
    has(words.weekday) ||
    has(words.relative) ||
    words.shortDay.test(raw.normalize("NFKC"));
  const changed = has(words.changedService) || has(words.scheduledChange);
  if (has(words.unaffected) && !changed && !day) return [];
  if (
    !changed &&
    !deadline &&
    (has(words.independent) ||
      (has(words.transaction) && !(day && has(words.dateTopic) && named.length)))
  )
    return [];
  if (has(words.noFee) && !day) return [];
  const signal = changed || has(words.uncertain) || has(words.negative) || has(words.update);
  const other = has(words.other);
  if (named.length)
    return (deadline && !other) ||
      day ||
      signal ||
      unsafe ||
      has(words.dateTopic) ||
      has(words.singleService)
      ? named
      : [];
  if (has(words.start) || has(words.end)) return [];
  if (
    has(words.schedule) &&
    (signal || day || has(words.superseded) || folded.includes("estimates"))
  )
    return stops;
  if (has(words.superseded)) return all;
  if (other) return [];
  if (
    has(words.exclusive) ||
    has(words.bareDay) ||
    (has(words.asLead) && (day || signal || has(words.dateTopic) || has(words.orNumber))) ||
    (day && (signal || unsafe)) ||
    (has(words.dateTopic) && signal)
  )
    return [previous];
  return [];
}

const months = Words.englishMonths.split("|");
const named = new RegExp(Words.namedPattern);
const compact = new RegExp(Words.compactPattern);
const risk = /[\p{Cf}\p{Cs}\p{Cc}\p{Zl}\p{Zp}\ufffd]|\u034f/u;
const lines = /\r\n|[\r\n\v\f\u0085\u2028\u2029]/u;
function date(year?: string, month?: string, day?: string): string | null {
  if (!year || !month || !day || !/^(19|20|21)\d\d$/.test(year)) return null;
  const number = /^\d+$/.test(month)
    ? Number(month)
    : 1 + months.findIndex((x) => x === month || x.slice(0, 3) === month);
  if (!number || number > 12 || !Number(day) || Number(day) > 31) return null;
  const iso = `${year}-${String(number).padStart(2, "0")}-${day.padStart(2, "0")}`;
  const at = Date.parse(`${iso}T12:00:00Z`);
  return Number.isFinite(at) && new Date(at).toISOString().slice(0, 10) === iso ? iso : null;
}
function numeric(raw: string) {
  const iso = /^([0-9]{4})-([0-9]{2})-([0-9]{2})$/.exec(raw);
  if (iso) return date(iso[1], iso[2], iso[3]);
  const us = /^([0-9]{1,2})\/([0-9]{1,2})\/([0-9]{4})$/.exec(raw);
  return us ? date(us[3], us[1], us[2]) : null;
}
function monthName(raw: string) {
  const m = named.exec(raw);
  return m ? date(m[3], m[1], m[2]) : null;
}
function days(raw: string, single: boolean): DateWindow | null {
  if (Buffer.byteLength(raw, "utf8") > 150) return null;
  const text = raw
    .toLowerCase()
    .replace(/\.$/, "")
    .replaceAll(" through ", " to ")
    .replaceAll(" — ", " to ");
  const combined = compact.exec(text);
  let first: string | null | undefined, last: string | null | undefined;
  if (combined && !single) {
    first = date(combined[5], combined[1], combined[2]);
    last = date(combined[5], combined[3] || combined[1], combined[4]);
  } else {
    const pieces = text.replaceAll(" – ", " to ").replaceAll(" - ", " to ").split(" to ");
    if (pieces.length > 2 || (single && pieces.length !== 1)) return null;
    let parsed = pieces.map(numeric);
    if (!parsed.every(Boolean)) parsed = pieces.map(monthName);
    first = parsed[0];
    last = parsed.at(-1);
  }
  if (!first || !last || last < first) return null;
  return { earliestOn: first, latestOn: last, flexibility: first === last ? "exact" : "flexible" };
}
function equal(left: DateWindow, right: DateWindow) {
  return (
    left.earliestOn === right.earliestOn &&
    left.latestOn === right.latestOn &&
    left.flexibility === right.flexibility
  );
}
function parse(raw: string) {
  const row = normalizeWhitespace(raw);
  const split = row.includes(":") ? row.indexOf(":") : row.indexOf(" - ");
  if (split <= 0 || split >= 64) return null;
  const role = labels.get(row.slice(0, split).trim().toLowerCase());
  if (!role) return null;
  const value = row.slice(split + (row[split] === ":" ? 1 : 3)).trim();
  return {
    role,
    window: risk.test(raw.replaceAll("\t", " ")) ? null : days(value, role === "deadline"),
    row,
  };
}

// Require a complete row, the right stop, and a unique interpretation of
// every date for that stop. No string from a different row is returned.
export function scheduleCitations(output: QuoteExtraction, pages: readonly PageSlice[]): Set<Stop> {
  const supported = new Set<Stop>();
  if (!output.pickupWindow && !output.deliveryWindow) return supported;
  if (!pages.length || pages.length > 1000 || !pages.every((p, i) => p.page === i + 1))
    return supported;
  const matching = new Set<Stop>(),
    denied = new Set<Role>();
  const count = new Map<Role, number>();
  const inspect: { raw: string; mark: Role | null }[] = [];
  let initial: Role | undefined,
    bytes = 0;
  for (const page of pages) {
    bytes += Buffer.byteLength(page.text);
    if (bytes > 800000) return supported;
    for (const raw of page.text.split(lines)) {
      if (!raw) continue;
      if (inspect.length >= 16384 || Buffer.byteLength(raw) > 4096) return supported;
      const label = parse(raw);
      if (!label?.window) {
        if (label) denied.add(label.role);
        inspect.push({ raw, mark: null });
        continue;
      }
      const { role, window, row } = label;
      initial ??= role;
      inspect.push({ raw, mark: role });
      if (role === "deadline") continue;
      const n = (count.get(role) ?? 0) + 1;
      count.set(role, n);
      const suggestion = output[role];
      const citation = suggestion?.span;
      if (n > 5 || !suggestion || !citation || !equal(suggestion.value, window)) {
        denied.add(role);
        continue;
      }
      if (
        page.page === citation.page &&
        citation.quote.length <= 4096 &&
        !lines.test(citation.quote) &&
        !risk.test(citation.quote.replaceAll("\t", " ")) &&
        normalizeWhitespace(citation.quote) === row
      )
        matching.add(role);
    }
  }
  if (!initial || !matching.size) return supported;
  let previous: Role = initial;
  for (const { raw, mark } of inspect) {
    if (mark) {
      previous = mark;
      continue;
    }
    for (const role of affected(raw, previous)) denied.add(role);
  }
  for (const field of stops) if (matching.has(field) && !denied.has(field)) supported.add(field);
  if (
    supported.size === 2 &&
    output.pickupWindow &&
    output.deliveryWindow &&
    output.pickupWindow.value.latestOn > output.deliveryWindow.value.earliestOn
  )
    supported.clear();
  return supported;
}
