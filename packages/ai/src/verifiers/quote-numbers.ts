import type { Money } from "@homer/contracts";
import * as rules from "../quote-number-patterns";

export const priceLimit = 999_999_999;
export function supportedMoney(value: Money, signed = false): boolean {
  return (
    value.currency === "USD" &&
    Number.isSafeInteger(value.amountCents) &&
    value.amountCents <= priceLimit &&
    value.amountCents >= (signed ? -priceLimit : 0)
  );
}

// One exact representation is shared by standalone checks and row verification.
// Keep measurements separate from prices. Never interpret e.g. 4,850 lb as $4,850.
export const P = Object.fromEntries(
  Object.entries(rules).map(([name, pattern]) => [name, new RegExp(pattern, "u")]),
) as Record<keyof typeof rules, RegExp>;

const spaces = new RegExp(rules.spaces, "gu");
export function compact(raw: string) {
  return raw.normalize("NFC").replace(spaces, " ").replace(/^ | $/gu, "");
}

export function validShipment(value: number): boolean {
  return (
    Number.isFinite(value) && value > 0 && value < 10_000_000 && Number(value.toFixed(3)) === value
  );
}

function readCents(groups: RegExpExecArray, plain: boolean): number | undefined {
  const [, opening, outer, marker, inner, magnitude, trailing, closing] = groups;
  if (
    !magnitude ||
    !!opening !== !!closing ||
    (outer && inner) ||
    (opening && (outer || inner)) ||
    (trailing && marker && marker !== "$") ||
    (!plain && !marker && !trailing && !/[.,]/.test(magnitude))
  )
    return;
  const parts = magnitude.replaceAll(",", "").split(".");
  const cents = Number(parts[0]) * 100 + Number((parts[1] ?? "").padEnd(2, "0"));
  const negative = !!opening || (outer ?? inner ?? "+") !== "+";
  if (cents > priceLimit || (negative && !cents)) return;
  return negative ? -cents : cents;
}

export function inputCents(value: string) {
  if (value.length > 64) return;
  const text = compact(value).toLowerCase();
  const found = !P.unsafe.test(text) && P.exact.exec(text);
  return found ? readCents(found, true) : undefined;
}

export function inputMeasurement(value: string, pounds: boolean) {
  if (value.length > 64) return;
  const text = compact(value).toLowerCase();
  const found = P.unsafe.test(text) ? null : P.measured.exec(text);
  if (!found?.[1] || (found[2] && !(pounds ? P.pounds : P.feet).test(found[2]))) return;
  const parsed = Number(found[1].replaceAll(",", ""));
  return validShipment(parsed) ? parsed : undefined;
}

export interface Token {
  readonly value: number;
  /** Replace the entire contiguous expression, including any sign and unit of currency.
   * The caller checks the surrounding words against the claimed role. */
  readonly template: string;
  readonly text: string;
}
const money = new RegExp(rules.money, "gu");
const measure = new RegExp(rules.quantity, "gu");

export function tokens(text: string, currency: boolean) {
  const found: Token[] = [];
  if (
    text.length > 300 ||
    P.unsafe.test(text) ||
    text.includes("@") ||
    (currency && P.foreign.test(text))
  )
    return found;
  for (const match of text.matchAll(currency ? money : measure)) {
    const before = text.slice(0, match.index),
      after = text.slice(match.index + match[0].length);
    if (currency) {
      if (
        P.amountBefore.test(before) ||
        P.amountAfter.test(after) ||
        (P.moneyContext.test(before) && !P.maybeTotal.test(before))
      )
        continue;
    } else if (P.numberBefore.test(before) || P.numberAfter.test(after)) continue;
    const value = currency ? readCents(match, false) : Number(match[0].replaceAll(",", ""));
    if (
      value === undefined ||
      (!currency && !validShipment(value)) ||
      (currency && value >= 0 && P.adjustment.test(before))
    )
      continue;
    found.push({ value, template: `${before}@${after}`, text: match[0] });
  }
  return found;
}

export function containsMoney(quote: string, amountCents: number): boolean {
  const text = compact(quote).toLowerCase();
  if (text.length > 300 || P.unsafe.test(text) || P.foreign.test(text)) return false;
  return text
    .split(/ \+ | = /)
    .some((part) => tokens(part, true).some((token) => token.value === amountCents));
}

export function containsMeasure(quote: string, value: number): boolean {
  return tokens(compact(quote).toLowerCase(), false).some((token) => token.value === value);
}
