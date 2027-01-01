/**
 * Value-in-quote matching for the span verifier (security review H1: "For money, number and
 * date facts, the value must also appear in its own quote"). A quote can be verbatim-present on
 * the stated page and still not actually support the fact it's attached to - a model can cite a
 * real sentence that happens to contain different numbers than the ones it reported. These
 * checks catch that: given the fact's own typed value, do a reasonable textual rendering of that
 * value actually appear inside the candidate quote?
 *
 * Deliberately permissive about *formatting* (commas, a leading "$", 2-vs-0 decimal places,
 * abbreviated vs. full month names, a 2- vs. 4-digit year) and strict about the *value* itself -
 * the point is to reject a quote that supports a different number, date, identifier or name, not
 * to demand one specific spelling of the right one.
 *
 * Security review N2 tightened every one of these beyond H1's original pass:
 *  - a bare digit run (a day-of-month, a year, a page number) no longer counts as "money" just
 *    because it parses as a number - a real money token needs a "$", a thousands comma, or a
 *    ".dd" decimal part;
 *  - a sign before the money token is read and compared exactly, not discarded - a quote stating
 *    a negative amount no longer "supports" a positive fact of the same magnitude;
 *  - USDOT/MC numbers get their own exact-digit-run check (`quoteContainsExactDigits`), not the
 *    old free pass of "any genuine quote counts";
 *  - a vendor name gets a normalized-substring check (`quoteContainsText`) for the same reason;
 *  - a date whose quote omits the year now needs the fact's own year to appear elsewhere on the
 *    same page (`pageText`) - "Jun 17" alone can't tell a 2026 pickup from a 2099 one;
 *  - month-name matching only accepts a full name or an exact 3-letter abbreviation, so "Mayor
 *    17" can no longer be read as "May 17";
 *  - a date window's quote must support *both* ends (checked by the caller, spans.ts, via
 *    `.every` over `isoDates`), including compact ranges ("June 17-19", "6/17-6/19") that don't
 *    repeat the month/day token for the second end.
 */

export {
  containsMeasure as quoteContainsNumber,
  containsMoney as quoteContainsAmountCents,
} from "./quote-numbers";

const MONTH_NAMES = [
  "january",
  "february",
  "march",
  "april",
  "may",
  "june",
  "july",
  "august",
  "september",
  "october",
  "november",
  "december",
];

/** A full month name, or an exact 3-letter abbreviation of one ("jan", "may", "jun", ...) - never
 * a loose prefix match. Security review N2: the old version matched any token whose first 3
 * letters happened to prefix a month name, so "Mayor 17" misread as "May 17"; requiring an exact
 * 3-letter form (the one real convention for English month abbreviations) closes that without
 * narrowing the legitimate cases ("Jan", "Feb", ..., "Dec" are all exactly 3 letters). */
function monthIndexFromName(token: string): number | null {
  const lower = token.toLowerCase();
  const full = MONTH_NAMES.indexOf(lower);
  if (full !== -1) return full;
  if (lower.length !== 3) return null;
  const abbreviated = MONTH_NAMES.findIndex((name) => name.startsWith(lower));
  return abbreviated !== -1 ? abbreviated : null;
}

// "June 17, 2027", "Jun 17, 2027" or "Jun 17" (year optional - a quote may state a date without
// repeating the year, e.g. when it already appeared earlier in the same sentence or document).
const MONTH_NAME_DATE = /\b([A-Za-z]{3,9})\.?\s+(\d{1,2})(?:st|nd|rd|th)?(?:,?\s+(\d{4}))?\b/g;
// A compact range sharing one month name for both ends - "June 17-19" or "June 17-19, 2027"
// (security review N2) - as opposed to "June 17 - June 19", which repeats the month name and is
// already two separate MONTH_NAME_DATE matches.
const MONTH_NAME_DAY_RANGE =
  /\b([A-Za-z]{3,9})\.?\s+(\d{1,2})(?:st|nd|rd|th)?\s*-\s*(\d{1,2})(?:st|nd|rd|th)?(?:,?\s+(\d{4}))?\b/g;
// "6/17/2027" or "6/17/27".
const NUMERIC_SLASH_DATE = /\b(\d{1,2})\/(\d{1,2})\/(\d{2,4})\b/g;
// A compact numeric range with no year - "6/17-6/19" (security review N2), optionally with a
// shared trailing year ("6/17-6/19/2027").
const NUMERIC_SLASH_DAY_RANGE =
  /\b(\d{1,2})\/(\d{1,2})\s*-\s*(\d{1,2})\/(\d{1,2})(?:\/(\d{2,4}))?\b/g;

function twoDigitYearToFour(twoDigit: number): number {
  return twoDigit >= 70 ? 1900 + twoDigit : 2000 + twoDigit;
}

/** Whether `matchedYear` (from a quote's date token, or `null` when that token stated no year at
 * all) supports `year` (the fact's own stated year). An explicit year must match exactly; a quote
 * that omits the year falls back to the fact's year appearing anywhere on the same page
 * (`pageText`) - security review N2: "a quote without a year needs the value's year to appear on
 * the same page" (a bare "June 20" can't tell 2026 from 2099 apart on its own). */
function yearIsSupported(matchedYear: number | null, year: number, pageText: string): boolean {
  if (matchedYear !== null) return matchedYear === year;
  return pageText.includes(String(year));
}

/**
 * Whether `quote` contains `isoDate` (`YYYY-MM-DD`) spelled out in a common US format: a full or
 * abbreviated month name plus day (year optional, falling back to `pageText`), `M/D/YYYY` /
 * `M/D/YY`, or either end of a compact range ("June 17-19", "6/17-6/19") that shares one
 * month/day token across both ends (security review H1/N2). `schemas/README.md` rule 7 - dates
 * are always `YYYY-MM-DD`, so this always receives that shape. `pageText` is the full
 * (normalized) text of the page the quote was cited from, used only for the year fallback above -
 * it is never itself treated as part of the quote for any other check.
 */
export function quoteContainsDate(quote: string, isoDate: string, pageText: string): boolean {
  const parts = isoDate.split("-");
  const year = Number(parts[0]);
  const month = Number(parts[1]);
  const day = Number(parts[2]);

  for (const match of quote.matchAll(MONTH_NAME_DATE)) {
    const monthIndex = monthIndexFromName(match[1] ?? "");
    if (monthIndex === null) continue;
    const matchedDay = Number(match[2]);
    const matchedYear = match[3] !== undefined ? Number(match[3]) : null;
    if (
      monthIndex + 1 === month &&
      matchedDay === day &&
      yearIsSupported(matchedYear, year, pageText)
    ) {
      return true;
    }
  }

  for (const match of quote.matchAll(MONTH_NAME_DAY_RANGE)) {
    const monthIndex = monthIndexFromName(match[1] ?? "");
    if (monthIndex === null) continue;
    const day1 = Number(match[2]);
    const day2 = Number(match[3]);
    const matchedYear = match[4] !== undefined ? Number(match[4]) : null;
    if (
      monthIndex + 1 === month &&
      (day1 === day || day2 === day) &&
      yearIsSupported(matchedYear, year, pageText)
    ) {
      return true;
    }
  }

  for (const match of quote.matchAll(NUMERIC_SLASH_DATE)) {
    const matchedMonth = Number(match[1]);
    const matchedDay = Number(match[2]);
    const yearToken = match[3] ?? "";
    const matchedYear =
      yearToken.length === 2 ? twoDigitYearToFour(Number(yearToken)) : Number(yearToken);
    if (matchedMonth === month && matchedDay === day && matchedYear === year) {
      return true;
    }
  }

  for (const match of quote.matchAll(NUMERIC_SLASH_DAY_RANGE)) {
    const month1 = Number(match[1]);
    const day1 = Number(match[2]);
    const month2 = Number(match[3]);
    const day2 = Number(match[4]);
    const yearToken = match[5];
    const matchedYear =
      yearToken === undefined
        ? null
        : yearToken.length === 2
          ? twoDigitYearToFour(Number(yearToken))
          : Number(yearToken);
    const matchesEnd1 = month1 === month && day1 === day;
    const matchesEnd2 = month2 === month && day2 === day;
    if ((matchesEnd1 || matchesEnd2) && yearIsSupported(matchedYear, year, pageText)) {
      return true;
    }
  }

  return false;
}

// A maximal run of digits - used to find the exact identifier a quote states, regardless of
// surrounding punctuation ("MC-998877", "USDOT# 7654321").
const DIGIT_RUN = /\d+/g;

/**
 * Whether `quote` contains the *exact* digit sequence of `statedValue` as its own maximal digit
 * run - not merely as a substring of a longer run, and not merely "some digits near the right
 * keyword" (security review N2: "USDOT and MC numbers need an exact digit match"). Punctuation in
 * either `statedValue` or `quote` ("MC-998877", "USDOT# 1234567") is ignored; only the digits
 * themselves are compared. A `statedValue` with no digits at all can never be verified this way.
 */
export function quoteContainsExactDigits(quote: string, statedValue: string): boolean {
  const statedDigits = statedValue.replace(/\D/g, "");
  if (statedDigits.length === 0) return false;
  for (const match of quote.matchAll(DIGIT_RUN)) {
    if (match[0] === statedDigits) return true;
  }
  return false;
}

/**
 * Whether `quote` contains `statedValue` (e.g. a vendor name), both normalized to a
 * case-insensitive, whitespace-collapsed form first, so formatting differences (extra spacing,
 * case) never cause a false mismatch while a genuinely different name still fails (security
 * review N2: "the vendor name (normalized) must appear in its quote"). Both `quote` and
 * `statedValue` are expected to already be whitespace-normalized by the caller (spans.ts); this
 * only lowercases for the comparison.
 */
export function quoteContainsText(quote: string, statedValue: string): boolean {
  const needle = statedValue.trim().toLowerCase();
  if (needle.length === 0) return false;
  return quote.toLowerCase().includes(needle);
}

/** One categorical value's support rule: `keywords` (any one, whole-word match) means the quote
 * supports this value; `negatedBy` (checked first) means it never does, even if a keyword also
 * matches - e.g. the literal word "binding" appears inside "non-binding", so `binding`'s own
 * rule must not fire there. */
export interface CategoricalKeywordRule {
  readonly keywords: readonly string[];
  readonly negatedBy?: readonly string[];
}

export type CategoricalKeywordTable = Readonly<Record<string, CategoricalKeywordRule>>;

function escapeForRegExp(phrase: string): string {
  return phrase.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

/** Whether `phrase` appears in `haystack` as a whole word/phrase - not glued to an adjacent
 * ASCII letter, digit or underscore on either side (fix round 2 item 1: "match whole words").
 * Plain substring matching alone would, for example, find the single-word keyword "carrier"
 * inside an unrelated longer word; a lookbehind/lookahead pair (native in JS `RegExp`, unlike
 * Swift's `Regex`) is the direct way to express that without hand-rolling a boundary scan. ASCII
 * only, deliberately, matching the TypeScript `\b`/`\w` this codebase already treats as the
 * reference behavior everywhere else (CLAUDE.md; `ClassERedaction`'s own doc comment). */
function containsWholePhrase(haystack: string, phrase: string): boolean {
  const pattern = new RegExp(`(?<![A-Za-z0-9_])${escapeForRegExp(phrase)}(?![A-Za-z0-9_])`, "i");
  return pattern.test(haystack);
}

/**
 * Whether `quote` actually supports `value` under `table` (fix round 1 item A1, "categorical and
 * free-text facts need value checks"): a quote being verbatim-present on the page is not enough
 * for a categorical fact like `quoteType`/`basis`/`valuation` - the cited text must affirmatively
 * say so, and a negation guard stops a substring match inside its own negated phrase ("This is a
 * non-binding estimate" must never support `binding`, even though the letters "binding" appear in
 * it). `value` with no entry in `table` (an enum member the table doesn't cover, e.g. `other` or
 * `unknown`) is never supported - there is nothing to pattern-match for an open-ended or absent
 * value, so it always needs human review instead.
 *
 * Fix round 2 item 1 ("the negation guard" - now a best-effort layer underneath the asymmetric
 * commit policy, which is the actual safety net for the values that matter; see `CommitPolicy`):
 * a negation phrase is checked against `precedingContext` (about the 40 characters of page text
 * immediately before the quote's own start, caller-supplied) concatenated with `quote` - not
 * either one alone - because a model's cited span can start *partway through the very word* that
 * negates it: "This is a non-binding estimate" cited as just "binding estimate" leaves "non-" in
 * `precedingContext` and "binding estimate" in `quote`, so the whole phrase "non-binding" only
 * ever appears once the two are joined back into the contiguous text they actually were on the
 * page. Keywords themselves are still checked in `quote` alone - only a negation is allowed to
 * reach outside the model's own cited span.
 */
export function quoteSupportsCategoricalValue(
  quote: string,
  value: string,
  table: CategoricalKeywordTable,
  precedingContext = "",
): boolean {
  const rule = table[value];
  if (!rule) return false;
  const haystack = quote.toLowerCase();
  const negationHaystack = (precedingContext + quote).toLowerCase();
  if (rule.negatedBy?.some((phrase) => containsWholePhrase(negationHaystack, phrase))) return false;
  return rule.keywords.some((phrase) => containsWholePhrase(haystack, phrase));
}
