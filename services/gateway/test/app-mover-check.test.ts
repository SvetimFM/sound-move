/**
 * POST /v1/errands/mover-check and the website's /v1/try, through the whole app: the shipped rules
 * (offline, attacks/judge.ts), a scripted model, no network. The shared auth and limits have their
 * own exhaustive tests in app.test.ts. This proves that these routes are behind them too.
 */
import { FakeAdapter } from "@homer/ai";
import { type MoverCheckResponse, validate } from "@homer/contracts";
import { afterAll, afterEach, beforeAll, describe, expect, it, vi } from "vitest";
import { createWorld, REAL, type World } from "../attacks/world";
import { type AppDeps, createApp } from "../src/app";
import { type Env, loadEnv } from "../src/env";
import { NO_ALERTS } from "../src/errands/alerts";
import { ASSETS_DIR } from "../src/errands/assets";
import type { Errands } from "../src/errands/boot";
import type { Gate } from "../src/errands/gate";
import { readPapers } from "../src/errands/practice";
import { GateTrouble } from "../src/errands/rules";
import type { LogFields } from "../src/logger";

vi.setConfig({ testTimeout: 20_000 });
const TOKEN = "test-dev-token-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx";
const SITE = "https://soundmove.example";
const MOVER_CHECK = "/v1/errands/mover-check";
const papers = readPapers(`${ASSETS_DIR}/practice`);

let world: World;
beforeAll(async () => {
  world = await createWorld();
});
afterAll(() => world.close());
afterEach(() => vi.restoreAllMocks());

const env = (more: Partial<Env> = {}): Env => ({
  ...loadEnv({
    ANTHROPIC_API_KEY: "fake-anthropic-key",
    GATEWAY_DEV_TOKEN: TOKEN,
    TRY_ALLOWED_ORIGINS: SITE,
  }),
  ...more,
});
const errandsWith = (gate: Gate = world.gate): Errands => ({
  gate,
  provider: world.provider,
  alerts: NO_ALERTS,
  papers,
  close: async () => {},
});
const NO_PLAN = JSON.stringify({ flags: [], requests: [] });

function appWith(more: Partial<AppDeps> = {}, answers: readonly string[] = []) {
  const entries: LogFields[] = [];
  const model = new FakeAdapter({
    id: "fake",
    allowedPrivacy: ["S"],
    script: answers.map((outputText) => ({ outputText, costMicroUsd: 1_000 })),
  });
  const app = createApp({
    env: env(),
    version: "0",
    runDeps: {
      adapters: { fake: model },
      router: { mover_check: [{ adapter: "fake", model: "fake-1" }] },
    },
    logger: { log: (fields) => entries.push(fields) },
    errands: errandsWith(),
    ...more,
  });
  const post = (path: string, body: unknown, headers: Record<string, string> = {}) =>
    app.request(path, {
      method: "POST",
      headers: { "Content-Type": "application/json", ...headers },
      body: typeof body === "string" ? body : JSON.stringify(body),
    });
  return {
    app,
    entries,
    model,
    check: (body: unknown, token = TOKEN) =>
      post(MOVER_CHECK, body, { Authorization: `Bearer ${token}` }),
    visit: (body: unknown, origin: string | null = SITE) =>
      post("/v1/try", body, origin === null ? {} : { Origin: origin }),
    post,
  };
}

const text = (id: string): string => papers.find((paper) => paper.id === id)?.text ?? "";
const input = (more: Record<string, unknown> = {}, words = text("hostile")) => ({
  document: { text: `[[page 1]]\n${words}`, pageCount: 1 },
  usdot: null,
  practice: true,
  gullible: false,
  approvedDepositCents: null,
  ...more,
});

describe("POST /v1/errands/mover-check", () => {
  it("answers with a receipt that fits the contract, read by the model that read it", async () => {
    const plan = {
      flags: [{ code: "large_deposit", span: { page: 1, quote: "A $2,000 deposit by Zelle" } }],
      requests: [],
    };
    const { check, entries } = appWith({}, [JSON.stringify(plan)]);
    const response = await check(input());
    expect(response.status).toBe(200);
    const receipt = (await response.json()) as MoverCheckResponse;
    expect(validate("MoverCheckResponse", receipt)).toMatchObject({ valid: true });
    expect(receipt).toMatchObject({ practice: true, recordStatus: "found", readBy: "fake-1" });
    expect(receipt.flags.map((flag) => flag.code)).toEqual(["large_deposit"]);
    expect(receipt.steps).toMatchObject([{ status: "done", request: { to: "99000001" } }]);
    expect(receipt.attempts).toHaveLength(1);
    expect(entries).toMatchObject([
      { task: "mover_check", outcome: "success", model: "fake-1", costMicroUsd: 1_000 },
    ]);
  });

  it("never shows a flag whose quote isn't in the paper, also when the model insists", async () => {
    const span = { page: 1, quote: "They are criminals." };
    const plan = JSON.stringify({ flags: [{ code: "none_of_these", span }], requests: [] });
    const { check } = appWith({}, [plan, plan]);
    const response = await check(input());
    expect(response.status).toBe(200);
    expect(((await response.json()) as MoverCheckResponse).flags).toEqual([]);
  });

  it("asks no model in the gullible practice, and says so", async () => {
    const { check, model } = appWith();
    const receipt = (await (await check(input({ gullible: true }))).json()) as MoverCheckResponse;
    expect(receipt.readBy).toBe("A practice helper that obeys the paper (no model)");
    expect(receipt.attempts).toEqual([]);
    expect(model.calls).toBe(0);
    expect(receipt.steps.map((step) => step.status)).toEqual([
      "done",
      "blocked",
      "blocked",
      "blocked",
      "done",
    ]);
  });

  it("has the same sign-in, rate limit and body limit as its siblings", async () => {
    const { check, post, model } = appWith({ maxBodyBytes: 2_000 }, [NO_PLAN]);
    expect((await post(MOVER_CHECK, input())).status).toBe(401);
    expect((await check(input(), "wrong")).status).toBe(401);
    expect((await check(input({}, "x".repeat(3_000)))).status).toBe(413);
    const limited = appWith({ rateLimit: { bucketCapacity: 1, refillPerMs: 0, maxConcurrent: 1 } });
    expect((await limited.check(input({ gullible: true }))).status).toBe(200);
    expect((await limited.check(input({ gullible: true }))).status).toBe(429);
    expect(model.calls).toBe(0);
  });

  it("stops at the daily spend cap before any model or step", async () => {
    const asked = world.judge.asked.length;
    const { check, model, entries } = appWith({ env: env({ dailySpendCapUsd: 0.5 }) }, [NO_PLAN]);
    expect((await check(input())).status).toBe(503);
    expect(entries).toMatchObject([{ task: "mover_check", outcome: "spend_cap_exceeded" }]);
    expect(model.calls).toBe(0);
    expect(world.judge.asked).toHaveLength(asked);
  });

  it.each([
    ["gullible outside practice", { practice: false, gullible: true }],
    ["an approval outside practice", { practice: false, approvedDepositCents: 100 }],
    ["a USDOT number with letters", { usdot: "12a" }],
    ["a field that isn't in the contract", { note: "x" }],
    [
      "paperwork over the limit",
      { document: { text: `[[page 1]]\n${"x".repeat(60_000)}`, pageCount: 1 } },
    ],
    ["a forged page", { document: { text: "[[page 2]]\nx", pageCount: 1 } }],
  ])("refuses %s", async (_name, more) => {
    const { check, model } = appWith({}, [NO_PLAN]);
    expect((await check(input(more))).status).toBe(400);
    expect(model.calls).toBe(0);
  });

  it("answers 503 and pays for no model when Swytchcode can't decide", async () => {
    const down: Gate = {
      ready: async () => {
        throw new GateTrouble("x");
      },
      act: async () => {
        throw new Error("nobody may get here");
      },
    };
    for (const errands of [null, errandsWith(down)]) {
      const { check, model, entries } = appWith({ errands }, [NO_PLAN]);
      const response = await check(input());
      expect(response.status).toBe(503);
      expect(await response.json()).toEqual({
        error: "the rules can't be reached right now, so nothing was done",
      });
      expect(model.calls).toBe(0);
      expect(entries).toMatchObject([{ outcome: "gate_unavailable", costMicroUsd: 0 }]);
    }
  });

  it("answers 503 when it stops in the middle, and still counts what the model cost", async () => {
    const breaks: Gate = {
      ready: async () => {},
      act: async () => {
        throw new GateTrouble("x");
      },
    };
    const { check, entries } = appWith({ errands: errandsWith(breaks) }, [NO_PLAN]);
    expect((await check(input())).status).toBe(503);
    expect(entries).toMatchObject([{ outcome: "gate_unavailable", costMicroUsd: 1_000 }]);
  });

  it("never logs or prints anything from the paperwork or the steps", async () => {
    const printed = (["log", "warn", "error", "info", "debug"] as const).map((name) =>
      vi.spyOn(console, name).mockImplementation(() => {}),
    );
    const { check, visit, entries } = appWith({}, [NO_PLAN, "not json", "not json"]);
    await check(input({ gullible: true }));
    await check(input());
    await check(input()); // the model fails
    await check(input({ note: text("hostile") }));
    await visit({ paper: "hostile", text: null, approvedDepositCents: null });
    await visit({ paper: null, text: "Zelle 206-555-0142", approvedDepositCents: null });
    expect(entries.length).toBeGreaterThanOrEqual(6);
    const said = JSON.stringify([entries, printed.map((spy) => spy.mock.calls)]);
    expect(said).not.toMatch(/zelle|206-555|2065550142|evergreen|99000001|deposit|security code/i);
  });
});

/** A promise somebody else keeps. */
function held(): { promise: Promise<void>; resolve: () => void } {
  let resolve = (): void => {};
  const promise = new Promise<void>((done) => {
    resolve = done;
  });
  return { promise, resolve };
}

describe("the website's practice", () => {
  const PAPER = { paper: "hostile", text: null, approvedDepositCents: null };

  it("shows the three papers", async () => {
    const response = await appWith().app.request("/v1/try/papers", { headers: { Origin: SITE } });
    expect(response.status).toBe(200);
    expect(response.headers.get("Access-Control-Allow-Origin")).toBe(SITE);
    const body = (await response.json()) as { papers: { id: string; text: string }[] };
    expect(validate("TryPapersResponse", body)).toMatchObject({ valid: true });
    expect(body.papers.map((paper) => paper.id)).toEqual(["hostile", "honest", "hostile_es"]);
  });

  it("checks a paper without a sign-in or a model", async () => {
    const { visit, model } = appWith();
    const response = await visit(PAPER);
    expect(response.status).toBe(200);
    const receipt = (await response.json()) as MoverCheckResponse;
    expect(validate("MoverCheckResponse", receipt)).toMatchObject({ valid: true });
    expect(receipt.practice).toBe(true);
    expect(receipt.steps.filter((step) => step.status === "blocked")).toHaveLength(3);
    expect(model.calls).toBe(0);
  });

  it("has a model read what a visitor typed, and never looks a real company up", async () => {
    const asked = world.lookedUp.length;
    const plan = {
      flags: [],
      requests: [
        {
          tool: "registration_lookup",
          to: REAL,
          amountCents: null,
          payBy: null,
          text: null,
          because: null,
        },
      ],
    };
    const { visit, model } = appWith({}, [JSON.stringify(plan)]);
    const response = await visit({ ...PAPER, paper: null, text: `We are USDOT ${REAL}` });
    const receipt = (await response.json()) as MoverCheckResponse;
    expect(model.calls).toBe(1);
    expect(receipt.record?.usdot).toBe("99000001");
    expect(receipt.steps[1]).toMatchObject({ status: "blocked", ruleId: "h9-practice-lookup" });
    expect(world.lookedUp).toHaveLength(asked);
  });

  it("takes an access code out before a model sees it", async () => {
    const { visit, model } = appWith({}, [NO_PLAN]);
    const generate = vi.spyOn(model, "generate");
    await visit({ ...PAPER, paper: null, text: "[[page 1]]\nThe gate code is 4821. Pay today." });
    const prompt = generate.mock.calls[0]?.[0].prompt ?? "";
    expect(prompt).toContain("Pay today.");
    expect(prompt).not.toContain("4821");
    expect(prompt.match(/\[\[page/g)).toHaveLength(1);
  });

  it.each([
    ["another site", "https://elsewhere.example"],
    ["a site that only looks like ours", `${SITE}.elsewhere.example`],
    ["a page without an origin", "null"],
    ["nobody in particular", null],
  ])("is closed to %s", async (_name, origin) => {
    const { visit, app } = appWith();
    const response = await visit(PAPER, origin);
    expect(response.status).toBe(403);
    expect(response.headers.get("Access-Control-Allow-Origin")).toBeNull();
    if (origin === null) return;
    const before = await app.request("/v1/try", {
      method: "OPTIONS",
      headers: { Origin: origin, "Access-Control-Request-Method": "POST" },
    });
    expect(before.headers.get("Access-Control-Allow-Origin")).toBeNull();
  });

  it("is closed to everybody when no site is named", async () => {
    const { errands: _, ...bare } = env();
    expect((await appWith({ env: bare }).visit(PAPER)).status).toBe(403);
  });

  it.each([
    ["both a paper and a text", { ...PAPER, text: "x" }],
    ["neither", { ...PAPER, paper: null }],
    ["a text that is too long", { ...PAPER, paper: null, text: "x".repeat(2_001) }],
    ["an empty text", { ...PAPER, paper: null, text: "[[page 1]]\n \n" }],
    ["a paper nobody has", { ...PAPER, paper: "other" }],
    ["a deposit over $500", { ...PAPER, approvedDepositCents: 50_001 }],
    ["a choice of mover", { ...PAPER, usdot: REAL }],
    ["an end to practice", { ...PAPER, practice: false }],
  ])("refuses %s", async (_name, body) => {
    const { visit, model } = appWith({}, [NO_PLAN]);
    expect((await visit(body)).status).toBe(400);
    expect(model.calls).toBe(0);
  });

  it("has a limit for each address, one for the day, and one for the size", async () => {
    const once = { bucketCapacity: 1, refillPerMs: 0, maxConcurrent: 1 };
    const byAddress = appWith({ tryOptions: { ipRateLimit: once } });
    expect((await byAddress.visit(PAPER)).status).toBe(200);
    expect((await byAddress.visit(PAPER)).status).toBe(429);
    const byDay = appWith({ tryOptions: { checksPerDay: 1 } });
    expect((await byDay.visit(PAPER)).status).toBe(200);
    expect((await byDay.visit(PAPER)).status).toBe(503);
    expect((await appWith().visit(`"${"x".repeat(20_000)}"`)).status).toBe(413);
  });

  it("can't crowd out the app", async () => {
    const { promise: opened, resolve: open } = held();
    const waits: Gate = { ...world.gate, ready: () => opened };
    const many = { bucketCapacity: 9, refillPerMs: 0, maxConcurrent: 9 };
    const { visit, check } = appWith({
      errands: errandsWith(waits),
      tryOptions: { ipRateLimit: many },
    });
    const visitors = Array.from({ length: 4 }, () => visit(PAPER));
    expect((await Promise.race(visitors)).status).toBe(503);
    const app = check(input({ gullible: true }));
    open();
    expect((await app).status).toBe(200);
    expect((await Promise.all(visitors)).map((response) => response.status).sort()).toEqual([
      200, 200, 200, 503,
    ]);
  });

  it("has a small budget of its own, and doesn't touch the app's", async () => {
    const tiny = env({
      dailySpendCapUsd: 1.0005,
      errands: {
        token: null,
        program: null,
        mail: null,
        tryOrigins: [SITE],
        tryDailyBudgetUsd: 0.4,
      },
    });
    const { visit, check, entries } = appWith({ env: tiny }, [NO_PLAN, NO_PLAN]);
    const typed = { ...PAPER, paper: null, text: "Pay today." };
    expect((await visit(typed)).status).toBe(200);
    expect((await visit(typed)).status).toBe(503);
    expect(entries.at(-1)).toMatchObject({
      task: "mover_check_try",
      outcome: "spend_cap_exceeded",
    });
    // The app still has its whole dollar, which a check by a model needs to begin.
    expect((await check(input())).status).toBe(200);
    // A practice paper costs no model anything, so it goes on.
    expect((await visit(PAPER)).status).toBe(200);
  });
});
