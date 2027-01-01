import type { ModelAdapter, TaskDefinition } from "@homer/ai";
import { AdapterError, FakeAdapter } from "@homer/ai";
import { describe, expect, it } from "vitest";
import { MeteredAdapter, renderCalls, runEvalTask } from "../src/metered-adapter";

const task: TaskDefinition<string, { kind: string; confidence: number }> = {
  name: "classify_document",
  version: "1",
  outputSchema: "ClassifyDocumentOutput",
  privacy: "H",
  buildRequest: (prompt) => ({ prompt, maxOutputTokens: 10 }),
};
const good = JSON.stringify({ kind: "quote", confidence: 0.9 });

/** Time that only moves when somebody waits. Each call takes two seconds of it. */
function setup(perMinute: number, answers: (string | AdapterError)[]) {
  const clock = {
    at: 0,
    now: () => clock.at,
    async sleep(ms: number) {
      clock.at += ms;
    },
  };
  const calledAt: number[] = [];
  const provider: ModelAdapter = {
    id: "adaption",
    allowedPrivacy: ["A", "H", "S"],
    async generate() {
      calledAt.push(clock.at);
      clock.at += 2000;
      const next = answers.shift() ?? good;
      if (next instanceof AdapterError) throw next;
      return {
        outputText: next,
        inputTokens: 100,
        outputTokens: 10,
        costMicroUsd: 50,
        latencyMs: 2000,
      };
    },
  };
  const metered = new MeteredAdapter(provider, perMinute, clock);
  const run = () =>
    runEvalTask(task, "a document that says SECRET WORDS", {
      adapters: { adaption: metered },
      router: { classify_document: [{ adapter: "adaption", model: "one" }] },
    });
  return { calledAt, metered, run };
}

describe("MeteredAdapter", () => {
  it("spreads calls over the minute and never goes over the limit", async () => {
    const { calledAt, run } = setup(6, []);
    for (let i = 0; i < 14; i++) await run();
    for (const at of calledAt) {
      expect(calledAt.filter((other) => other >= at && other < at + 60_000).length).toBeLessThan(7);
    }
    expect((calledAt[1] ?? 0) - (calledAt[0] ?? 0)).toBe(10_000);
  });

  it("counts a repair against the limit", async () => {
    const { calledAt, run } = setup(3, ["not json", good, "not json", good]);
    for (let i = 0; i < 4; i++) await run();
    expect(calledAt).toHaveLength(6);
    for (const at of calledAt) {
      const inMinute = calledAt.filter((other) => other >= at && other < at + 60_000).length;
      // A repair can't wait: the task's own clock is running. The next answer waits for both.
      expect(inMinute).toBeLessThanOrEqual(4);
    }
  });

  it("reports the wait per answer with repairs in it and the queue left out", async () => {
    const { metered, run } = setup(6, [good, "not json", good, good]);
    for (let i = 0; i < 3; i++) await run();
    const text = renderCalls({ adaption: metered });
    // Three answers of 2, 4 and 2 seconds from four calls. 200 micro-USD is 0.0001 credits.
    expect(text).toContain("| adaption | one | 3 | 4 | 2.0 | 4.0 | 400 | 40 | 0.00010 | none |");
    expect(text).not.toContain("SECRET");
  });

  it("counts a failed call, what it cost and why", async () => {
    const cutOff = new AdapterError("adaption", "the answer was cut off", false, {
      inputTokens: 5,
      outputTokens: 7,
      costMicroUsd: 3,
      latencyMs: 1,
    });
    const { metered, run } = setup(6, [cutOff]);
    await expect(run()).rejects.toThrow();
    expect(metered.rows()[0]?.tally).toMatchObject({ calls: 1, costMicroUsd: 3, outputTokens: 7 });
    expect(renderCalls({ adaption: metered })).toMatch(/1 x .*cut off/);
  });

  it("asks again after the rate limit, and never counts it against the model", async () => {
    const limited = () => new AdapterError("adaption", "rate limited (429, x)", true);
    const { calledAt, metered, run } = setup(60, [limited(), limited(), good]);
    expect((await run()).output.kind).toBe("quote");
    expect(calledAt).toHaveLength(3);
    expect((calledAt[1] ?? 0) - (calledAt[0] ?? 0)).toBeGreaterThanOrEqual(30_000);
    expect(metered.rows()[0]?.tally.waits).toEqual([2000]);
  });

  it("gives up when the limit never lifts, and says why", async () => {
    const limited = Array.from(
      { length: 50 },
      () => new AdapterError("adaption", "rate limited (429, x)", true),
    );
    const { calledAt, metered, run } = setup(60, limited);
    await expect(run()).rejects.toThrow();
    expect(calledAt).toHaveLength(20);
    expect(renderCalls({ adaption: metered })).toContain("20 x");
  });

  it("leaves a scripted run alone", async () => {
    const fake = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["H"],
      script: [{ outputText: good }],
    });
    const result = await runEvalTask(task, "x", {
      adapters: { fake },
      router: { classify_document: [{ adapter: "fake", model: "one" }] },
    });
    expect(result.output.kind).toBe("quote");
    expect(renderCalls({ fake })).toBe("");
  });
});
