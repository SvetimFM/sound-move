import type { QuoteInventoryItem } from "@homer/contracts";
import * as P from "../count-patterns";
import { redactClassE } from "../redact-class-e";

// The generic span check establishes presence. A goods count also needs
// its own complete row. Never borrow digits from another item, a price,
// dimensions, the quote number or the preceding part of a sentence.
const pattern = (value: string) => new RegExp(value, "iu");
const formats = [
  [pattern(P.start), 1, 2],
  [pattern(P.end), 2, 1],
  [pattern(P.marked), 1, 2],
  [pattern(P.markedEnd), 2, 1],
  [pattern(P.boxes), 1, 2],
] as const;
const invalid = pattern(P.invalid),
  stop = pattern(P.stop),
  compound = pattern(P.compound),
  name = pattern(P.name);
const hold = pattern(P.hold),
  backward = pattern(P.backward),
  heading = pattern(P.heading),
  countOnly = pattern(P.countOnly),
  countLabel = pattern(P.countLabel);
const singular = new Map(Object.entries(P.singular));
const compact = (s: string) =>
  s
    .normalize("NFC")
    .replace(/[ \u00a0\t\u2007\u202f]+/gu, " ")
    .replace(/^ | $/gu, "");
function key(label: string) {
  const parts = label.toLowerCase().split(" ");
  const last = parts.at(-1) ?? "";
  parts[parts.length - 1] = singular.get(last) ?? last;
  return P.cartons.includes(label.toLowerCase()) ? "\u0000" : parts.join(" ");
}
type PrintedRow = { page: number; text: string; label: string; count: number; held: boolean };
function read(text: string, page: number, held: boolean): PrintedRow | null {
  if (text.length > 300 || invalid.test(text)) return null;
  for (const [form, numberIndex, nameIndex] of formats) {
    const match = form.exec(text);
    if (!match) continue;
    const label = match[nameIndex] ?? "",
      count = Number(match[numberIndex]);
    if (
      label.length > 200 ||
      !name.test(label) ||
      stop.test(label) ||
      compound.test(label) ||
      count > (P.cartons.includes(label.toLowerCase()) ? 100000 : 10000) ||
      redactClassE(text) !== text
    )
      return null;
    return { page, text, label, count, held };
  }
  return null;
}
function pageIndex(pages: ReadonlyArray<{ page: number; text: string }>) {
  const index = new Map<string, PrintedRow | null>();
  let loose: string | undefined;
  let detached = false;
  let held = false,
    previous: PrintedRow | null = null;
  for (const page of pages) {
    for (const raw of page.text.split(/\r\n|[\n\r\u0085\u2028\u2029]/u)) {
      const text = compact(raw);
      if (!text) continue;
      if (hold.test(text)) {
        held = true;
        if (previous && backward.test(text)) previous.held = true;
      } else if (heading.test(text)) held = false;
      previous = read(text, page.page, held);
      if (!previous) {
        if (countOnly.test(text)) {
          if (loose) index.set(key(loose), null);
          loose = undefined;
          detached = true;
        } else {
          const label = text.length <= 230 ? countLabel.exec(text)?.[1] : undefined;
          loose =
            label &&
            name.test(label) &&
            !invalid.test(label) &&
            !stop.test(label) &&
            !compound.test(label)
              ? label
              : undefined;
          if (loose && (held || detached)) index.set(key(loose), null);
          detached = false;
        }
        continue;
      }
      loose = undefined;
      detached = false;
      const k = key(previous.label);
      index.set(k, index.has(k) ? null : previous);
    }
  }
  return index;
}
export function inventoryCitations(
  rows: readonly QuoteInventoryItem[],
  pages: ReadonlyArray<{ page: number; text: string }>,
): boolean[] {
  if (rows.length === 0) return [];
  if (rows.length > 500 || pages.length > 1000 || pages.some((p, i) => p.page !== i + 1))
    return rows.map(() => false);
  const index = pageIndex(pages),
    seen = new Set<string>(),
    duplicate = new Set<string>();
  const keys = rows.map((r) => {
    const k = key(compact(r.description));
    if (seen.has(k)) duplicate.add(k);
    seen.add(k);
    return k;
  });
  return rows.map((r, i) => {
    const k = keys[i] ?? "";
    const row = index.get(k);
    if (!row || row.held || !r.span || duplicate.has(k)) return false;
    return (
      row.page === r.span.page &&
      row.text === compact(r.span.quote) &&
      row.count === r.quantity &&
      row.label.toLowerCase() === compact(r.description).toLowerCase()
    );
  });
}
