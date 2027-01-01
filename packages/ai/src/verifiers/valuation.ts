/**
 * Check what the citation can support, never whether someone chose a plan.
 * Keep the Swift port in ValuationCitation.swift aligned with the shared
 * examples. This guard deliberately sends uncertain wording back for review.
 */
const blocked =
  /(?:\?|\[\s*\]|\b(?:not|without|no(?! (?:extra|additional) (?:charge|cost)\b)|don't|won't|isn't|doesn't|didn't|declin(?:e[ds]?|ing)|waiv(?:e[ds]?|ing)|reject(?:ed|s)?|cancel(?:led|ed|s)?|remov(?:ed|e)|exclud(?:e[sd]?|ing)|available|either|or|optional|options|choose|unchecked|unselected|pending|n\/a|freight|overage|linehaul|transport(?:ation)?)\b)/i;
const released = /\b(?:released value|release value protection)\b/i;
const full = /\bfull value\b/i;
const priced =
  /\b(?:valuation|liability)\b[^.!?;]{0,55}\$\s*0[.]60\s+per\s+(?:pound|lb)\s+per\s+article\b/i;

export function supportsValuation(quote: string, page: string, value: string): boolean {
  const at = page.indexOf(quote);
  if (at < 0 || page.indexOf(quote, at + 1) !== -1) return false;
  const end = at + quote.length;
  const before = page.slice(Math.max(0, at - 96), at);
  const after = page.slice(end, end + 96);
  // Even if the model omitted a leading "declined" or a trailing "no",
  // they must still count. A partial word is never a complete citation.
  if ((/\w$/.test(before) && /^\w/.test(quote)) || (/\w$/.test(quote) && /^\w/.test(after)))
    return false;
  const left = before.split(/[.!?]/).at(-1) ?? "";
  const right = /[.!?]$/.test(quote) ? "" : (after.match(/^[^.!?]*[.!?]?/)?.[0] ?? "");
  const context = left + quote + right;
  if (blocked.test(context)) return false;
  if (value === "full_value")
    return full.test(quote) && !released.test(context) && !priced.test(context);
  return (
    value === "released_value" &&
    !full.test(context) &&
    (released.test(quote) || priced.test(quote))
  );
}
