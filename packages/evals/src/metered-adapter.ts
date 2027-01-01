/**
 * What a live comparison needs around a provider: stay under its rate limit without the wait
 * counting against anything, and keep the numbers a report has to show. Used by run-command.ts
 * for real providers only. Nothing here sees or keeps a prompt, an answer or a key.
 */
import type {
  Attempt,
  Effort,
  ModelAdapter,
  ModelRequest,
  ModelResponse,
  RunDeps,
  TaskDefinition,
  TaskResult,
} from "@homer/ai";
import { AdapterError, ASSUMED_MICRO_USD_PER_CREDIT, runTask } from "@homer/ai";

const MINUTE = 60_000;

/** How often to ask again after "too many requests". The limit belongs to the key, so somebody
 * else's traffic can use it up, and that says nothing about the model being compared. */
const LIMITED_TRIES = 20;
const LIMITED_PAUSE = MINUTE / 2;

interface Clock {
  now(): number;
  sleep(ms: number): Promise<void>;
}
const realClock: Clock = {
  now: () => Date.now(),
  sleep: (ms) => new Promise((resolve) => setTimeout(resolve, ms)),
};

interface Tally {
  /** How long each finished answer took, failed ones included. */
  waits: number[];
  started: number;
  limited: number;
  calls: number;
  inputTokens: number;
  outputTokens: number;
  costMicroUsd: number;
  errors: Map<string, number>;
}

/** One row per model and effort: thinking changes the time, the price and the answer. */
const named = ({ model, effort }: { model: string; effort?: Effort }): string =>
  effort ? `${model}@${effort}` : model;

export class MeteredAdapter implements ModelAdapter {
  readonly id: string;
  readonly allowedPrivacy: ModelAdapter["allowedPrivacy"];
  readonly #inner: ModelAdapter;
  readonly #perMinute: number;
  readonly #clock: Clock;
  readonly #progress: (line: string) => void;
  readonly #tallies = new Map<string, Tally>();
  #recent: number[] = [];
  #turns: Promise<void> = Promise.resolve();

  constructor(
    inner: ModelAdapter,
    perMinute: number,
    clock: Clock = realClock,
    progress: (line: string) => void = () => {},
  ) {
    this.id = inner.id;
    this.allowedPrivacy = inner.allowedPrivacy;
    this.#inner = inner;
    this.#perMinute = perMinute;
    this.#clock = clock;
    this.#progress = progress;
  }

  /** Resolves when one more call fits in the last minute, first come first served. It runs before
   * `runTask` starts its own clock, so a wait never eats a task's time budget. */
  private turn(): Promise<void> {
    const mine = this.#turns.then(async () => {
      for (;;) {
        const now = this.#clock.now();
        this.#recent = this.#recent.filter((at) => now - at < MINUTE);
        const last = this.#recent.at(-1);
        const oldest = this.#recent[0];
        // Spread evenly, and never more than the limit when repairs have used some of it.
        const spaced = last === undefined ? 0 : last + MINUTE / this.#perMinute - now;
        const full =
          oldest !== undefined && this.#recent.length >= this.#perMinute
            ? oldest + MINUTE - now
            : 0;
        const wait = Math.max(spaced, full);
        if (wait <= 0) break;
        await this.#clock.sleep(wait);
      }
    });
    this.#turns = mine.then(() => {
      this.#recent.push(this.#clock.now());
    });
    return mine;
  }

  #tally(model: string): Tally {
    const existing = this.#tallies.get(model);
    if (existing) return existing;
    const created: Tally = {
      waits: [],
      started: 0,
      limited: 0,
      calls: 0,
      inputTokens: 0,
      outputTokens: 0,
      costMicroUsd: 0,
      errors: new Map(),
    };
    this.#tallies.set(model, created);
    return created;
  }

  async generate(
    request: ModelRequest & { model: string; effort?: Effort; signal?: AbortSignal },
  ): Promise<ModelResponse> {
    const tally = this.#tally(named(request));
    tally.calls += 1;
    // The first call of an answer used its turn. A repair takes one from whoever comes next.
    if (tally.calls > tally.started) this.#recent.push(this.#clock.now());
    try {
      const response = await this.#inner.generate(request);
      tally.inputTokens += response.inputTokens;
      tally.outputTokens += response.outputTokens;
      tally.costMicroUsd += response.costMicroUsd;
      return response;
    } catch (error) {
      const partial = error instanceof AdapterError ? error.partialCost : undefined;
      tally.inputTokens += partial?.inputTokens ?? 0;
      tally.outputTokens += partial?.outputTokens ?? 0;
      tally.costMicroUsd += partial?.costMicroUsd ?? 0;
      const reason = error instanceof AdapterError ? error.message : "stopped";
      if (/\b429\b/.test(reason)) tally.limited += 1;
      tally.errors.set(reason, (tally.errors.get(reason) ?? 0) + 1);
      throw error;
    }
  }

  /** Runs one answer when it is its turn, and records how long a person would have waited for
   * it: repairs and failures included, any queue for the rate limit left out. An answer stopped by
   * the rate limit is asked for again, since it was never the model's answer. */
  async timed<T extends { readonly attempts: readonly Attempt[] }>(
    model: string,
    answer: () => Promise<T>,
  ): Promise<T> {
    const tally = this.#tally(model);
    for (let tries = 1; ; tries++) {
      await this.turn();
      // Counted from the calls already made, so an answer that never called can't hide a repair.
      tally.started = tally.calls + 1;
      const limitedBefore = tally.limited;
      const startedAt = this.#clock.now();
      try {
        const result = await answer();
        tally.waits.push(result.attempts.reduce((sum, a) => sum + a.latencyMs, 0));
        this.#progress(`${model}: ${tally.waits.length} answered, ${tally.limited} rate limited`);
        return result;
      } catch (error) {
        if (tally.limited > limitedBefore && tries < LIMITED_TRIES) {
          await this.#clock.sleep(LIMITED_PAUSE);
          continue;
        }
        tally.waits.push(this.#clock.now() - startedAt);
        this.#progress(`${model}: ${tally.waits.length} answered, the last one failed`);
        throw error;
      }
    }
  }

  rows(): { model: string; tally: Tally }[] {
    return [...this.#tallies].map(([model, tally]) => ({ model, tally }));
  }
}

/** `runTask` for an eval: paced and timed for a real provider, unchanged for a scripted one. */
export async function runEvalTask<I, O>(
  task: TaskDefinition<I, O>,
  input: I,
  deps: RunDeps,
): Promise<TaskResult<O>> {
  const candidate = deps.router[task.name]?.[0];
  const adapter = candidate ? deps.adapters[candidate.adapter] : undefined;
  if (!candidate || !(adapter instanceof MeteredAdapter)) return runTask(task, input, deps);
  return adapter.timed(named(candidate), () => runTask(task, input, deps));
}

function median(values: readonly number[]): number {
  const sorted = [...values].sort((a, b) => a - b);
  const middle = Math.floor(sorted.length / 2);
  const high = sorted[middle] ?? 0;
  return sorted.length % 2 ? high : ((sorted[middle - 1] ?? 0) + high) / 2;
}

/** The part of a live report every task shares: what the calls took and cost. */
export function renderCalls(adapters: Readonly<Record<string, ModelAdapter>>): string {
  const metered = Object.values(adapters).filter((a) => a instanceof MeteredAdapter);
  if (metered.length === 0) return "";
  const lines = [
    "",
    "## Calls",
    "",
    "Median and longest wait are per answer, with any repair included and time spent queueing for the rate limit left out. An answer stopped by the rate limit (429) was asked for again. Adaption bills in credits. Its price per credit isn't published, so the micro-USD figures above assume a high one (`ASSUMED_MICRO_USD_PER_CREDIT`).",
    "",
    "| Adapter | Model | Answers | Calls | Median wait (s) | Longest (s) | Tokens in | Tokens out | Credits | Provider errors |",
    "|---|---|---|---|---|---|---|---|---|---|",
  ];
  for (const adapter of metered) {
    for (const { model, tally } of adapter.rows()) {
      const errors = [...tally.errors].map(([reason, count]) => `${count} x ${reason}`).join("; ");
      const credits =
        adapter.id === "adaption"
          ? (tally.costMicroUsd / ASSUMED_MICRO_USD_PER_CREDIT).toFixed(5)
          : "n/a";
      lines.push(
        `| ${adapter.id} | ${model} | ${tally.waits.length} | ${tally.calls} | ${(median(tally.waits) / 1000).toFixed(1)} | ${(Math.max(0, ...tally.waits) / 1000).toFixed(1)} | ${tally.inputTokens} | ${tally.outputTokens} | ${credits} | ${errors.replaceAll("|", "/") || "none"} |`,
      );
    }
  }
  return `${lines.join("\n")}\n`;
}
