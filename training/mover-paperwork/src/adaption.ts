/**
 * Sends the training rows to Adaption, has it vary some of them (Adaptive Data), trains the small
 * model (AutoScientist) and brings the result back. The way of talking to the service follows the
 * client in Sweet Walk (model/adaption.mjs), the same authors' other project.
 *
 * The key is read from a file at the moment of use and never printed. Every start that can cost
 * something is estimated first where Adaption gives estimates, checked against a cap and a floor,
 * and written to a ledger outside the repo.
 */
import {
  appendFileSync,
  existsSync,
  mkdirSync,
  readFileSync,
  statSync,
  writeFileSync,
} from "node:fs";
import { dirname, join } from "node:path";
import { sha256 } from "./files";

export const API = "https://api.prod.adaptionlabs.ai/api/v1";
/** The most this dataset's work may cost in all, and what the account must always keep. */
export const LIMITS = { spend: 200, floor: 600 } as const;
export const STUDENT = "Qwen/Qwen3.5-9B";

export interface Account {
  /** File with the key, readable by its owner only. */
  readonly keyFile: string;
  /** Folder for the ledger, the notes about runs and downloads. Never inside the repo. */
  readonly folder: string;
}

export function accountFromEnv(env: NodeJS.ProcessEnv = process.env): Account {
  const { ADAPTION_KEY_FILE: keyFile, ADAPTION_FOLDER: folder } = env;
  if (!keyFile || !folder) {
    throw new Error("Set ADAPTION_KEY_FILE (a file only you can read) and ADAPTION_FOLDER");
  }
  return { keyFile, folder };
}

function readKey(file: string): string {
  if (!existsSync(file)) throw new Error("There is no key file at ADAPTION_KEY_FILE");
  if (statSync(file).mode & 0o077) throw new Error("Others can read the key file. chmod 600 it.");
  const key = readFileSync(file, "utf8").trim();
  if (!/^[\w-]{16,200}$/.test(key)) throw new Error("The key file doesn't hold a key");
  return key;
}

interface CallOptions {
  readonly body?: unknown;
  readonly send?: typeof fetch;
}

/** One request. A failure says what went wrong with the key taken out. */
export async function call(
  account: Account,
  method: "GET" | "POST",
  path: string,
  { body, send = fetch }: CallOptions = {},
): Promise<Response> {
  const key = readKey(account.keyFile);
  const hide = (text: string) => text.replaceAll(key, "[key]").slice(0, 400);
  let response: Response;
  try {
    response = await send(API + path, {
      method,
      redirect: "error",
      signal: AbortSignal.timeout(180_000),
      headers: {
        authorization: `Bearer ${key}`,
        "user-agent": "dataset-client",
        ...(body === undefined ? {} : { "content-type": "application/json" }),
      },
      ...(body === undefined ? {} : { body: JSON.stringify(body) }),
    });
  } catch (error) {
    throw new Error(
      hide(`${method} ${path}: ${error instanceof Error ? error.message : "failed"}`),
    );
  }
  if (!response.ok) {
    throw new Error(
      hide(`${method} ${path} answered ${response.status}: ${await response.text()}`),
    );
  }
  return response;
}

const json = async <T>(...request: Parameters<typeof call>): Promise<T> =>
  (await (await call(...request)).json()) as T;

// The ledger.

interface Bill {
  readonly when: string;
  readonly what: string;
  readonly credits: number;
  readonly id: string;
}
const ledgerFile = (account: Account) => join(account.folder, "credits.jsonl");

export function spent(account: Account): number {
  if (!existsSync(ledgerFile(account))) return 0;
  return readFileSync(ledgerFile(account), "utf8")
    .split("\n")
    .filter(Boolean)
    .reduce((sum, line) => sum + (JSON.parse(line) as Bill).credits, 0);
}

export function bill(account: Account, entry: Omit<Bill, "when">): void {
  mkdirSync(account.folder, { recursive: true });
  const line: Bill = { when: new Date().toISOString(), ...entry };
  appendFileSync(ledgerFile(account), `${JSON.stringify(line)}\n`);
}

/** Refuses anything that could pass the cap or take the account under its floor. */
export function mayCost(credits: number, state: { balance: number; spent: number }): void {
  if (!Number.isFinite(credits) || credits < 0) throw new Error("Nobody knows what this costs");
  if (state.spent + credits > LIMITS.spend) {
    throw new Error(`This could bring the total to ${state.spent + credits} of ${LIMITS.spend}`);
  }
  if (state.balance - credits < LIMITS.floor) {
    throw new Error(`This could leave ${state.balance - credits} credits, under ${LIMITS.floor}`);
  }
}

/** Asking the price of rows nobody makes is free, and it is what tells the balance. */
export async function balance(account: Account): Promise<number> {
  const quote = await json<{ available_credits?: number }>(account, "POST", "/datasets/invent", {
    body: { dataset_prompt: "Short tips about packing boxes.", rows: 100, estimate: true },
  });
  if (typeof quote.available_credits !== "number") throw new Error("The balance isn't known");
  return quote.available_credits;
}

// Notes, so a command that is run twice picks up what the first one started.

export type Notes = Record<string, string | number | null | Record<string, unknown>>;
const notesFile = (account: Account) => join(account.folder, "notes.json");
export function notes(account: Account): Notes {
  return existsSync(notesFile(account))
    ? (JSON.parse(readFileSync(notesFile(account), "utf8")) as Notes)
    : {};
}
export function note(account: Account, more: Notes): void {
  mkdirSync(account.folder, { recursive: true });
  writeFileSync(notesFile(account), `${JSON.stringify({ ...notes(account), ...more }, null, 2)}\n`);
}

// Datasets.

export interface Pair {
  readonly prompt: string;
  readonly completion: string;
}

export async function upload(account: Account, name: string, pairs: readonly Pair[]) {
  const file = Buffer.from(pairs.map((pair) => `${JSON.stringify(pair)}\n`).join(""));
  const hash = sha256(file);
  const made = await json<{
    dataset_id: string;
    upload_instructions: { url: string };
  }>(account, "POST", "/datasets", {
    body: {
      source: {
        name: `${name}-${hash.slice(0, 12)}`,
        file_format: "jsonl",
        processing_mode: "raw",
        column_mapping: { prompt: "prompt", completion: "completion" },
      },
    },
  });
  const { url } = made.upload_instructions;
  if (!url.startsWith("https://")) throw new Error("The upload address isn't https");
  // The address is good for this one file, so the key stays out of it.
  const put = await fetch(url, { method: "PUT", body: file });
  if (!put.ok) throw new Error(`The upload answered ${put.status}`);
  await call(account, "POST", `/datasets/${made.dataset_id}/upload/complete`, {
    body: { file_size_bytes: file.length, sha256: hash },
  });
  return { dataset: made.dataset_id, sha256: hash, rows: pairs.length };
}

export interface DatasetStatus {
  readonly status: string;
  readonly row_count?: number | null;
  readonly error_data?: { message?: string } | null;
}
export const datasetStatus = (account: Account, id: string) =>
  json<DatasetStatus>(account, "GET", `/datasets/${id}/status`);

export async function datasetReady(account: Account, id: string): Promise<DatasetStatus> {
  for (;;) {
    const state = await datasetStatus(account, id);
    if (!["pending", "running"].includes(state.status)) return state;
    await new Promise((done) => setTimeout(done, 15_000));
  }
}

/** What `rows` more rows in the style of ours would cost, without making them. */
export async function similarPrice(account: Account, dataset: string, rows: number) {
  const quote = await json<{ estimated_credits_consumed?: number }>(
    account,
    "POST",
    `/datasets/${dataset}/augment`,
    { body: { similar_rows: rows, estimate: true } },
  );
  return Number(quote.estimated_credits_consumed ?? Number.NaN);
}

export async function makeSimilar(account: Account, dataset: string, rows: number) {
  const price = await similarPrice(account, dataset, rows);
  mayCost(price, { balance: await balance(account), spent: spent(account) });
  const made = await json<{ dataset_id: string }>(account, "POST", `/datasets/${dataset}/augment`, {
    body: { similar_rows: rows, idempotency_key: `mover-${dataset}-${rows}` },
  });
  bill(account, { what: `${rows} similar rows`, credits: price, id: made.dataset_id });
  return { dataset: made.dataset_id, price };
}

export async function download(
  account: Account,
  dataset: string,
): Promise<Record<string, unknown>[]> {
  const got = await call(account, "GET", `/datasets/${dataset}/download?fileFormat=jsonl`);
  return (await got.text())
    .split("\n")
    .filter(Boolean)
    .map((line) => JSON.parse(line) as Record<string, unknown>);
}

// Training.

export interface Run {
  readonly id: string;
  readonly model: string;
  readonly status: string;
  readonly iterations_completed?: number;
  readonly max_iterations?: number;
  readonly best_win_rate?: number | null;
  readonly best_hyperparams?: Record<string, unknown> | null;
  readonly download_available?: boolean;
  readonly error?: string | null;
  readonly created_at?: string;
  readonly completed_at?: string | null;
}

export const recommended = (account: Account, dataset: string, model: string) =>
  json<{ hyperparams?: Record<string, unknown> }>(
    account,
    "POST",
    "/autoscientist/recommend-hyperparams",
    { body: { dataset_id: dataset, model } },
  );

/** Starts one training. Adaption gives no price beforehand, so `ceiling` is counted as spent. */
export async function train(
  account: Account,
  options: {
    readonly dataset: string;
    readonly model: string;
    readonly ceiling: number;
    readonly iterations: number;
    readonly hyperparams?: Record<string, unknown>;
    readonly key: string;
  },
): Promise<Run> {
  mayCost(options.ceiling, { balance: await balance(account), spent: spent(account) });
  const run = await json<Run>(account, "POST", "/autoscientist", {
    body: {
      dataset_id: options.dataset,
      model: options.model,
      training_method: "instruction",
      data_format: "chat",
      max_iterations: options.iterations,
      ...(options.hyperparams ? { hyperparams: options.hyperparams } : {}),
      idempotency_key: options.key,
    },
  });
  bill(account, {
    what: `training ${options.model}, at most`,
    credits: options.ceiling,
    id: run.id,
  });
  return run;
}

export const getRun = (account: Account, id: string) =>
  json<Run>(account, "GET", `/autoscientist/${id}`);

export async function fetchModel(account: Account, id: string, to: string): Promise<number> {
  const got = await call(account, "GET", `/autoscientist/${id}/download`);
  const body = Buffer.from(await got.arrayBuffer());
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, body);
  return body.length;
}
