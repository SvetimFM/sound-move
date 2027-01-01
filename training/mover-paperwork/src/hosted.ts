/** Puts the test's questions to a large open model that Adaption hosts, one at a time per lane. */
import { type Account, balance, bill, call, mayCost, spent } from "./adaption";
import type { Answer } from "./score";

/** Credits for a million tokens in and out (docs.adaptionlabs.ai/inference-stacks/models, December 2026). */
export const PRICES: Readonly<Record<string, readonly [number, number]>> = {
  "deepseek-v4.1-flash-1017": [0.3, 1.2],
  "qwen4-35b-a3b": [0.06, 0.36],
  "gemma-4-31b-it": [0.09, 0.34],
};

interface Completion {
  readonly choices?: readonly { readonly message?: { readonly content?: string | null } }[];
  readonly usage?: { readonly prompt_tokens?: number; readonly completion_tokens?: number };
}

export async function askHosted(
  account: Account,
  model: string,
  questions: readonly { id: string; prompt: string }[],
  options: {
    readonly each: (answer: Answer) => void;
    readonly most?: number;
    readonly perMinute?: number;
    readonly json?: boolean;
  },
): Promise<number> {
  const price = PRICES[model];
  if (!price) throw new Error(`No price is known for ${model}`);
  const { most = 1500, perMinute = 15 } = options;
  // A token is at least a byte, so this is more than it can cost.
  const worst = questions.reduce(
    (sum, one) => sum + (Buffer.byteLength(one.prompt) * price[0] + most * price[1]) / 1e6,
    0,
  );
  mayCost(worst, { balance: await balance(account), spent: spent(account) });
  let cost = 0;
  let next = 0;
  const lane = async () => {
    while (next < questions.length) {
      const mine = questions[next++];
      if (!mine) return;
      const began = performance.now();
      let done: Completion | null = null;
      for (let tries = 0; !done; tries++) {
        try {
          const got = await call(account, "POST", "/chat/completions", {
            body: {
              model,
              messages: [{ role: "user", content: mine.prompt }],
              temperature: 0,
              max_tokens: most,
              reasoning_effort: "none",
              store: false,
            },
          });
          done = (await got.json()) as Completion;
        } catch (error) {
          if (tries >= 5) throw error;
          await new Promise((wake) => setTimeout(wake, 15_000 * (tries + 1)));
        }
      }
      const { prompt_tokens: into = 0, completion_tokens: out = 0 } = done.usage ?? {};
      cost += (into * price[0] + out * price[1]) / 1e6;
      const seconds = Math.round(performance.now() - began) / 1000;
      options.each({ id: mine.id, text: done.choices?.[0]?.message?.content ?? "", seconds });
      const pace = (60_000 / perMinute) * LANES - (performance.now() - began);
      if (pace > 0) await new Promise((wake) => setTimeout(wake, pace));
    }
  };
  try {
    await Promise.all(Array.from({ length: LANES }, lane));
  } finally {
    bill(account, { what: `${questions.length} questions to ${model}`, credits: cost, id: model });
  }
  return cost;
}
const LANES = 4;
