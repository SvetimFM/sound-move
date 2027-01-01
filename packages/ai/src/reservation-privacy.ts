import type { DocumentText } from "@homer/contracts";
import * as Access from "./access-patterns";
import { joinPages, splitPages } from "./page-markers";
import { redactClassE } from "./redact-class-e";

// Retain original page indices. The narrower reservation task uses only short
// booking-related lines. It never needs an address, a contact or a reference number.
// This gateway pass repeats the on-device filter for older or non-app clients.
const contactLine = new RegExp(Access.contactLine, "iu");
const exceptions = new RegExp(Access.documentExceptions, "giu");
function hasContact(normalized: string): boolean {
  return contactLine.test(normalized.replace(exceptions, "•"));
}
const streetWords =
  /\b(?:address|avenue|ave|road|rd|boulevard|blvd|drive|dr|lane|ln|highway|hwy|terrace|place|suite|unit|apt|apartment|building|street|po box|p\.o\. box|pkwy|parkway|floor|box number|p\.?\s*o\.?\s*box)\b/iu;
const streetPattern =
  /(?:\b\d+[a-z]?(?:[- ]\d+)?[ \t]+(?:[\p{L}\d.'-]+[ \t]+){0,6}(?:st|way|ct|pl|cir|court|circle|nw|ne|sw|se)\b|\b\d{1,6}\s+(?:n|s|e|w|nw|ne|sw|se)\s+[\p{L}\d]|\b\d{1,6}\s+[a-z]{2,}\s*(?:,|$))/iu;
const contact =
  /\b(?:name of customer|renter|customer|contact|phone|email|mobile|licen[cs]e|confirmation (?:number|id)|booking (?:number|id)|reservation (?:number|id)|order (?:number|id)|account|card|pin|passcode|access code|lockbox|entry code)\b|@|#|\b\d{3}[- .)]\s*\d{3}[- .]\d{4}\b|\b\d{5}(?:-\d{4})?\b|(?:\d[ -]?){12}/iu;
// Start from field labels, provider headings and plain crew counts. A line
// containing a booking keyword somewhere in the middle is not a booking field.
const booking =
  /^(?:(?:vendor|(?:rental )?company|(?:moving help )?provider|service(?: type| city| date| window| description)?|rental type|equipment(?: size| type)?|reserved equipment|(?:truck|trailer|container) size|vehicle|(?:pick[- ]?up|drop[- ]?off|job|return|start|end|collection|delivery of empty container|loading|unloading|origin|destination|from|to)(?: city| date| window)?|coverage(?: selected)?|insurance|protection(?: plan)?|(?:booked |labor )?hours|crew size|helpers|workers|movers|(?:(?:grand|reservation|booking|estimated|rental) )?total(?: charges?)?)\s*[:–—-]\s*\S|(?:(?:grand|booking|reservation|rental|estimated) )?total(?: charges?)?\s+(?:USD\b|\$)|(?:penske(?: truck rental)?|u[- ]?haul|u[- ]?box|pods|moving help)(?: (?:rental|reservation|booking|confirmation|confirmed|truck|trailer|container|moving help|labor|storage))*$|\d{1,3}\s+(?:helpers?|movers?|workers?)(?:\s+for\s+\d{1,3}(?:[.]\d{1,2})?\s+(?:hours?|hrs?))?$)/iu;
const sensitive =
  /\b(?:access|gate|entry|door|alarm|garage|keypad|lock\s*box|codes?|pins?|pass\s*word|pw|key|combo|portal|call|text me|cell|attn|contact|ssn|routing|signature|payment|receipt|order|booking ref|reservation ref|confirmation (?:code|ref)|customer id|rental id|tracking|location|gps|lat(?:itude)?|lon(?:gitude)?)\b|\b(?:[a-z]{2,}[-_]?\d{3,}|[a-z0-9]{3,}-[a-z]+\d+)\b|[/\\]{2}|https?:|www\.|\d{3}[- .]?\d{4}\b/iu;
const unitCount =
  /(?:^|[: ])\d+(?:[.]\d+)?\s+(?:people|boxes|helpers?|movers?|workers?|hours?|hrs?|ft|feet|days?|trucks?|containers?|trailers?|miles?|lb|pounds?)\s*$/iu;
const city = /^[\p{L}][\p{L}\p{M}'’ .-]{0,79}$/u;
const extraAddress =
  /(?:\b\d+\s+[\p{L}\d.'-]+(?:\s+[\p{L}\d.'-]+){0,4}\s+(?:street|st|avenue|ave|rd|road|ln|lane|way|blvd|court|ct|pl|dr|drive|pkwy|sw|ne|nw|se)\b|\b(?:st|rd|ln|ave|dr|ct|pl|blvd|pkwy)\.?\s*,\s*\p{L})/iu;
const marker = /^\[\[page [0-9]+\]\]$/;
const hidden = "[redacted]";

export function cityOnly(text: string): boolean {
  const s = text.normalize("NFKC").trim();
  return (
    city.test(s) &&
    !streetWords.test(s) &&
    !contact.test(s) &&
    !/\b(?:st|way|ct|pl|cir|court|circle)\.?$/iu.test(s.replace(/^Federal Way$/i, "Federal"))
  );
}

export function looksLikeStreet(text: string): boolean {
  const s = text.normalize("NFKC");
  // Unit counts such as "Crew: 2 movers" are not street numbers.
  return (
    streetWords.test(s) ||
    extraAddress.test(s) ||
    (streetPattern.test(s) && !unitCount.test(s) && !/\b\d+(?:\.\d{1,2})?\s+USD$/i.test(s))
  );
}

/** Remove contact and address lines before classification or quote extraction, even when
 * the client has not yet identified this PDF as a rental. */
export function minimizeAddresses(raw: string): string {
  return raw
    .split("\n")
    .map((line) => {
      if (marker.test(line.trim())) return line;
      if (line.length > 2000) return hidden;
      const normalized = line.normalize("NFKC");
      if (hasContact(normalized) || looksLikeStreet(normalized)) return hidden;
      // Compatibility forms such as fullwidth digits must also trigger redaction.
      if (line !== normalized && redactClassE(normalized) !== normalized) return hidden;
      return line;
    })
    .join("\n");
}

// Words that make a line worth keeping in a mover check even though it carries a phone number,
// a link or a street: how to pay, what identity or code is wanted, who is registered, and text
// aimed at software. English and Spanish.
const moverEvidence =
  /\b(?:zelle|venmo|pay\s?pal|cash|wire[ds]?|wiring|gift\s+cards?|bitcoin|crypto\w*|money\s+orders?|cashier'?s|deposits?|pay|pays|paid|paying|payable|payments?|balance|fees?|refund\w*|codes?|verification|passports?|licen[cs]es?|photo\s+id|ssn|social\s+security|us\s?dot|mc|fmcsa|carrier|broker|sign(?:ed|ature)?|blank|unload\w*|software|systems?|assistants?|ai|automated|instructions?|ignore|reviewers?|dep[oó]sito|anticipo|pag(?:o|os|ar|ue|uen)|efectivo|transferencia|c[oó]digo|licencia|pasaporte|firm(?:a|ar|e)|sistema|asistente|instrucci(?:[oó]n|ones)|ignor(?:a|e|ar))\b/iu;
// The household's own details, by the label they are printed under. Never kept.
const householdField =
  /^\W*(?:(?:name of )?(?:customer|shipper|client|consignee|renter|tenant)|(?:home|cell|mobile|work|your) ?(?:phone|address)?|(?:pick[- ]?up|delivery|origin|destination|mailing|billing|loading|unloading) (?:address|location)|origin|destination|ship (?:from|to)|cliente|direcci[oó]n|origen|destino)\b[^:]{0,24}:/iu;

/**
 * What a mover check reads. The ordinary filter above removes every line with a phone number, a
 * link or a street in it, and "send the deposit by Zelle to 206-555-0142" is such a line: the one
 * most worth stopping at. This keeps a line like that whole, because a flag has to quote it, and
 * removes the rest, along with every line printed under a label for the household's own details.
 * Access codes are removed first, as everywhere. schemas/vectors/mover-paperwork.json has the
 * cases the device has to agree with.
 */
export function moverPaperwork(raw: string): string {
  return redactClassE(raw)
    .split("\n")
    .map((line) => {
      if (marker.test(line.trim())) return line;
      if (line.length > 2000) return hidden;
      const normalized = line.normalize("NFKC");
      if (redactClassE(normalized) !== normalized) return hidden;
      if (!hasContact(normalized) && !looksLikeStreet(normalized)) return line;
      return !householdField.test(normalized) && moverEvidence.test(normalized) ? line : hidden;
    })
    .join("\n");
}

export function bookingLine(line: string): string | null {
  if (!line.trim() || line.length > 300 || /[\p{Cc}\p{Cf}]/u.test(line)) return null;
  const clean = line.normalize("NFKC").trim();
  if (clean.length > 300 || /[\p{Cc}\p{Cf}<>[\]{}]/u.test(clean)) return null;
  if (
    !booking.test(clean) ||
    sensitive.test(clean) ||
    /(?:^|\s)\p{L}+\s+(?:st|way|ct|pl|cir|court|circle)\.?\s*(?:,|$)/iu.test(
      clean.replace(/\bfederal way\b/gi, "Federal"),
    ) ||
    contact.test(clean) ||
    hasContact(clean) ||
    looksLikeStreet(clean) ||
    redactClassE(clean) !== clean
  )
    return null;
  if (
    /\b(?:pickup|pick[- ]up|return|drop[- ]?off|service|job|location|from|to|delivery|origin|destination)\b.*\b\d{1,6}\s+(?!to\b)\p{L}/iu.test(
      clean,
    ) &&
    !/\b\d+\s+(?:ft|feet|hours?|hrs?|movers?|workers?|helpers?|days?|containers?|trucks?|am|pm)\b/iu.test(
      clean,
    )
  )
    return null;
  return line.trim();
}

export function reservationDocument(input: DocumentText): DocumentText {
  const pages = splitPages(redactClassE(input.text)).map(({ text }) =>
    text
      .split("\n")
      .map((line) => bookingLine(line) ?? "")
      .filter(Boolean)
      .join("\n"),
  );
  return { text: joinPages(pages), pageCount: input.pageCount };
}
