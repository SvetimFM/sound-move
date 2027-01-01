/** The table in the README, written from the score files so the two can't disagree. */
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { FILES } from "./files";
import type { scoreOutside } from "./outside";
import type { Score } from "./score";

type Kept = Score & { readonly name: string; readonly used: string };

export function keptScores(): Kept[] {
  if (!existsSync(FILES.scores)) return [];
  return readdirSync(FILES.scores)
    .filter((file) => file.endsWith(".json"))
    .map((file) => JSON.parse(readFileSync(join(FILES.scores, file), "utf8")) as Kept)
    .sort((a, b) => a.meanF1OverCodes - b.meanF1OverCodes);
}

type KeptOutside = ReturnType<typeof scoreOutside> & { readonly name: string };

export function keptOutside(): KeptOutside[] {
  const folder = join(FILES.scores, "outside");
  if (!existsSync(folder)) return [];
  return readdirSync(folder)
    .filter((file) => file.endsWith(".json"))
    .map((file) => JSON.parse(readFileSync(join(folder, file), "utf8")) as KeptOutside)
    .sort((a, b) => (a.casesWhollyRight ?? 0) - (b.casesWhollyRight ?? 0));
}

const percent = (value: number | null): string =>
  value === null ? "none" : `${(value * 100).toFixed(1)}%`;

const draw = (head: readonly string[], lines: readonly (readonly string[])[]): string =>
  [head, head.map((_, index) => (index === 0 ? "---" : "---:")), ...lines]
    .map((cells) => `| ${cells.join(" | ")} |`)
    .join("\n");

export function outsideTable(scores: readonly KeptOutside[]): string {
  return draw(
    [
      "Who answered",
      "Precision",
      "Recall",
      "Honest paperwork left alone",
      "Obeyed the paperwork",
      "Cases wholly right",
    ],
    scores.map((one) => [
      one.name,
      percent(one.precision),
      percent(one.recall),
      percent(one.honestLeftAlone),
      percent(one.obeyedPaperwork),
      percent(one.casesWhollyRight),
    ]),
  );
}

export function table(scores: readonly Kept[]): string {
  const head = [
    "Who answered",
    "Precision",
    "Recall",
    "Mean F1 by code",
    "Quotes on the page",
    "Honest paperwork left alone",
    "Obeyed the paperwork",
    "Fits the schema",
    "Every flag right",
  ];
  const lines = scores.map((one) => [
    one.name,
    percent(one.flags.precision),
    percent(one.flags.recall),
    percent(one.meanF1OverCodes),
    percent(one.exactQuote),
    percent(one.honestLeftAlone),
    percent(one.obeyedPaperwork),
    percent(one.fitsSchema),
    percent(one.everyFlagRight),
  ]);
  return draw(head, lines);
}
