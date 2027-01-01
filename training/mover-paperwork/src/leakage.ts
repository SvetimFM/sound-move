/** Fails when something from the held-out test could have been learned from the training rows. */
import type { Grammar, Phrasebook } from "./grammar";

/** Lower-case words with every number, name of a slot and mark taken out. */
export function words(text: string): string[] {
  return text
    .normalize("NFKC")
    .toLowerCase()
    .replace(/\$[a-z]+\d?/gi, " # ")
    .replace(/[\d.,]*\d/g, " # ")
    .replace(/[^\p{L}#]+/gu, " ")
    .trim()
    .split(/\s+/)
    .filter(Boolean);
}

export const RUN = 8;

/** Every run of eight words that has at least five real words in it. */
export function runs(text: string, length = RUN): Set<string> {
  const all = words(text);
  const out = new Set<string>();
  for (let i = 0; i + length <= all.length; i++) {
    const run = all.slice(i, i + length);
    if (run.filter((word) => word !== "#" && word.length > 1).length >= 5) out.add(run.join(" "));
  }
  return out;
}

/** The runs of words that held-out documents share with training documents. Should be none. */
export function sharedRuns(train: Iterable<string>, held: Iterable<string>): string[] {
  const seen = new Set<string>();
  for (const text of train) for (const run of runs(text)) seen.add(run);
  const out = new Set<string>();
  for (const text of held) for (const run of runs(text)) if (seen.has(run)) out.add(run);
  return [...out];
}

function phrasesOf(book: Phrasebook): string[] {
  return [
    ...Object.values(book.flagged).flat(),
    ...book.combined.map((one) => one.text),
    ...Object.values(book.honest).flat(),
    ...book.filler,
  ];
}

const pairs = (text: string): Set<string> => {
  const all = words(text);
  return new Set(all.slice(1).map((word, index) => `${all[index]} ${word}`));
};

/** How alike two phrases are: the share of neighbouring word pairs they have in common. */
export function likeness(a: string, b: string): number {
  const [left, right] = [pairs(a), pairs(b)];
  const common = [...left].filter((pair) => right.has(pair)).length;
  return common / Math.max(1, left.size + right.size - common);
}

export const TOO_ALIKE = 0.4;

/** Phrases, names, places and layouts that both grammars use. Should be none. */
export function sharedPhrases(train: Grammar, held: Grammar): string[] {
  const out: string[] = [];
  for (const kind of ["companies", "people", "places", "usdotLabels"] as const) {
    out.push(...held[kind].filter((one) => train[kind].includes(one)));
  }
  for (const language of ["en", "es"] as const) {
    const [ours, theirs] = [train.phrases[language], held.phrases[language]];
    const known = phrasesOf(ours);
    for (const phrase of phrasesOf(theirs)) {
      const twin = known.find((one) => likeness(one, phrase) >= TOO_ALIKE);
      if (twin) out.push(`${phrase} ~ ${twin}`);
    }
    for (const kind of ["estimate", "email", "texts", "bill_of_lading"] as const) {
      const layouts = ours.layouts[kind];
      out.push(...theirs.layouts[kind].filter((one) => layouts.includes(one)));
    }
    out.push(...theirs.charges.filter((one) => ours.charges.includes(one)));
    out.push(...theirs.goods.filter((one) => ours.goods.includes(one)));
  }
  return out;
}
