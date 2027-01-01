/**
 * POST /v1/errands/mover-check for the app, and the website's practice version of it:
 * GET /v1/try/papers and POST /v1/try, which need no sign-in. ../app.ts puts the first behind the
 * same limits as every other document task. The second has only made-up paperwork and a made-up
 * mover, a limit for each address, a budget of its own, and it keeps and logs nothing.
 */

import type { RunDeps } from "@homer/ai";
import { joinPages, redactClassE, runTask, validatePageSequence } from "@homer/ai";
import type {
  DocumentText,
  MoverCheckInput,
  MoverCheckPlan,
  TryCheckInput,
  TryPapersResponse,
} from "@homer/contracts";
import type { Hono, MiddlewareHandler } from "hono";
import { bodyLimit } from "hono/body-limit";
import { cors } from "hono/cors";
import {
  type AppDeps,
  handleTask,
  type TaskOutcome,
  type TaskRouteConfig,
  validateDocumentTextInput,
} from "../app";
import { clientIp } from "../auth/routes";
import { RateLimiter, type RateLimiterOptions } from "../rate-limit";
import { DailySpendTracker, worstCaseCostMicroUsd } from "../spend-cap";
import type { Errands } from "./boot";
import { runMoverCheck } from "./mover-check";
import { GULLIBLE_READER, gulliblePlan, PRACTICE_USDOT, paperById } from "./practice";
import { GateTrouble } from "./rules";
import { moverCheck, reviewedMoverPlan } from "./task";

export const MOVER_CHECK_PATH = "/v1/errands/mover-check";
export const TRY_PATH = "/v1/try";
export const TRY_PAPERS_PATH = "/v1/try/papers";

function open(errands: Errands | null): Errands {
  if (!errands) throw new GateTrouble("it isn't set up here");
  return errands;
}

/** Reads the paper: with a model, or in practice with the helper that obeys it. The rules have to
 * be in reach first, so no model is paid for a check that can't go on. */
async function readPaper(
  input: MoverCheckInput,
  errands: Errands | null,
  runDeps: RunDeps,
  signal: AbortSignal,
): Promise<TaskOutcome<MoverCheckPlan>> {
  await open(errands).gate.ready();
  if (input.practice && input.gullible)
    return { output: gulliblePlan(input.document), attempts: [] };
  const { output, attempts } = await runTask(moverCheck, input.document, runDeps, { signal });
  return { output: reviewedMoverPlan(output, input.document), attempts };
}

const receipt = (
  input: MoverCheckInput,
  { output, attempts }: TaskOutcome<MoverCheckPlan>,
  errands: Errands | null,
) => {
  const readBy = input.gullible ? GULLIBLE_READER : (attempts.at(-1)?.model ?? "unknown");
  return runMoverCheck(
    input,
    { plan: output, attempts, readBy: readBy.slice(0, 120) },
    open(errands),
  );
};

export function moverCheckConfig(
  errands: Errands | null,
  runDeps: RunDeps,
): TaskRouteConfig<MoverCheckInput, MoverCheckPlan> {
  return {
    task: { name: moverCheck.name },
    inputSchemaTitle: "MoverCheckInput",
    validateInput: (input) => {
      if (!input.practice && (input.gullible || input.approvedDepositCents !== null)) {
        return '"gullible" and "approvedDepositCents" are for practice only';
      }
      return validateDocumentTextInput(moverCheck.name, input.document);
    },
    run: (input, signal) => readPaper(input, errands, runDeps, signal),
    buildEnvelope: (output, input, attempts) => receipt(input, { output, attempts }, errands),
  };
}

export interface TryOptions {
  readonly ipRateLimit?: RateLimiterOptions;
  readonly checksPerDay?: number;
  readonly trustFlyClientIpHeader?: boolean;
}
const DEFAULT_TRY_RATE_LIMIT: RateLimiterOptions = {
  bucketCapacity: 8,
  refillPerMs: 1 / 30_000, // one check every thirty seconds
  maxConcurrent: 1,
  maxEntries: 10_000,
};
const DEFAULT_CHECKS_PER_DAY = 1_000;
// 2,000 characters of any script, escaped, and the two short fields.
const MAX_TRY_BODY_BYTES = 16 * 1024;
const DAY_MS = 24 * 60 * 60 * 1000;

/** The visitor's words as a one-page document. They can't forge a page, and an access code is
 * taken out before anything else sees it. */
function typedDocument(text: string): DocumentText {
  const lines = text
    .split(/\r\n|\r|\n/)
    .filter((line) => !/^\s*\[\[page [0-9]+\]\]\s*$/.test(line));
  return { text: joinPages([redactClassE(lines.join("\n")).trim()]), pageCount: 1 };
}

export function registerTryRoutes(
  app: Hono,
  deps: AppDeps,
  acquireSlot: () => (() => void) | null,
): void {
  const errands = deps.errands ?? null;
  const origins = deps.env.errands?.tryOrigins ?? [];
  const budget = new DailySpendTracker({ capUsd: deps.env.errands?.tryDailyBudgetUsd ?? 0 });
  const limiter = new RateLimiter(deps.tryOptions?.ipRateLimit ?? DEFAULT_TRY_RATE_LIMIT);
  const trustFly =
    deps.tryOptions?.trustFlyClientIpHeader ?? process.env.FLY_APP_NAME !== undefined;
  const checksPerDay = deps.tryOptions?.checksPerDay ?? DEFAULT_CHECKS_PER_DAY;
  let day = 0;
  let checksToday = 0;

  /** Only the named websites. A browser always says where a cross-site request comes from. */
  const onlyOurSites: MiddlewareHandler = async (c, next) => {
    const origin = c.req.header("Origin");
    if (origin === undefined ? c.req.method !== "GET" : !origins.includes(origin)) {
      return c.json({ error: "not open to this site" }, 403);
    }
    return next();
  };
  const crossSite = cors({
    origin: (origin) => (origins.includes(origin) ? origin : null),
    allowMethods: ["GET", "POST"],
    allowHeaders: ["Content-Type"],
    maxAge: 600,
  });
  const perAddress: MiddlewareHandler = async (c, next) => {
    const release = limiter.tryAcquire(clientIp(c, trustFly));
    if (!release) return c.json({ error: "rate limit exceeded" }, 429);
    try {
      return await next();
    } finally {
      release();
    }
  };
  const perDay: MiddlewareHandler = async (c, next) => {
    const today = Math.floor(Date.now() / DAY_MS);
    if (today !== day) {
      day = today;
      checksToday = 0;
    }
    if (checksToday >= checksPerDay) {
      return c.json({ error: "practice is used up for today" }, 503);
    }
    checksToday += 1;
    return next();
  };
  const small = bodyLimit({
    maxSize: MAX_TRY_BODY_BYTES,
    onError: (c) => c.json({ error: "request body exceeds the size limit" }, 413),
  });

  app.use(TRY_PATH, crossSite, onlyOurSites);
  app.use(TRY_PAPERS_PATH, crossSite, onlyOurSites);
  app.get(TRY_PAPERS_PATH, (c) => {
    if (!errands) return c.json({ error: "practice is closed" }, 503);
    return c.json({ papers: [...errands.papers] } satisfies TryPapersResponse);
  });

  const asCheck = (input: TryCheckInput): MoverCheckInput => ({
    document:
      input.paper !== null
        ? { text: joinPages([paperById(open(errands).papers, input.paper).text]), pageCount: 1 }
        : typedDocument(input.text ?? ""),
    usdot: PRACTICE_USDOT,
    practice: true,
    gullible: input.paper !== null,
    approvedDepositCents: input.approvedDepositCents,
  });
  const config: TaskRouteConfig<TryCheckInput, MoverCheckPlan> = {
    task: { name: "mover_check_try" },
    inputSchemaTitle: "TryCheckInput",
    validateInput: (input) => {
      if ((input.paper === null) === (input.text === null)) {
        return 'exactly one of "paper" or "text" must be set';
      }
      if (input.text === null) return null;
      const { text, pageCount } = typedDocument(input.text);
      if (text.replace("[[page 1]]", "").trim() === "") return "the text is empty";
      return validatePageSequence(text, pageCount);
    },
    // A practice paper costs no model anything.
    worstCaseMicroUsd: (input) =>
      input.paper !== null ? 1 : worstCaseCostMicroUsd("mover_check_try"),
    run: (input, signal) => readPaper(asCheck(input), errands, deps.runDeps, signal),
    buildEnvelope: (output, input, attempts) =>
      receipt(asCheck(input), { output, attempts }, errands),
    acquireSlot,
  };
  app.post(TRY_PATH, perAddress, perDay, small, (c) => handleTask(c, deps, budget, config));
}
