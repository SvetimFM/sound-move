import * as I from "./codes.mjs";
import * as Dollars from "./pricerules.mjs";

// A proposed row is ephemeral. Never place the raw paste, worksheet
// labels or recognition results in a move. Unsupported rows retain
// their line number so the resident can go back to the actual document.
const contact = new RegExp(I.walkContact, "iu");
const p = Object.fromEntries(
  Object.entries(Dollars).map(([key, value]) => [key, new RegExp(value, "u")]),
);
const spaces = new RegExp(Dollars.spaces, "gu");
const marks = new RegExp(Dollars.serviceBreaks, "gu");
const amounts = new RegExp(Dollars.money, "gu");
const bytes = new TextEncoder();
const maxBytes = 200000;
export const maxLines = 500;
export const maxCents = 999999999;
const outside = p.rowOutside;
const rates = p.rowRates;
const services = p.rowServices;
const unsafeLabel = p.rowUnsafeLabel;
const uncertain = p.rowUncertain;
const compact = (s) => s.normalize("NFC").replace(spaces, " ").replace(/^ | $/gu, "");
const lower = (s) => compact(s).toLowerCase();
export const serviceKey = (s) => lower(s).replace(marks, "");
export const adjustment = (s) => p.adjustment.test(lower(s)) || p.priceCredit.test(lower(s));

function magnitude(match, plain = false) {
  if (!match) return;
  const [, open, outer, currency, inner, digits, trailing, close] = match;
  if (
    !digits ||
    !!open !== !!close ||
    (outer && inner) ||
    (open && (outer || inner)) ||
    (trailing && currency && currency !== "$") ||
    (!plain && !currency && !trailing)
  )
    return;
  const [whole, part = ""] = digits.replaceAll(",", "").split(".");
  const cents = Number(whole) * 100 + Number(part.padEnd(2, "0"));
  const negative = Boolean(open) || (outer ?? inner ?? "+") !== "+";
  if (!Number.isSafeInteger(cents) || cents > maxCents || (negative && !cents)) return;
  return negative ? -cents : cents;
}
export function cents(input) {
  if (typeof input !== "string" || input.length > 64) return;
  const s = lower(input);
  if (!p.unsafe.test(s)) return magnitude(p.exact.exec(s), true);
}
export function privateLabel(input) {
  return (
    typeof input !== "string" ||
    input.length > 120 ||
    !I.publicField(input) ||
    contact.test(input.normalize("NFKC")) ||
    I.redact(input) !== input ||
    unsafeLabel.test(lower(input)) ||
    /[\p{Cf}\p{Cc}\p{Zl}\p{Zp}\p{Cs}]/u.test(input)
  );
}
export function validLabel(input) {
  if (privateLabel(input)) return false;
  const s = compact(input);
  return /^[\p{L}\p{M}0-9 .,:()’'"‑–-]+$/u.test(s) && /\p{L}/u.test(s) && !!serviceKey(s);
}
export function separateLabel(input) {
  const s = lower(input);
  return (
    !!rank(s) || p.moneyContext.test(s) || outside.test(s) || rates.test(s) || p.holdLabel.test(s)
  );
}
const policies = new RegExp(Dollars.pricePolicy, "gu");
const article = new RegExp(Dollars.priceArticle, "gu");
const controls = new RegExp(Dollars.priceControls, "gu");
const otherTotal = new RegExp(Dollars.otherTotal, "gu");
const comparable = (s) => lower(s.normalize("NFKC").replace(controls, ""));
function rank(s) {
  const text = comparable(s);
  if (p.priceStreet.test(text)) return null;
  const deposit = p.depositHeading.test(text) || p.maybeDeposit.test(text);
  const remainder = text.replace(otherTotal, " ");
  const total = p.priceHeading.test(remainder) || p.maybeTotal.test(remainder);
  if (deposit && total) return "both";
  return deposit ? "deposit" : total ? "total" : null;
}
function line(input, prior, next, after, index) {
  const text = compact(input),
    s = text.toLowerCase(),
    shadow = comparable(s);
  const target = rank(s);
  const hasDigits = /[0-9]/u.test(shadow);
  const detached =
    target &&
    !hasDigits &&
    (p.detached.test(shadow) ||
      p.priceBare.test(shadow) ||
      (p.detachedValue.test(next) && !p.priceQuantity.test(next)) ||
      (p.detachedValue.test(prior) && !p.priceQuantity.test(prior)));
  const figure = target && p.priceNumber.test(shadow) && !p.priceDate.test(shadow);
  const disputed =
    target &&
    !p.priceMetadata.test(shadow) &&
    (p.pricePending.test(shadow.replace(policies, " ")) ||
      p.priceSpelled.test(shadow) ||
      (!hasDigits && p.priceVersion.test(shadow)));
  if (!p.priceSignal.test(shadow) && !detached && !figure && !disputed) return null;
  const source = { number: index + 1, excerpt: null, note: "unclear", target };
  const open = (why) => ({
    source: { ...source, note: why },
    role: "open",
    label: "",
    value: null,
  });
  if (
    s.length > 300 ||
    p.unsafe.test(s) ||
    s !== shadow ||
    !I.publicField(text) ||
    contact.test(text.normalize("NFKC")) ||
    I.redact(text) !== text ||
    /[<>#@\\{}]/u.test(s) ||
    unsafeLabel.test(s.replace(amounts, " "))
  )
    return open("hidden");
  // Only expose price rows, never a surrounding line from the paste.
  source.excerpt = text;
  if (target === "both") return open("mixed");
  if (disputed) return open("version");
  if (detached) return open("split");
  if (!hasDigits || p.foreign.test(s)) return open("unclear");
  const matches = [...s.matchAll(amounts)];
  const item = matches[0];
  const value = matches.length === 1 ? magnitude(item) : undefined;
  const template = item ? `${s.slice(0, item.index)}@${s.slice(item.index + item[0].length)}` : "";
  const label = p.line.exec(template)?.[1];
  const term = label && text.slice(0, label.length);
  const outsidePrice = !target && (outside.test(s) || rates.test(s));
  const excluded = (why) => ({
    source: { ...source, note: why },
    role: "omit",
    value: null,
    label: "",
  });
  if (outsidePrice && !p.question.test(s)) return excluded(rates.test(s) ? "rate" : "separate");
  if (
    value === undefined ||
    !item ||
    p.question.test(s) ||
    (p.prior.test(prior) && !p.priceParty.test(prior) && !p.priceLine.test(prior)) ||
    (p.following.test(next) &&
      !p.priceLine.test(next) &&
      !(
        p.detachedValue.test(next) &&
        p.detached.test(after) &&
        rank(after) &&
        rank(after) !== target
      ))
  )
    return open("unclear");
  if (p.priceVersion.test(s)) return open("version");
  if (
    p.amountBefore.test(s.slice(0, item.index)) ||
    p.amountAfter.test(s.slice(item.index + item[0].length))
  )
    return open("unclear");
  if (target) {
    const exact = (target === "total" ? p.priceRecognition : p.depositRecognition).test(template);
    if (value < 0 || (!exact && !p[target].test(template))) return open("unclear");
    return { source: { ...source, note: "proposed" }, role: target, value, label: "" };
  }
  if (
    !term ||
    !validLabel(term) ||
    p.holdLabel.test(label) ||
    uncertain.test(label) ||
    p.moneyContext.test(label)
  )
    return open("unclear");
  if ((adjustment(label) && value >= 0) || (item[0].startsWith("- ") && !adjustment(label)))
    return open("sign");
  if (!services.test(label) && !adjustment(label)) return open("unknown");
  return {
    source: { ...source, note: "proposed" },
    role: value < 0 ? "credit" : "charge",
    value,
    label: term,
  };
}

const failed = (issue) => ({ rows: [], omitted: 0, issue, blocked: ["total", "deposit"] });
export function scan(raw) {
  if (typeof raw !== "string" || !raw.trim()) return failed("empty");
  if (raw.length > maxBytes || bytes.encode(raw).length > maxBytes) return failed("tooLong");
  const pieces = raw.split(/\r\n|[\n\r\v\f\u0085\u2028\u2029]/u);
  if (pieces.length > 5000) return failed("tooLong");
  const nonempty = [];
  for (const [i, original] of pieces.entries()) {
    const text = compact(original);
    if (!text) continue;
    if (text.length > 300 && (p.priceSignal.test(comparable(text)) || rank(text.toLowerCase())))
      return failed("longRow");
    const shadow = comparable(text);
    if (!p.priceWeight.test(shadow) && p.foreign.test(shadow.replace(article, " ")))
      return failed("currency");
    nonempty.push({ i, text });
  }
  const privatePaste = I.redact(raw) !== raw;
  const rows = [];
  let charges = 0;
  for (const [i, { text, i: position }] of nonempty.entries()) {
    const hit = line(
      text,
      comparable(nonempty[i - 1]?.text ?? ""),
      comparable(nonempty[i + 1]?.text ?? ""),
      comparable(nonempty[i + 2]?.text ?? ""),
      position,
    );
    if (!hit) continue;
    if (hit.role === "credit" || hit.role === "charge") charges++;
    if (charges > maxLines || rows.length >= maxLines + 2) return failed("tooMany");
    rows.push(hit);
  }
  const blocked = [],
    questions = [];
  for (const role of ["total", "deposit"]) {
    const claims = rows.filter((x) => x.source.target === role || x.source.target === "both");
    const uncertain = claims.find((x) => x.role !== role);
    const different = claims.find((x) => x.value !== claims[0].value);
    if (uncertain || different) {
      blocked.push(role);
      const other = (uncertain ?? different).source.number;
      const first = claims[0].source.number;
      questions.push({ role, lines: first === other ? [other] : [first, other] });
    }
  }
  if (privatePaste) return { rows: [], omitted: 0, issue: "private", blocked, questions };
  return {
    rows,
    omitted: nonempty.length - rows.length,
    blocked,
    questions,
    issue: rows.length ? null : "none",
  };
}
