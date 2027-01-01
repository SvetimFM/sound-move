// GENERATED FILE - do not edit.
// Source: schemas/ai/Span.schema.json

/** Where in a DocumentText one extracted fact was found: the page it appears on and a verbatim quote from it. Code checks that `quote` is present (whitespace-normalized) on page `page` of the source text before the fact it supports can be trusted; the gateway's verification report records the result per fact. Copy `quote` exactly as it appears in the document - do not paraphrase, summarize or correct spelling. Keep it specific and short: a quote longer than 300 characters (normalized) is reported as unverified for any fact whose value is checked against it (money, numbers, dates, identifiers, names) - cite the one sentence or line that actually supports the value, not the whole page. */
export interface Span {
  /** The 1-based page number this quote appears on, matching one of the document's "[[page N]]" markers. */
  page: number;
  /** The exact verbatim text from the document that supports the fact, copied character-for-character (including spacing and punctuation) from the stated page. Never paraphrase. */
  quote: string;
}
