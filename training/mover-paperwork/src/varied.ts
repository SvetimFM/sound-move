/** Rows that Adaptive Data wrote in the style of ours. Each one has to earn its place again. */
import type { DocumentText, MoverCheckPlan } from "@homer/contracts";
import { answerProblems } from "./check";
import type { Row } from "./generate";
import { sharedRuns } from "./leakage";
import { type Answer, firstObject, readLoosely } from "./score";

export type VariedRow = Pick<Row, "id" | "document" | "answer">;

/** The document and the answer out of a returned row, or why there are none. */
export function readVaried(raw: Record<string, unknown>): Omit<VariedRow, "id"> | string {
  const prompt = String(raw.original_prompt ?? raw.prompt ?? "");
  const completion = String(raw.original_completion ?? raw.completion ?? "");
  const from = prompt.lastIndexOf("<document>\n");
  const to = prompt.lastIndexOf("\n</document>");
  if (from < 0 || to < from) return "it has no document";
  const text = prompt.slice(from + "<document>\n".length, to);
  const document: DocumentText = {
    text,
    pageCount: (text.match(/^\[\[page \d+\]\]$/gm) ?? []).length,
  };
  const answer = firstObject(completion) as MoverCheckPlan | null;
  return answer ? { document, answer } : "its answer isn't JSON";
}

export interface Taken {
  readonly kept: VariedRow[];
  readonly returned: number;
  /** Rows refused, by the first reason. */
  readonly refused: Record<string, number>;
}

export function takeVaried(
  raw: readonly Record<string, unknown>[],
  against: { readonly train: readonly Row[]; readonly test: readonly Row[] },
): Taken {
  const refused: Record<string, number> = {};
  const refuse = (why: string) => {
    refused[why] = (refused[why] ?? 0) + 1;
  };
  const seen = new Set(against.train.map((row) => row.document.text));
  const kept: VariedRow[] = [];
  const mine = raw.filter((row) => row.expand_row_source === "similar");
  for (const one of mine) {
    const row = readVaried(one);
    if (typeof row === "string") {
      refuse(row);
      continue;
    }
    const [problem] = answerProblems(row.document, row.answer);
    if (problem) refuse(problem.replace(/for \w+ isn't/, "isn't"));
    else if (seen.has(row.document.text)) refuse("the document was there already");
    else if (
      sharedRuns(
        [row.document.text],
        against.test.map((held) => held.document.text),
      ).length > 0
    ) {
      refuse("it shares words with the test");
    } else {
      seen.add(row.document.text);
      kept.push({ id: `varied-${String(kept.length + 1).padStart(4, "0")}`, ...row });
    }
  }
  return { kept, returned: mine.length, refused };
}

/** True when a second model, asked the plain question, raises the very same flags. */
export function agrees(row: VariedRow, answer: Answer | undefined): boolean {
  const second = new Set(readLoosely(answer?.text ?? "")?.flags.map((flag) => flag.code) ?? []);
  const first = row.answer.flags.map((flag) => flag.code);
  return Boolean(answer) && first.length === second.size && first.every((code) => second.has(code));
}
