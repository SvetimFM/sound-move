// GENERATED FILE - do not edit.
// Source: schemas/ai/DocumentText.schema.json

/** The input shared by classify_document and extract_quote: the full text of a document that the app already extracted on device, with page boundaries marked inline so a model's page citations can be checked against the source. Page markers: before each page's text, the literal line "[[page N]]" (N is the 1-based page number, no extra whitespace inside the brackets), followed by a newline, then that page's text; pages are joined with a blank line. For example a two-page document is `"[[page 1]]\nfirst page text\n\n[[page 2]]\nsecond page text"`. A span's `page` field always refers to one of these markers. The app must redact class E data (access codes - gate, door, lockbox, alarm, garage, keypad and entry codes or PINs - docs/architecture/privacy-and-security.md) from this text on device before sending it; the gateway also runs a best-effort redaction pass before any model call as defense in depth, but the device is the authoritative control. */
export interface DocumentText {
  /** The document's full text, with every page prefixed by its "[[page N]]" marker as described above. This is the only source a fact's span can be checked against. */
  text: string;
  /** The number of pages in `text`, i.e. the highest N used in a "[[page N]]" marker. Lets a model (or validation code) know the valid page range without re-scanning the text. Capped well above any real document so a malformed or hostile value fails validation immediately instead of driving an allocation sized by this field. */
  pageCount: number;
}
