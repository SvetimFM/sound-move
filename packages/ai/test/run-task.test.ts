import type { Money, VerificationReport } from "@homer/contracts";
import { afterEach, describe, expect, it } from "vitest";
import {
  AdapterError,
  AllCandidatesFailedError,
  PrivacyGateError,
  TaskTimeoutError,
} from "../src/errors";
import { FakeAdapter } from "../src/fake-adapter";
import type { PrivacyClass } from "../src/privacy";
import { runTask } from "../src/run-task";
import type {
  ModelAdapter,
  ModelRequest,
  ModelResponse,
  RouterConfig,
  TaskDefinition,
} from "../src/types";

// A stand-in task used only to exercise runTask's mechanics in this phase, where no real task
// or ai/ output schema exists yet (docs/architecture/ai-layer.md marks the first real tasks
// "Phase 1"). It validates against the real Money schema through the real Ajv setup in
// @homer/contracts - no mocked validator.
interface ExtractInput {
  readonly text: string;
}

const testTask: TaskDefinition<ExtractInput, Money> = {
  name: "test_extract_money",
  version: "1",
  outputSchema: "Money",
  privacy: "A",
  buildRequest: (input): ModelRequest => ({ prompt: `Extract an amount from: ${input.text}` }),
};

const validMoneyJson = JSON.stringify({ amountCents: 500, currency: "USD" });

class ThrowingAdapter implements ModelAdapter {
  readonly id: string;
  readonly allowedPrivacy: readonly PrivacyClass[] = ["A"];
  private readonly error: AdapterError;
  constructor(id: string, error: AdapterError) {
    this.id = id;
    this.error = error;
  }
  async generate(): Promise<ModelResponse> {
    throw this.error;
  }
}

/** Never settles until its signal fires, then rejects - simulating a provider call that is
 * genuinely in flight when the caller's AbortSignal (the task's time budget) fires, to prove
 * cancellation (M1) actually reaches the in-flight call rather than merely racing a timer
 * against an uncancelled promise. */
class HangingAdapter implements ModelAdapter {
  readonly id = "hanging";
  readonly allowedPrivacy: readonly PrivacyClass[] = ["A"];
  async generate(
    request: ModelRequest & { model: string; signal?: AbortSignal },
  ): Promise<ModelResponse> {
    return new Promise((_resolve, reject) => {
      request.signal?.addEventListener("abort", () =>
        reject(new Error("the provider call was aborted")),
      );
    });
  }
}

/** Succeeds on its first call (with a billed ModelResponse, so a real cost gets recorded), then
 * throws `secondError` on every call after that - used to exercise N5's partial-cost carry-over
 * when a *second* (repair) call fails after a billed first call already succeeded. */
class SucceedsThenThrowsAdapter implements ModelAdapter {
  readonly id: string;
  readonly allowedPrivacy: readonly PrivacyClass[] = ["A"];
  private readonly firstResponse: ModelResponse;
  private readonly secondError: AdapterError;
  private calls = 0;
  constructor(id: string, firstResponse: ModelResponse, secondError: AdapterError) {
    this.id = id;
    this.firstResponse = firstResponse;
    this.secondError = secondError;
  }
  async generate(): Promise<ModelResponse> {
    this.calls += 1;
    if (this.calls === 1) return this.firstResponse;
    throw this.secondError;
  }
}

/** Succeeds on its first call (billed), then hangs until its signal fires - the timeout
 * counterpart to SucceedsThenThrowsAdapter, for N5's partial-cost carry-over on a
 * TaskTimeoutError instead of a retryable AdapterError. */
class SucceedsThenHangsAdapter implements ModelAdapter {
  readonly id = "succeeds-then-hangs";
  readonly allowedPrivacy: readonly PrivacyClass[] = ["A"];
  private readonly firstResponse: ModelResponse;
  private calls = 0;
  constructor(firstResponse: ModelResponse) {
    this.firstResponse = firstResponse;
  }
  async generate(
    request: ModelRequest & { model: string; signal?: AbortSignal },
  ): Promise<ModelResponse> {
    this.calls += 1;
    if (this.calls === 1) return this.firstResponse;
    return new Promise((_resolve, reject) => {
      request.signal?.addEventListener("abort", () =>
        reject(new Error("the provider call was aborted")),
      );
    });
  }
}

/** A VerificationReport whose span ratio is 0 for amountCents === 1 (a test-only "bad" marker)
 * and 1 for anything else - used to exercise the verified-span-ratio escalation floor without
 * needing a real document-shaped output. */
function reportFor(amountCents: number): VerificationReport {
  const verified = amountCents !== 1;
  return {
    spans: [
      { factPath: "amountCents", page: 1, quote: "x", verified, reason: verified ? null : "nope" },
    ],
    arithmetic: [],
    dates: [],
  };
}

const reportingTask: TaskDefinition<ExtractInput, Money> = {
  name: "test_reporting_money",
  version: "1",
  outputSchema: "Money",
  privacy: "A",
  buildRequest: (input): ModelRequest => ({ prompt: `Extract: ${input.text}` }),
  buildReport: (output) => reportFor(output.amountCents),
  verifiedSpanRatioFloor: 0.9,
};

const badMoneyJson = JSON.stringify({ amountCents: 1, currency: "USD" });

describe("runTask", () => {
  it("succeeds on the first try", async () => {
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["A"],
      script: [{ outputText: validMoneyJson }],
    });
    const router: RouterConfig = { test_extract_money: [{ adapter: "fake", model: "fake-1" }] };

    const result = await runTask(
      testTask,
      { text: "fifty dollars" },
      { adapters: { fake: adapter }, router },
    );

    expect(result.output).toEqual({ amountCents: 500, currency: "USD" });
    expect(result.attempts).toHaveLength(1);
    expect(result.attempts[0]).toMatchObject({
      adapter: "fake",
      model: "fake-1",
      outcome: "valid",
    });
    expect(adapter.calls).toBe(1);
  });

  it("succeeds after one repair attempt", async () => {
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["A"],
      script: [
        { outputText: JSON.stringify({ amountCents: "not-a-number", currency: "USD" }) },
        { outputText: validMoneyJson },
      ],
    });
    const router: RouterConfig = { test_extract_money: [{ adapter: "fake", model: "fake-1" }] };

    const result = await runTask(
      testTask,
      { text: "fifty dollars" },
      { adapters: { fake: adapter }, router },
    );

    expect(result.output).toEqual({ amountCents: 500, currency: "USD" });
    expect(result.attempts).toHaveLength(1);
    expect(result.attempts[0]?.outcome).toBe("repaired");
    expect(adapter.calls).toBe(2);
  });

  it("escalates to the next candidate when a candidate fails even after repair", async () => {
    const badAdapter = new FakeAdapter({
      id: "bad",
      allowedPrivacy: ["A"],
      script: [{ outputText: "not json" }, { outputText: "still not json" }],
    });
    const goodAdapter = new FakeAdapter({
      id: "good",
      allowedPrivacy: ["A"],
      script: [{ outputText: validMoneyJson }],
    });
    const router: RouterConfig = {
      test_extract_money: [
        { adapter: "bad", model: "bad-1" },
        { adapter: "good", model: "good-1" },
      ],
    };

    const result = await runTask(
      testTask,
      { text: "fifty dollars" },
      { adapters: { bad: badAdapter, good: goodAdapter }, router },
    );

    expect(result.output).toEqual({ amountCents: 500, currency: "USD" });
    expect(result.attempts).toHaveLength(2);
    expect(result.attempts[0]).toMatchObject({ adapter: "bad", outcome: "escalated" });
    expect(result.attempts[1]).toMatchObject({ adapter: "good", outcome: "valid" });
  });

  it("throws AllCandidatesFailedError, with the attempt log attached, when every candidate fails", async () => {
    const badAdapter = new FakeAdapter({
      id: "bad",
      allowedPrivacy: ["A"],
      script: [{ outputText: "nope" }, { outputText: "still nope" }],
    });
    const router: RouterConfig = { test_extract_money: [{ adapter: "bad", model: "bad-1" }] };

    let caught: unknown;
    try {
      await runTask(testTask, { text: "x" }, { adapters: { bad: badAdapter }, router });
    } catch (error) {
      caught = error;
    }

    expect(caught).toBeInstanceOf(AllCandidatesFailedError);
    const typed = caught as AllCandidatesFailedError;
    expect(typed.task).toBe("test_extract_money");
    expect(typed.attempts).toHaveLength(1);
    expect(typed.attempts[0]?.outcome).toBe("failed");
  });

  it("records tokens, cost and latency per attempt, summed across a repair call", async () => {
    const adapter = new FakeAdapter({
      id: "fake",
      allowedPrivacy: ["A"],
      script: [
        { outputText: "bad", inputTokens: 5, outputTokens: 1, costMicroUsd: 10, latencyMs: 20 },
        {
          outputText: validMoneyJson,
          inputTokens: 7,
          outputTokens: 3,
          costMicroUsd: 15,
          latencyMs: 25,
        },
      ],
    });
    const router: RouterConfig = { test_extract_money: [{ adapter: "fake", model: "fake-1" }] };

    const result = await runTask(testTask, { text: "x" }, { adapters: { fake: adapter }, router });

    expect(result.attempts[0]).toMatchObject({
      inputTokens: 12,
      outputTokens: 4,
      costMicroUsd: 25,
      latencyMs: 45,
      outcome: "repaired",
    });
  });

  describe("provider-call errors (escalation policy)", () => {
    it("escalates to the next candidate when a candidate throws a retryable AdapterError", async () => {
      const flaky = new ThrowingAdapter(
        "flaky",
        new AdapterError("flaky", "rate limited (429)", true),
      );
      const good = new FakeAdapter({
        id: "good",
        allowedPrivacy: ["A"],
        script: [{ outputText: validMoneyJson }],
      });
      const router: RouterConfig = {
        test_extract_money: [
          { adapter: "flaky", model: "m1" },
          { adapter: "good", model: "m2" },
        ],
      };

      const result = await runTask(testTask, { text: "x" }, { adapters: { flaky, good }, router });

      expect(result.output).toEqual({ amountCents: 500, currency: "USD" });
      expect(result.attempts).toHaveLength(2);
      expect(result.attempts[0]).toMatchObject({ adapter: "flaky", outcome: "escalated" });
      expect(result.attempts[1]).toMatchObject({ adapter: "good", outcome: "valid" });
    });

    it("fails fast with the original AdapterError when a retryable failure has no remaining candidate to escalate to", async () => {
      const flaky = new ThrowingAdapter(
        "flaky",
        new AdapterError("flaky", "rate limited (429)", true),
      );
      const router: RouterConfig = { test_extract_money: [{ adapter: "flaky", model: "m1" }] };

      await expect(
        runTask(testTask, { text: "x" }, { adapters: { flaky }, router }),
      ).rejects.toThrow(AdapterError);
    });

    // Security review N5: a repair call's own failure must not silently discard what the first
    // call in the same attempt already billed.
    describe("partial cost from a billed first call (security review N5)", () => {
      it("records the first call's billed cost in the attempt when a retryable error hits the repair call", async () => {
        const flaky = new SucceedsThenThrowsAdapter(
          "flaky",
          {
            outputText: "not json",
            inputTokens: 5,
            outputTokens: 2,
            costMicroUsd: 37,
            latencyMs: 11,
          },
          new AdapterError("flaky", "rate limited (429)", true),
        );
        const good = new FakeAdapter({
          id: "good",
          allowedPrivacy: ["A"],
          script: [{ outputText: validMoneyJson }],
        });
        const router: RouterConfig = {
          test_extract_money: [
            { adapter: "flaky", model: "m1" },
            { adapter: "good", model: "m2" },
          ],
        };

        const result = await runTask(
          testTask,
          { text: "x" },
          { adapters: { flaky, good }, router },
        );

        expect(result.attempts[0]).toMatchObject({
          adapter: "flaky",
          outcome: "escalated",
          inputTokens: 5,
          outputTokens: 2,
          costMicroUsd: 37,
          latencyMs: 11,
        });
      });

      it("the propagated AdapterError carries the first call's billed cost when nothing is left to escalate to", async () => {
        const flaky = new SucceedsThenThrowsAdapter(
          "flaky",
          {
            outputText: "not json",
            inputTokens: 5,
            outputTokens: 2,
            costMicroUsd: 37,
            latencyMs: 11,
          },
          new AdapterError("flaky", "rate limited (429)", true),
        );
        const router: RouterConfig = { test_extract_money: [{ adapter: "flaky", model: "m1" }] };

        let caught: unknown;
        try {
          await runTask(testTask, { text: "x" }, { adapters: { flaky }, router });
        } catch (error) {
          caught = error;
        }

        expect(caught).toBeInstanceOf(AdapterError);
        expect((caught as AdapterError).partialCost).toEqual({
          inputTokens: 5,
          outputTokens: 2,
          costMicroUsd: 37,
          latencyMs: 11,
        });
      });

      // Security review fix round 2, item 2: a *different* candidate escalating past before the
      // terminal one fails must not make its already-billed cost vanish either - 16307a5's
      // `throw error` on the terminal candidate's own failure propagated only that candidate's
      // own (here: zero) partialCost, discarding the earlier candidate's real spend the instant
      // the gateway settled the spend-cap reservation from it.
      it("the propagated AdapterError on the terminal candidate includes an earlier escalated candidate's already-billed cost", async () => {
        const flaky = new SucceedsThenThrowsAdapter(
          "flaky",
          {
            outputText: "not json",
            inputTokens: 5,
            outputTokens: 2,
            costMicroUsd: 37,
            latencyMs: 11,
          },
          new AdapterError("flaky", "rate limited (429)", true),
        );
        const broken = new ThrowingAdapter(
          "broken",
          new AdapterError("broken", "bad request (400)", false),
        );
        const router: RouterConfig = {
          test_extract_money: [
            { adapter: "flaky", model: "m1" },
            { adapter: "broken", model: "m2" },
          ],
        };

        let caught: unknown;
        try {
          await runTask(testTask, { text: "x" }, { adapters: { flaky, broken }, router });
        } catch (error) {
          caught = error;
        }

        expect(caught).toBeInstanceOf(AdapterError);
        expect((caught as AdapterError).adapter).toBe("broken");
        expect((caught as AdapterError).partialCost).toEqual({
          inputTokens: 5,
          outputTokens: 2,
          costMicroUsd: 37,
          latencyMs: 11,
        });
      });

      it("carries the first call's billed cost on a TaskTimeoutError when the repair call times out", async () => {
        process.env.TASK_BUDGET_MS_TEST_EXTRACT_MONEY = "30";
        try {
          const adapter = new SucceedsThenHangsAdapter({
            outputText: "not json",
            inputTokens: 5,
            outputTokens: 2,
            costMicroUsd: 37,
            latencyMs: 11,
          });
          const router: RouterConfig = {
            test_extract_money: [{ adapter: "hanging", model: "m" }],
          };

          let caught: unknown;
          try {
            await runTask(testTask, { text: "x" }, { adapters: { hanging: adapter }, router });
          } catch (error) {
            caught = error;
          }

          expect(caught).toBeInstanceOf(TaskTimeoutError);
          const typed = caught as TaskTimeoutError;
          expect(typed.attempts).toHaveLength(1);
          expect(typed.attempts[0]).toMatchObject({
            inputTokens: 5,
            outputTokens: 2,
            costMicroUsd: 37,
            latencyMs: 11,
            outcome: "failed",
          });
        } finally {
          delete process.env.TASK_BUDGET_MS_TEST_EXTRACT_MONEY;
        }
      });
    });

    it("fails fast on a non-retryable AdapterError, never trying a remaining candidate", async () => {
      const broken = new ThrowingAdapter(
        "broken",
        new AdapterError("broken", "bad request (400)", false),
      );
      const good = new FakeAdapter({ id: "good", allowedPrivacy: ["A"], script: [] });
      const router: RouterConfig = {
        test_extract_money: [
          { adapter: "broken", model: "m1" },
          { adapter: "good", model: "m2" },
        ],
      };

      await expect(
        runTask(testTask, { text: "x" }, { adapters: { broken, good }, router }),
      ).rejects.toThrow(AdapterError);
      expect(good.calls).toBe(0);
    });
  });

  describe("cancellation and budgets (M1)", () => {
    afterEach(() => {
      delete process.env.TASK_BUDGET_MS_TEST_EXTRACT_MONEY;
    });

    it("throws TaskTimeoutError, with the signal actually reaching the in-flight call, once the task's budget expires", async () => {
      process.env.TASK_BUDGET_MS_TEST_EXTRACT_MONEY = "10";
      const hanging = new HangingAdapter();
      const router: RouterConfig = { test_extract_money: [{ adapter: "hanging", model: "m" }] };

      let caught: unknown;
      try {
        await runTask(testTask, { text: "x" }, { adapters: { hanging }, router });
      } catch (error) {
        caught = error;
      }

      expect(caught).toBeInstanceOf(TaskTimeoutError);
      expect((caught as TaskTimeoutError).task).toBe("test_extract_money");
    });

    it("security review L2: combines the task's own budget with an external signal via AbortSignal.any - an external abort stops the in-flight call even though the task's own (much longer) budget hasn't expired", async () => {
      process.env.TASK_BUDGET_MS_TEST_EXTRACT_MONEY = "10000"; // far longer than this test runs
      const hanging = new HangingAdapter();
      const router: RouterConfig = { test_extract_money: [{ adapter: "hanging", model: "m" }] };
      const externalController = new AbortController();

      const resultPromise = runTask(
        testTask,
        { text: "x" },
        { adapters: { hanging }, router },
        { signal: externalController.signal },
      );

      await new Promise((resolve) => setTimeout(resolve, 5));
      externalController.abort();

      let caught: unknown;
      try {
        await resultPromise;
      } catch (error) {
        caught = error;
      }

      expect(caught).toBeInstanceOf(TaskTimeoutError);
    });

    it("a task with no external signal given behaves exactly as before (no options argument)", async () => {
      const adapter = new FakeAdapter({
        id: "fake",
        allowedPrivacy: ["A"],
        script: [{ outputText: validMoneyJson }],
      });
      const router: RouterConfig = { test_extract_money: [{ adapter: "fake", model: "m" }] };
      const result = await runTask(
        testTask,
        { text: "x" },
        { adapters: { fake: adapter }, router },
      );
      expect(result.output).toEqual({ amountCents: 500, currency: "USD" });
    });
  });

  describe("privacy re-check (security review L6)", () => {
    it("throws PrivacyGateError when a candidate's adapter doesn't allow the task's privacy class, even if the RunDeps never went through validateRouterConfig", async () => {
      const adapter = new FakeAdapter({ id: "fake", allowedPrivacy: ["H"], script: [] });
      const router: RouterConfig = { test_extract_money: [{ adapter: "fake", model: "m" }] };

      await expect(
        runTask(testTask, { text: "x" }, { adapters: { fake: adapter }, router }),
      ).rejects.toThrow(PrivacyGateError);
    });
  });

  describe("verified-span ratio floor and 'inconsistent' (escalation policy)", () => {
    it("escalates when the span-verification ratio is below the task's floor", async () => {
      const bad = new FakeAdapter({
        id: "bad",
        allowedPrivacy: ["A"],
        script: [{ outputText: badMoneyJson }, { outputText: badMoneyJson }],
      });
      const good = new FakeAdapter({
        id: "good",
        allowedPrivacy: ["A"],
        script: [{ outputText: validMoneyJson }],
      });
      const router: RouterConfig = {
        test_reporting_money: [
          { adapter: "bad", model: "m1" },
          { adapter: "good", model: "m2" },
        ],
      };

      const result = await runTask(
        reportingTask,
        { text: "x" },
        { adapters: { bad, good }, router },
      );

      expect(result.output).toEqual({ amountCents: 500, currency: "USD" });
      expect(result.attempts[0]).toMatchObject({ adapter: "bad", outcome: "escalated" });
      expect(result.attempts[1]).toMatchObject({ adapter: "good", outcome: "valid" });
    });

    it("on the last candidate, returns a schema-valid but low-ratio output anyway, as 'inconsistent' rather than discarding it", async () => {
      const bad = new FakeAdapter({
        id: "bad",
        allowedPrivacy: ["A"],
        script: [{ outputText: badMoneyJson }, { outputText: badMoneyJson }],
      });
      const router: RouterConfig = { test_reporting_money: [{ adapter: "bad", model: "m1" }] };

      const result = await runTask(reportingTask, { text: "x" }, { adapters: { bad }, router });

      expect(result.output).toEqual({ amountCents: 1, currency: "USD" });
      expect(result.attempts).toHaveLength(1);
      expect(result.attempts[0]?.outcome).toBe("inconsistent");
      expect(result.report?.spans[0]?.verified).toBe(false);
    });

    describe("an answer that missed a check, when the next candidate has nothing better", () => {
      const spent = { inputTokens: 5, outputTokens: 2, costMicroUsd: 37, latencyMs: 11 };
      const first = () =>
        new FakeAdapter({
          id: "first",
          allowedPrivacy: ["A"],
          script: [
            { outputText: badMoneyJson, ...spent },
            { outputText: badMoneyJson, ...spent },
          ],
        });
      const router: RouterConfig = {
        test_reporting_money: [
          { adapter: "first", model: "m1" },
          { adapter: "next", model: "m2" },
        ],
      };
      const run = (next: ModelAdapter, signal?: AbortSignal) =>
        runTask(
          reportingTask,
          { text: "x" },
          { adapters: { first: first(), next }, router },
          signal ? { signal } : undefined,
        );
      afterEach(() => {
        delete process.env.TASK_BUDGET_MS_TEST_REPORTING_MONEY;
      });

      it.each([
        ["is rate limited", new AdapterError("next", "rate limited (429)", true)],
        ["refuses the request", new AdapterError("next", "bad request (400)", false)],
      ])("is returned when the next one %s, with every call's cost", async (_, error) => {
        const result = await run(new ThrowingAdapter("next", error));
        expect(result.output).toEqual({ amountCents: 1, currency: "USD" });
        expect(result.report?.spans[0]?.verified).toBe(false);
        // The gateway and the iPhone read the answering model from the last attempt.
        expect(result.attempts.map((a) => [a.adapter, a.outcome, a.costMicroUsd])).toEqual([
          ["next", "escalated", 0],
          ["first", "inconsistent", 74],
        ]);
      });

      it("is returned when the next one answers with something unusable", async () => {
        const next = new FakeAdapter({
          id: "next",
          allowedPrivacy: ["A"],
          script: [
            { outputText: "no", ...spent },
            { outputText: "no", ...spent },
          ],
        });
        const result = await run(next);
        expect(result.output).toEqual({ amountCents: 1, currency: "USD" });
        expect(result.attempts.map((a) => [a.adapter, a.outcome, a.costMicroUsd])).toEqual([
          ["next", "escalated", 74],
          ["first", "inconsistent", 74],
        ]);
      });

      it("is returned when the time budget runs out on the next one", async () => {
        process.env.TASK_BUDGET_MS_TEST_REPORTING_MONEY = "30";
        const result = await run(new HangingAdapter());
        expect(result.output).toEqual({ amountCents: 1, currency: "USD" });
        expect(result.attempts.at(-1)).toMatchObject({ adapter: "first", outcome: "inconsistent" });
      });

      it("is not returned to a caller who has already gone", async () => {
        const gone = new AbortController();
        setTimeout(() => gone.abort(), 20);
        await expect(run(new HangingAdapter(), gone.signal)).rejects.toBeInstanceOf(
          TaskTimeoutError,
        );
      });
    });

    it("carries the task's built VerificationReport on a successful (non-escalated) result too (performance M3: built once)", async () => {
      const good = new FakeAdapter({
        id: "good",
        allowedPrivacy: ["A"],
        script: [{ outputText: validMoneyJson }],
      });
      const router: RouterConfig = { test_reporting_money: [{ adapter: "good", model: "m" }] };

      const result = await runTask(reportingTask, { text: "x" }, { adapters: { good }, router });

      expect(result.report).toEqual(reportFor(500));
    });
  });
});
