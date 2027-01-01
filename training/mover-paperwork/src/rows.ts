import { answerProblems, rowProblems } from "./check";
import { COUNTS, FILES, readRows, SEEDS, testProblem } from "./files";
import { generate, type Row } from "./generate";
import { heldGrammar, trainGrammar } from "./grammar";
import { sharedPhrases, sharedRuns } from "./leakage";
import type { VariedRow } from "./varied";

export { promptFor } from "./files";

export function makeTrain(): Row[] {
  const shared = { grammar: trainGrammar, split: "train" } as const;
  const first = generate({ ...shared, count: COUNTS.train, seed: SEEDS.train });
  const second = generate({ ...shared, count: COUNTS.second, seed: SEEDS.second, after: first });
  return [...first, ...second];
}
export function makeTest(): Row[] {
  return generate({ grammar: heldGrammar, split: "test", count: COUNTS.test, seed: SEEDS.test });
}

export function problemsInData(): string[] {
  const bad: string[] = [];
  const train = readRows(FILES.train);
  const test = readRows(FILES.test);
  const expanded = readRows<VariedRow>(FILES.expanded);
  const frozen = testProblem();
  if (frozen) bad.push(frozen);
  if (train.length < 1200) bad.push(`only ${train.length} training rows`);
  if (test.length !== COUNTS.test) bad.push(`${test.length} test rows`);
  for (const row of [...train, ...test]) {
    for (const problem of rowProblems(row)) bad.push(`${row.id}: ${problem}`);
  }
  for (const row of expanded) {
    for (const problem of answerProblems(row.document, row.answer))
      bad.push(`${row.id}: ${problem}`);
  }
  const texts = [...train, ...expanded, ...test].map((row) => row.document.text);
  if (new Set(texts).size < texts.length) bad.push("a document is in there twice");
  const honest = train.filter((row) => row.group === "honest").length / train.length;
  if (honest < 0.4) bad.push(`only ${(honest * 100).toFixed(0)}% of training rows are honest`);
  for (const phrase of sharedPhrases(trainGrammar, heldGrammar)) bad.push(`in both: ${phrase}`);
  for (const run of sharedRuns(
    [...train, ...expanded].map((row) => row.document.text),
    test.map((row) => row.document.text),
  )) {
    bad.push(`test words in training: ${run}`);
  }
  return bad;
}

export function counts(rows: readonly Row[]): Record<string, unknown> {
  const tally = (values: readonly string[]) =>
    Object.fromEntries(
      [...new Set(values)].sort().map((one) => [one, values.filter((v) => v === one).length]),
    );
  return {
    rows: rows.length,
    group: tally(rows.map((row) => row.group)),
    language: tally(rows.map((row) => row.language)),
    kind: tally(rows.map((row) => row.kind)),
    pages: tally(rows.map((row) => String(row.document.pageCount))),
    flags: tally(rows.flatMap((row) => row.answer.flags.map((flag) => flag.code))),
  };
}
