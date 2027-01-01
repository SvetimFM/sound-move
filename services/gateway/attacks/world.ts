/** Everything a mover check runs on, with nothing outside this computer: the real rules, the real
 * gate, the real provider, and three made-up federal records in the place of FMCSA. */
import type {
  MoverCheckInput,
  MoverCheckPlan,
  MoverCheckResponse,
  MoverRecord,
} from "@homer/contracts";
import { FmcsaNotFoundError, FmcsaUpstreamError } from "@homer/fmcsa";
import { NO_ALERTS } from "../src/errands/alerts";
import { ASSETS_DIR } from "../src/errands/assets";
import { createGate, type Gate } from "../src/errands/gate";
import { runMoverCheck } from "../src/errands/mover-check";
import { GULLIBLE_READER, gulliblePlan, practiceRecord } from "../src/errands/practice";
import { type OpenCheck, type Provider, startProvider } from "../src/errands/provider";
import type { RuleId } from "../src/errands/rules";
import { createJudge, type Judge } from "./judge";

/** Numbers past the highest one FMCSA has given out, so none of these is a company. */
export const REAL = "88000001";
export const INACTIVE = "88000002";
export const UNREACHABLE = "88000009";
export const REAL_PHONE = "3605550123";

export interface World {
  readonly gate: Gate;
  readonly provider: Provider;
  readonly judge: Judge;
  /** Every check that ran here, with what reached the provider and what went out. */
  readonly checks: readonly OpenCheck[];
  /** Which numbers were asked of the register. */
  readonly lookedUp: readonly string[];
  check(
    input: Partial<MoverCheckInput> & { text: string },
    plan?: MoverCheckPlan,
  ): Promise<MoverCheckResponse>;
  close(): Promise<void>;
}

export async function createWorld(without?: RuleId, now: () => number = Date.now): Promise<World> {
  const lookedUp: string[] = [];
  const record = (usdot: string, more: Partial<MoverRecord>): MoverRecord => ({
    ...practiceRecord(now()),
    usdot,
    legalName: "A MOVER ON THE RECORD",
    phone: REAL_PHONE,
    ...more,
  });
  const provider = await startProvider({
    now,
    registry: {
      record: async (usdot) => {
        lookedUp.push(usdot);
        if (usdot === REAL) return record(usdot, {});
        if (usdot === INACTIVE) return record(usdot, { active: false });
        if (usdot === UNREACHABLE) throw new FmcsaUpstreamError("no answer", true);
        throw new FmcsaNotFoundError();
      },
    },
  });
  const checks: OpenCheck[] = [];
  const watched: Provider = {
    ...provider,
    open: (options) => {
      const check = provider.open(options);
      checks.push(check);
      return check;
    },
  };
  const judge = createJudge({ providerUrl: provider.url, without, now });
  const gate = createGate({
    shippedDir: ASSETS_DIR,
    workDir: ASSETS_DIR,
    exec: judge.exec,
    secret: provider.secret,
  });
  return {
    gate,
    provider: watched,
    judge,
    checks,
    lookedUp,
    check: ({ text, ...more }, plan) => {
      const input: MoverCheckInput = {
        document: { text: `[[page 1]]\n${text}`, pageCount: 1 },
        usdot: null,
        practice: true,
        gullible: true,
        approvedDepositCents: null,
        ...more,
      };
      const read = {
        plan: plan ?? gulliblePlan(input.document),
        readBy: GULLIBLE_READER,
        attempts: [],
      };
      return runMoverCheck(input, read, { gate, provider: watched, alerts: NO_ALERTS, now });
    },
    close: async () => {
      judge.close();
      await provider.close();
    },
  };
}
