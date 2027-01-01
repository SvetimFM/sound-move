import type {
  DateCheck,
  DocumentText,
  FactSpanCheck,
  RentalReservationExtraction,
  VerificationReport,
} from "@homer/contracts";
import { normalizeSpanText, splitPages } from "../page-markers";
import { cityOnly, reservationDocument } from "../reservation-privacy";
import { quoteContainsAmountCents, quoteContainsDate, quoteContainsNumber } from "./value-match";

type Field = keyof RentalReservationExtraction;

const kindWords = {
  truck: /\b(?:moving |rental )?truck\b/i,
  trailer: /\btrailer\b/i,
  container: /\b(?:container|u[- ]?box|pods)\b/i,
  labor: /\b(?:labor|moving help|loading|unloading|helpers?)\b/i,
  storage: /\bstorage\b/i,
  other: /\bother\b/i,
};

// Both endpoints must be stated in their original order. A two-day booking
// cannot be promoted to a single guaranteed day. No dates inferred from
// other pages, the current year or a locale-dependent Date parser.
function supportsWindow(
  body: string,
  value: { earliestOn: string; latestOn: string; flexibility: string },
) {
  const dates = body.trim().split(/\s+(?:to|-)\s+/i);
  if (dates.length < 1 || dates.length > 2) return false;
  const date = (s: string | undefined, iso: string) =>
    !!s &&
    (s === iso ||
      (/^(?:\d{1,2}\/\d{1,2}\/\d{4}|[A-Z]{3,9}\.?\s+\d{1,2},?\s+\d{4})$/i.test(s) &&
        quoteContainsDate(s, iso, s)));
  return (
    date(dates[0], value.earliestOn) &&
    date(dates.at(-1), value.latestOn) &&
    value.flexibility === (value.earliestOn === value.latestOn ? "exact" : "flexible")
  );
}

function support(field: Field, line: string, out: RentalReservationExtraction): boolean {
  const exact = (value: string | undefined, max: number, label: RegExp, source = line) => {
    if (!value || value.length > max || value !== value.trim() || !label.test(source)) return false;
    const body = source.replace(label, "").trim();
    return normalizeSpanText(value) === body;
  };
  switch (field) {
    case "vendor": {
      const name = out.vendor?.value;
      if (
        name &&
        /^(?:u[- ]?haul|u[- ]?box|pods|penske(?: truck rental)?|moving help)$/i.test(name) &&
        (name === line || line.toLowerCase().startsWith(`${name.toLowerCase()} `))
      )
        return true;
      return exact(
        name,
        160,
        /^(?:vendor|(?:rental )?company|(?:moving help )?provider)\s*[:–-]\s*/i,
      );
    }
    case "kind": {
      const kind = out.kind?.value;
      return (
        !!kind &&
        /^(?:service(?: type| description)?|equipment(?: type)?|reserved equipment|rental type|vehicle|(?:truck|trailer|container) size)\s*[:-]/i.test(
          line,
        ) &&
        kindWords[kind].test(line) &&
        Object.values(kindWords).filter((word) => word.test(line)).length === 1 &&
        !/\b(?:optional|offered|cancelled|canceled|declined)\b/i.test(line)
      );
    }
    case "equipment":
      return exact(
        out.equipment?.value,
        120,
        /^(?:equipment(?: size)?|(?:truck|trailer|container) size|service description|reserved equipment|vehicle)\s*[:–-]\s*/i,
      );
    case "fromCity":
    case "toCity": {
      const value = out[field]?.value;
      if (!value || !cityOnly(value) || /^(?:pending|unknown|tbd|none|not stated)$/i.test(value))
        return false;
      const origin = /^(?:pick[- ]?up|from|origin|loading|service|job)(?: city)?\s*[:–-]\s*/i;
      const destination = /^(?:drop[- ]?off|to|destination|unloading|return)(?: city)?\s*[:–-]\s*/i;
      return exact(
        value,
        80,
        field === "fromCity" ? origin : destination,
        line.replace(/,\s*[A-Z]{2}$/, ""),
      );
    }
    case "coverage":
      // A fragment such as "Safemove" from "Safemove declined" cannot be promoted.
      return exact(
        out.coverage?.value,
        300,
        /^(?:coverage(?: selected)?|protection(?: plan)?|insurance)\s*[:–-]\s*/i,
      );
    case "total": {
      const money = out.total?.value;
      const body = line.replace(
        /^(?:(?:grand|reservation|booking|estimated|rental) )?total(?: charges?)?(?:\s*:\s*|\s+)/i,
        "",
      );
      if (
        money?.currency !== "USD" ||
        money.amountCents < 0 ||
        money.amountCents > 999_999_999 ||
        body === line
      )
        return false;
      if (!/^(?:USD\s+|\$)|\s+USD$/i.test(body)) return false;
      const number = body
        .replace(/^USD\s+/i, "")
        .replace(/^\$\s*/, "")
        .replace(/\s+USD$/i, "");
      if (!/^(?:\d{1,7}|\d{1,3}(?:,\d{3}){1,2})(?:\.\d{1,2})?$/.test(number)) return false;
      return quoteContainsAmountCents(`$${number}`, money.amountCents);
    }
    case "workers":
    case "hours": {
      const n = out[field]?.value;
      if (n === undefined || !Number.isFinite(n) || n <= 0 || !quoteContainsNumber(line, n))
        return false;
      const pattern =
        field === "workers"
          ? /(?:^(?:crew size|helpers|workers|movers)\s*[:–-]\s*(\d+)$)|(?:\b(\d+)\s+(?:helpers?|movers?|workers?)\b)/i
          : /(?:^(?:(?:booked|labor) )?hours\s*[:–-]\s*(\d+(?:\.\d{1,2})?)$)|(?:\b(\d+(?:\.\d{1,2})?)\s+(?:hours?|hrs?)\b)/i;
      const m = pattern.exec(line);
      if (
        !m ||
        Number(m[1] ?? m[2]) !== n ||
        /(?:\bto\b|\d\s*[-–]\s*\d|\/(?:hr|hour)|per hour)/i.test(line)
      )
        return false;
      return field === "workers" ? Number.isInteger(n) && n <= 100 : n <= 500;
    }
    case "startWindow":
    case "endWindow": {
      const window = out[field]?.value;
      const label =
        field === "startWindow"
          ? /^(?:pick[- ]?up|start|service|delivery of empty container|job)(?: date| window)?\s*[:–-]/i
          : /^(?:return|end|collection|drop[- ]?off)(?: date| window)?\s*[:–-]/i;
      if (!window || !label.test(line) || window.earliestOn > window.latestOn) return false;
      return supportsWindow(line.replace(label, ""), window);
    }
  }
}

export function reservationDates(out: RentalReservationExtraction): DateCheck[] {
  const a = out.startWindow?.value;
  const b = out.endWindow?.value;
  const checks: DateCheck[] = [];
  function ordered(first: string, last: string, description: string): void {
    const passed = first <= last;
    checks.push({
      description,
      passed,
      reason: passed ? null : "The earlier date exceeds the later one.",
    });
  }
  if (a) ordered(a.earliestOn, a.latestOn, "Start window order");
  if (b) ordered(b.earliestOn, b.latestOn, "End window order");
  if (a && b) ordered(a.earliestOn, b.latestOn, "Service chronology");
  return checks;
}

export function buildReservationReport(
  out: RentalReservationExtraction,
  input: DocumentText,
): VerificationReport {
  const pages = splitPages(reservationDocument(input).text).map(
    ({ text }) => new Set(text.split("\n").map(normalizeSpanText)),
  );
  // Reject competing figures even when the candidate cited a real, complete
  // line. This keeps a late estimate, earlier total or mutually exclusive
  // protection choices visible for manual review without picking a winner.
  const unique = [...new Set(pages.flatMap((page) => [...page]))];
  const collision: Partial<Record<Field, RegExp>> = {
    total:
      /^(?:(?:grand|reservation|booking|estimated|rental) )?total(?: charges?)?(?:\s*:\s*|\s+)/i,
    coverage: /^(?:coverage(?: selected)?|protection(?: plan)?|insurance)\s*[:-]/i,
    vendor: /^(?:vendor|(?:rental )?company|(?:moving help )?provider)\s*[:-]/i,
    startWindow:
      /^(?:pick[- ]?up|start|service|delivery of empty container|job)(?: date| window)\s*[:-]/i,
    endWindow: /^(?:return|end|collection|drop[- ]?off)(?: date| window)\s*[:-]/i,
    workers:
      /^(?:(?:crew size|helpers|workers|movers)\s*[:-]|\d+\s+(?:helpers?|movers?|workers?)\b)/i,
    hours: /^(?:(?:(?:booked|labor) )?hours\s*[:-]|\d+ (?:helpers?|movers?|workers?) for \d)/i,
  };
  const spans: FactSpanCheck[] = [];
  for (const key of Object.keys(out) as Field[]) {
    const fact = out[key];
    if (!fact) continue;
    const span = fact.span;
    const line = span && span.quote.length <= 300 ? normalizeSpanText(span.quote) : "";
    const source = !!span && line.length >= 4 && !!pages[span.page - 1]?.has(line);
    const relevant = collision[key];
    const conflict = !!relevant && unique.some((other) => other !== line && relevant.test(other));
    const verified = source && !conflict && support(key, line, out);
    spans.push({
      factPath: key,
      verified,
      page: span?.page ?? null,
      // The response cannot echo an invented quote or a private line the provider did not receive.
      quote: source ? (span?.quote ?? null) : span ? "" : null,
      reason: verified
        ? null
        : source
          ? conflict
            ? "Other lines need review."
            : "Line does not support this field and value."
          : "No matching whole line on that page.",
    });
  }
  return { spans, dates: reservationDates(out), arithmetic: [] };
}

/** Even the final candidate can be marked inconsistent. Never send an ungrounded
 * field, a source from a different page or an impossible pair of dates to the app. */
export function reviewedReservation(
  out: RentalReservationExtraction,
  report: VerificationReport,
): RentalReservationExtraction {
  const result = { ...out };
  const verified = new Set(report.spans.filter((v) => v.verified).map((v) => v.factPath));
  for (const field of Object.keys(result) as Field[]) {
    if (!verified.has(field)) result[field] = null;
  }
  if (report.dates.some((check) => !check.passed)) {
    result.startWindow = null;
    result.endWindow = null;
  }
  return result;
}
