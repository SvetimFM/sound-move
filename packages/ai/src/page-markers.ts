/**
 * The page-marker convention documented on `schemas/ai/DocumentText.schema.json`: before each
 * page's text sits the literal line "[[page N]]" (1-based), and pages are joined by a blank
 * line. This is the only place that convention is implemented in code - the prompt builders and
 * the span verifier both go through these functions rather than re-encoding the format
 * themselves.
 */

const PAGE_MARKER_LINE = /^\[\[page (\d+)\]\]$/;

export function pageMarker(page: number): string {
  return `[[page ${page}]]`;
}

/** Joins per-page text into one DocumentText.text value, one marker per page. */
export function joinPages(pages: readonly string[]): string {
  return pages.map((text, index) => `${pageMarker(index + 1)}\n${text}`).join("\n\n");
}

// The slicer can also read unstructured fragments. A submitted document
// needs a first marker before any content, including changes or negations.
export function startsAtPageOne(text: string): boolean {
  return /^\[\[page 1\]\](?:\r?\n|$)/.test(text);
}

export interface PageSlice {
  readonly page: number;
  readonly text: string;
}

/**
 * Splits a DocumentText.text value back into its per-page slices. Text between one page's
 * marker and the next (or the end of the string) belongs to that page; the blank line joining
 * pages is trimmed from both ends and never counted as either page's content. A marker line must
 * be the *entire* trimmed line - this is a parser for span verification, not a validator of the
 * input's own shape, so unmarked leading text (before the first "[[page N]]") is silently
 * dropped rather than rejected.
 */
export function splitPages(text: string, preservingEdges = false): PageSlice[] {
  const slices: PageSlice[] = [];
  let currentPage: number | null = null;
  let buffer: string[] = [];

  const flush = (): void => {
    if (currentPage !== null) {
      // Keep otherwise invisible format characters like a BOM for the
      // caller that needs an exact whole-line check.
      const content = buffer.join("\n");
      slices.push({ page: currentPage, text: preservingEdges ? content : content.trim() });
    }
  };

  for (const line of text.split("\n")) {
    const match = PAGE_MARKER_LINE.exec(line.trim());
    if (match?.[1] !== undefined) {
      flush();
      currentPage = Number(match[1]);
      buffer = [];
      continue;
    }
    buffer.push(line);
  }
  flush();
  return slices;
}

/** Collapses runs of whitespace (including newlines) to a single space and trims the ends, for
 * verbatim-but-whitespace-insensitive span matching (docs/architecture/ai-layer.md, "Structured
 * outputs and verification": "verbatim span present in the source (whitespace-normalized)"). */
export function normalizeWhitespace(text: string): string {
  return text.replace(/\s+/g, " ").trim();
}

// Curly quote/apostrophe variants -> their ASCII equivalent (security review H1 / "Normalization,
// shared with Swift later" - schemas/vectors/span-normalization.json has the full input/expected
// corpus this pipeline must satisfy, reused by the iOS implementation).
const CURLY_SINGLE_QUOTES = /[‘’‚‛]/g;
const CURLY_DOUBLE_QUOTES = /[“”„‟]/g;
// En dash (U+2013) and em dash (U+2014) -> ASCII hyphen.
const EN_EM_DASHES = /[–—]/g;
// Non-breaking space -> a regular space (also matched by \s below, but made explicit per the
// spec's own step list).
const NBSP = / /g;
// Soft hyphen (U+00AD): a discretionary line-break point with no visible glyph - drop entirely.
const SOFT_HYPHEN = /­/g;
// A hyphen immediately followed by a line break (optionally with leading indentation on the next
// line) is word-wrap hyphenation, not a real hyphen: "ware-\nhouse" -> "warehouse". A hyphen
// followed by anything else (a space, another letter on the same line) is a real hyphen/compound
// word and must survive, e.g. "well-known".
const LINE_WRAP_HYPHENATION = /-\n[ \t]*/g;

/**
 * The full span-matching normalization pipeline (security review H1, "Normalization, shared with
 * Swift later"): NFKC, curly quotes/apostrophes -> ASCII, en/em dashes -> "-", NBSP -> space, drop
 * soft hyphens, join line-wrap hyphenation, then collapse whitespace and trim. Case is preserved.
 * Applied to both a candidate `quote` and the source page text before comparing them, so neither
 * side's incidental typography (curly quotes from a word processor, a PDF's line-wrap hyphens...)
 * can cause a false verification failure. `schemas/vectors/span-normalization.json` is the shared
 * input/expected corpus `normalizeSpanText` and the eventual Swift implementation both satisfy.
 */
export function normalizeSpanText(text: string): string {
  const nfkc = text.normalize("NFKC");
  const asciiQuotes = nfkc.replace(CURLY_SINGLE_QUOTES, "'").replace(CURLY_DOUBLE_QUOTES, '"');
  const asciiDashes = asciiQuotes.replace(EN_EM_DASHES, "-");
  const spacedNbsp = asciiDashes.replace(NBSP, " ");
  const noSoftHyphens = spacedNbsp.replace(SOFT_HYPHEN, "");
  const dehyphenated = noSoftHyphens.replace(LINE_WRAP_HYPHENATION, "");
  return normalizeWhitespace(dehyphenated);
}

// Case-insensitive, global: a literal "<document...>" or "</document...>" anywhere in untrusted
// document text, which would otherwise let an injection attempt forge a fake boundary and make
// later injected text look like it sits outside the real <document> block (security review L3).
// Deliberately loose about spacing and casing - a tag an injection attempt might write to dodge a
// literal `<document>`/`</document>` match: optional whitespace around an optional closing slash,
// `\b` so "documentation" isn't caught, and `[^>]*` for anything else up to the closing bracket
// (extra whitespace, including a newline, or junk attributes) - security review N6: "</document
// >", "</ document>" and "</document\n>" must all be neutralized, not just the exact spelling the
// wrapper itself uses.
const DOCUMENT_TAG_VARIANT = /<\s*\/?\s*document\b[^>]*>/gi;

/**
 * Escapes any literal `<document...>`/`</document...>` substring already present in untrusted
 * text - including spacing/casing variants, not just the exact literal spelling - so the only real
 * occurrences of those tags in the final prompt are the ones the task itself adds as the wrapper
 * (security review L3/L4/N6: "the document goes in <document>...</document>, with literal closing
 * tags - and variants of them - neutralized"). Every match collapses to one of two canonical
 * escaped forms (open or close, decided by whether the match contains a "/") rather than preserving
 * the exact matched spacing/casing, so e.g. `</DOCUMENT>` and `</ document>` both read the same way
 * in the final prompt. Angle brackets only - the rest of the text, including its own quotes and
 * punctuation, is untouched, since this runs on a copy used only for the prompt, never on the text
 * spans are verified against.
 */
export function neutralizeDocumentTags(text: string): string {
  return text.replace(DOCUMENT_TAG_VARIANT, (match) =>
    match.includes("/") ? "&lt;/document&gt;" : "&lt;document&gt;",
  );
}

/**
 * Validates that a DocumentText's page markers are exactly `1..pageCount`, in order, with no
 * gaps, duplicates or out-of-order pages (security review L3/L4). Returns `null` when the
 * sequence is well-formed, or a human-readable reason otherwise. Pure - callers (the gateway)
 * decide what HTTP status a failure maps to.
 *
 * Allocation-free in `pageCount` (security review N1): the schema's own `maximum: 1000` on
 * `pageCount` (schemas/ai/DocumentText.schema.json) already rejects an absurd value like
 * 4294967295 before this ever runs, but this function no longer trusts that alone - it never
 * builds a second array sized by the untrusted `pageCount` (the old `Array.from({ length:
 * pageCount }, ...)` would itself have been the crash: a multi-billion-element allocation attempt
 * for a hostile `pageCount` reached directly, bypassing the HTTP layer). `pages` is sized by the
 * actual number of markers found in `text`, never by `pageCount` itself.
 */
export function validatePageSequence(text: string, pageCount: number): string | null {
  const pages = splitPages(text).map((slice) => slice.page);
  if (
    startsAtPageOne(text) &&
    pages.length === pageCount &&
    pages.every((page, index) => page === index + 1)
  ) {
    return null;
  }
  return `page markers must be exactly 1..${pageCount}, in order with no gaps or duplicates (found: ${JSON.stringify(pages)})`;
}
