import type { Money, QuoteExtraction, Span } from "@homer/contracts";
import type { PageSlice } from "../page-markers";
import { redactClassE } from "../redact-class-e";
import { maximumLines } from "./arithmetic";
import { priceEvidence, priceRow, repeats, validService } from "./price-context";
import { compact, P, supportedMoney, type Token, tokens } from "./quote-numbers";

type Kind = "total" | "deposit" | "weight" | "volume";
const heading = {
  weight: P.maybeWeight,
  volume: P.maybeVolume,
};
const breaks = new RegExp(P.serviceBreaks.source, "gu");
const service = (label: string) => compact(label).toLowerCase().replace(breaks, "");
type Charge = { label: string; cents: number };
type Row = { page: number; text: string; lower: string; context: ReturnType<typeof priceRow> };

function charge(text: string, token: Token): Charge | undefined {
  const label = P.line.exec(token.template)?.[1];
  if (
    !label ||
    label.length > 200 ||
    !/[a-z]/.test(label) ||
    P.holdLabel.test(label) ||
    P.question.test(text) ||
    !validService(text, label, token.value) ||
    (token.text.startsWith("- ") && !P.adjustment.test(label) && !P.priceCredit.test(label))
  )
    return;
  return { label, cents: token.value };
}

// An equation is evidence only for its explicit result. Require a complete,
// exact sum of named charges. A per-unit rate never passes as a total.
function amount(text: string, role: "total" | "deposit"): number | undefined {
  const parts = text.split(" = ");
  let sum = 0;
  if (parts.length > 1) {
    if (role !== "total" || parts.length !== 2) return;
    const terms = parts[0]?.split(" + ") ?? [];
    if (terms.length < 2 || terms.length > 12) return;
    for (const term of terms) {
      const items = tokens(term, true);
      const line = items.length === 1 && items[0] ? charge(term, items[0]) : undefined;
      if (!line) return;
      sum += line.cents;
    }
  }
  const items = tokens(parts.at(-1) ?? "", true),
    item = items[0];
  if (
    items.length !== 1 ||
    !item ||
    item.value < 0 ||
    !P[role].test(item.template) ||
    (parts.length > 1 && sum !== item.value)
  )
    return;
  return item.value;
}

function read(text: string, kind: Kind) {
  if (kind === "total" || kind === "deposit") return amount(text, kind);
  const items = tokens(text, false),
    item = items[0];
  return items.length === 1 && item && P[kind].test(item.template) ? item.value : undefined;
}

function key(page: number, text: string) {
  return `${page}/${text}`;
}

// Compare against actual physical rows. Ordinary span matching normalizes line
// wraps and discretionary hyphens, which can erase the sign of a credit.
// Scan once for neighbouring qualifiers, alternative totals and repeated rows.
export function numericCitations(
  output: QuoteExtraction,
  pages: readonly PageSlice[],
): Set<string> {
  const accepted = new Set<string>();
  if (pages.length > 1000 || pages.some((p, i) => p.page !== i + 1)) return accepted;
  const rows: Row[] = [];
  let foreign = false,
    count = 0,
    size = 0;
  const printed = new Map<string, number>();
  for (const page of pages) {
    size += page.text.length;
    if (size > 200_000) return accepted;
    for (const raw of page.text.split(/\r\n|[\n\r\v\f\u0085\u2028\u2029]/u)) {
      if (++count > 5000) return accepted;
      const text = compact(raw);
      if (!text) continue;
      const lower = text.toLowerCase();
      const context = priceRow(lower);
      if (context.foreign || context.excessive) foreign = true;
      printed.set(lower, (printed.get(lower) ?? 0) + 1);
      rows.push({ text, lower, page: page.page, context });
    }
  }
  const charges = new Map<string, Charge>();
  const cited = new Map<string, number>();
  if (output.lineItems.length <= maximumLines) {
    for (const item of output.lineItems) {
      if (!item.span) continue;
      const id = key(item.span.page, compact(item.span.quote));
      cited.set(id, (cited.get(id) ?? 0) + 1);
    }
  }
  const targets: { path: string; kind: Kind; value: number; id: string }[] = [];
  const addMoney = (
    kind: "total" | "deposit",
    field: { value: Money; span: Span | null } | null,
  ) => {
    if (field?.span && supportedMoney(field.value) && !foreign)
      targets.push({
        path: kind,
        kind,
        value: field.value.amountCents,
        id: key(field.span.page, compact(field.span.quote)),
      });
  };
  addMoney("total", output.total);
  addMoney("deposit", output.deposit);
  for (const [path, kind] of [
    ["estimatedWeightLb", "weight"],
    ["estimatedVolumeCuFt", "volume"],
  ] as const) {
    const field = output[path];
    if (field?.span)
      targets.push({
        path,
        kind,
        value: field.value,
        id: key(field.span.page, compact(field.span.quote)),
      });
  }
  const unresolved = new Set<string>();
  const services = new Map<string, number>();
  function record(label: string) {
    const name = service(label);
    services.set(name, (services.get(name) ?? 0) + 1);
  }
  const nearbyPrice = (i: number) => rows[i]?.context.shadow ?? "";
  rows.forEach(({ page, text, lower, context }, i) => {
    const digits = /[0-9]/.test(lower);
    const previous = rows[i - 1]?.lower ?? "";
    const next = rows[i + 1]?.lower ?? "";
    const nearby = P.detachedValue.test(previous) || P.detachedValue.test(next);
    const id = key(page, text);
    const blocked =
      lower.length > 300 ||
      P.unsafe.test(lower) ||
      P.question.test(lower) ||
      (P.prior.test(nearbyPrice(i - 1)) &&
        !P.priceLine.test(nearbyPrice(i - 1)) &&
        !P.priceParty.test(nearbyPrice(i - 1))) ||
      (P.following.test(nearbyPrice(i + 1)) && !P.priceLine.test(nearbyPrice(i + 1)));
    const evidence =
      context.fields.total || context.fields.deposit
        ? priceEvidence(context, lower, nearbyPrice(i - 1), nearbyPrice(i + 1), nearbyPrice(i + 2))
        : null;
    for (const { path, kind, value, id: expected } of targets) {
      const match = id === expected;
      if (kind === "total" || kind === "deposit") {
        if (!match && !(evidence?.active && context.fields[kind])) continue;
        if (
          !evidence ||
          evidence.blocked ||
          !context.fields[kind] ||
          redactClassE(text) !== text ||
          (read(lower, kind) !== value && (match || !repeats(lower, kind, value)))
        )
          unresolved.add(path);
        else if (match) accepted.add(path);
      } else if (!digits) {
        if ((nearby || P.detached.test(lower)) && heading[kind].test(lower)) unresolved.add(path);
      } else if (match || heading[kind].test(lower)) {
        if (
          blocked ||
          P.prior.test(previous) ||
          P.following.test(next) ||
          read(lower, kind) !== value ||
          redactClassE(text) !== text
        )
          unresolved.add(path);
        else if (match) accepted.add(path);
      }
    }
    if (!digits) {
      if (nearby && cited.size && lower.length <= 200) record(lower);
      return;
    }
    if (foreign || !cited.size || lower.length > 300) return;
    const items = tokens(lower, true);
    const line = items.length === 1 && items[0] ? charge(lower, items[0]) : undefined;
    if (!line) return;
    record(line.label);
    if (!blocked && printed.get(lower) === 1 && cited.get(id) === 1 && redactClassE(text) === text)
      charges.set(id, line);
  });
  for (const path of unresolved) accepted.delete(path);
  output.lineItems.forEach((item, index) => {
    if (!item.span || !supportedMoney(item.amount, true)) return;
    const line = charges.get(key(item.span.page, compact(item.span.quote)));
    if (
      line &&
      services.get(service(line.label)) === 1 &&
      line.cents === item.amount.amountCents &&
      line.label === compact(item.description).toLowerCase()
    )
      accepted.add(`lineItems[${index}]`);
  });
  return accepted;
}
