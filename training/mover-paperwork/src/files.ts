import { createHash } from "node:crypto";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import type { DocumentText } from "@homer/contracts";
import type { Row } from "./generate";

export const HOME = join(dirname(fileURLToPath(import.meta.url)), "..");
export const FILES = {
  train: join(HOME, "data/train.jsonl"),
  expanded: join(HOME, "data/expanded.jsonl"),
  test: join(HOME, "data/test.jsonl"),
  testHash: join(HOME, "data/test.sha256"),
  instruction: join(HOME, "instruction.md"),
  scores: join(HOME, "scores"),
} as const;

export const SEEDS = {
  train: "sound-move/train/1",
  second: "sound-move/train/2",
  test: "sound-move/test/1",
} as const;
export const COUNTS = { train: 2400, second: 800, test: 200 } as const;

export const sha256 = (body: string | Buffer): string =>
  createHash("sha256").update(body).digest("hex");

export const toLines = (rows: readonly unknown[]): string =>
  rows.map((row) => `${JSON.stringify(row)}\n`).join("");

export function readRows<T = Row>(file: string): T[] {
  if (!existsSync(file)) return [];
  return readFileSync(file, "utf8")
    .split("\n")
    .filter(Boolean)
    .map((line) => JSON.parse(line) as T);
}

/** Why the held-out test can't be trusted, or null when it is the one that was frozen. */
export function testProblem(test = FILES.test, hash = FILES.testHash): string | null {
  if (!existsSync(test) || !existsSync(hash)) return "there is no frozen test yet";
  const frozen = readFileSync(hash, "utf8").split(/\s/)[0];
  return sha256(readFileSync(test)) === frozen
    ? null
    : "data/test.jsonl isn't the file that was frozen";
}

/** What a model is asked, in training and in every score. One message, so any host can take it. */
export function promptFor(document: DocumentText): string {
  const instruction = readFileSync(FILES.instruction, "utf8").trim();
  return `${instruction}\n\n<document>\n${document.text}\n</document>`;
}
