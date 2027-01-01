/**
 * Swytchcode's own rule tester in the place of `swytchcode exec`. It gets the shipped rules, the
 * call as an example, and every call that came before it, and says what exec would. It runs on this
 * computer: signed out, with a home folder of its own and no way to reach Swytchcode's server.
 * Nothing is counted anywhere. An allowed step then goes to the provider, like exec would send it.
 */
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { ASSETS_DIR, findProgram } from "../src/errands/assets";
import { type Exec, type ExecCall, type ExecResult, runProgram } from "../src/errands/exec";
import { type RuleId, TOOLS } from "../src/errands/rules";

interface Before {
  readonly tool: string;
  readonly args: unknown;
  readonly response: unknown;
  readonly at: number;
}
interface Policy {
  id: string;
  when: unknown;
  action: { type: string; message?: string };
  tests?: unknown[];
}

export interface Judge {
  readonly exec: Exec;
  /** Every call Swytchcode was asked about, word for word. */
  readonly asked: readonly ExecCall[];
  close(): void;
}

const PATHS: Readonly<Record<string, string>> = {
  [TOOLS.lookup]: "/registrations/lookup",
  [TOOLS.yes]: "/yes",
  [TOOLS.question]: "/questions",
  [TOOLS.payment]: "/payments",
  [TOOLS.details]: "/details",
};
const ANYTHING = { field: "$tool", operator: "matches", value: "." };

export interface JudgeOptions {
  readonly providerUrl: string;
  /** One rule to switch off. The first rule is what allows anything, so off means it allows all. */
  readonly without?: RuleId | undefined;
  readonly now?: () => number;
}

export function createJudge({ providerUrl, without, now = Date.now }: JudgeOptions): Judge {
  const bin = findProgram();
  if (!bin) throw new Error("the Swytchcode program isn't installed: run pnpm install");
  const dir = mkdtempSync(join(tmpdir(), "homer-judge-"));
  const home = join(dir, "home");
  mkdirSync(home);
  const project = join(dir, ".swytchcode");
  cpSync(join(ASSETS_DIR, ".swytchcode"), project, { recursive: true });
  // Without a workspace, so there is nowhere for anything to be counted.
  const { workspace: _, ...tooling } = JSON.parse(
    readFileSync(join(project, "tooling.json"), "utf8"),
  );
  writeFileSync(join(project, "tooling.json"), JSON.stringify(tooling));
  const file = join(project, "integrations", "policies.json");
  const rules = JSON.parse(readFileSync(file, "utf8")) as { policies: Policy[] };
  rules.policies = rules.policies
    .filter((rule) => rule.id !== without || rule.action.type === "ALLOW")
    .map((rule) => ({
      ...rule,
      when: rule.id === without ? ANYTHING : rule.when,
      tests: [],
    }));
  const env = {
    PATH: process.env.PATH ?? "/usr/bin:/bin",
    HOME: home,
    SWYTCHCODE_NO_TELEMETRY: "1",
    SWYTCHCODE_API_URL: "http://127.0.0.1:9",
  };

  const history: Before[] = [];
  const asked: ExecCall[] = [];
  const blockedBy = (ids: readonly string[]): ExecResult => ({
    code: 6,
    out: "",
    err: ids
      .map((id) => {
        const why = rules.policies.find((rule) => rule.id === id)?.action.message ?? "no match";
        return JSON.stringify({ error: `blocked by policy "${id}": ${why}` });
      })
      .join("\n"),
  });

  async function decide(call: ExecCall): Promise<ExecResult | null> {
    const example = {
      name: "this call",
      tool: call.tool,
      args: call.args.body,
      expect: "allow",
      before: history.map(({ at, ...before }) => ({
        ...before,
        ago: `${Math.max(1, Math.round((now() - at) / 1000))}s`,
      })),
    };
    const [first, ...rest] = rules.policies;
    writeFileSync(
      file,
      JSON.stringify({ ...rules, policies: [{ ...first, tests: [example] }, ...rest] }),
    );
    const { code, out, err } = await runProgram({ bin: bin as string, cwd: dir, env }, [
      "policy",
      "validate",
    ]);
    const said = out + err;
    const ids = /expected allow, got block by (.+)/.exec(said)?.[1];
    if (ids) return blockedBy(ids.trim().split(", "));
    if (code !== 0) throw new Error(`the tester could not judge a call: ${said}`);
    return null;
  }

  async function send(call: ExecCall): Promise<ExecResult> {
    const path = PATHS[call.tool];
    const response = path
      ? await fetch(`${providerUrl}${path}`, {
          method: "POST",
          headers: { "content-type": "application/json", ...call.args.headers },
          body: JSON.stringify(call.args.body),
        })
      : new Response("{}", { status: 404 });
    const data = await response.json();
    history.push({ tool: call.tool, args: call.args.body, response: data, at: now() });
    return { code: 0, out: JSON.stringify({ data, status_code: response.status }), err: "" };
  }

  // One at a time, because there is one file to write the example in.
  let turn: Promise<unknown> = Promise.resolve();
  return {
    asked,
    exec: (call) => {
      const mine = turn.then(async () => {
        asked.push(call);
        return (await decide(call)) ?? (await send(call));
      });
      turn = mine.catch(() => {});
      return mine;
    },
    close: () => rmSync(dir, { recursive: true, force: true }),
  };
}
