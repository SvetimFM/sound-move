/** The parts around the gate: the program, the workspace, the environment and the start. The
 * program here is a small script, never the real one. */
import {
  chmodSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { FmcsaNotFoundError } from "@homer/fmcsa";
import { describe, expect, it } from "vitest";
import { EnvError, loadEnv } from "../../src/env";
import { ASSETS_DIR } from "../../src/errands/assets";
import { forgetCalls, startErrands } from "../../src/errands/boot";
import type { ErrandsEnv } from "../../src/errands/env";
import { createExec, type ExecResult, runProgram } from "../../src/errands/exec";
import { GateTrouble, TOOLS } from "../../src/errands/rules";
import { createWorkspaceCheck } from "../../src/errands/workspace";
import { editJson, RULES_FILE } from "./support";

// Put together here, so that no line looks like a real key to the script that publishes the code.
const TOKEN = ["swy", "key", "test-only-0123456789"].join("_");

/** A program that writes down how it was called and then does what the script says. */
function program(script: string): { bin: string; seen: () => string } {
  const dir = mkdtempSync(join(tmpdir(), "homer-test-program-"));
  const bin = join(dir, "swytchcode");
  const log = join(dir, "log");
  writeFileSync(
    bin,
    `#!${process.execPath}
const fs = require("node:fs");
const input = fs.readFileSync(0, "utf8");
const args = process.argv.slice(2);
fs.appendFileSync(${JSON.stringify(log)}, JSON.stringify({ args, input, env: process.env }) + "\\n");
${script}`,
  );
  chmodSync(bin, 0o755);
  return { bin, seen: () => (existsSync(log) ? readFileSync(log, "utf8") : "") };
}
const ALLOWS = `
const { args: { body, headers } } = JSON.parse(input);
fetch(process.env.SWYTCHCODE_BASE_URL_HOMER_HOMER + "/registrations/lookup", {
  method: "POST", headers, body: JSON.stringify(body),
}).then(async (r) => {
  const dir = process.env.HOME + "/.swytchcode/audit";
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(dir + "/2026-12-31.jsonl", input);
  process.stdout.write(JSON.stringify({ status_code: r.status, data: await r.json() }));
});`;

const errandsEnv = (more: Partial<ErrandsEnv> = {}): ErrandsEnv => ({
  token: null,
  program: null,
  mail: null,
  tryOrigins: [],
  tryDailyBudgetUsd: 2,
  ...more,
});
const registry = {
  record: async () => {
    throw new FmcsaNotFoundError();
  },
};

describe("the program", () => {
  it("gets the call on stdin, and only the tenant as an option", async () => {
    const { bin, seen } = program(`process.stdout.write("{}");`);
    const exec = createExec({ bin, cwd: tmpdir(), env: {} });
    await exec({ tool: "--help", args: { body: { to: "--tenant x" } }, tenant: "server" });
    const { args, input } = JSON.parse(seen());
    expect(args).toEqual(["exec", "--json", "--tenant", "server"]);
    expect(JSON.parse(input)).toEqual({ tool: "--help", args: { body: { to: "--tenant x" } } });
  });

  it.each([
    ["doesn't exist", "/nowhere/swytchcode", 5_000],
    ["never ends", program(`setInterval(() => {}, 1000);`).bin, 300],
    [
      "never stops talking",
      program(`setInterval(() => console.log("x".repeat(99_999)), 1);`).bin,
      5_000,
    ],
  ])("is trouble when it %s", async (_name, bin, timeoutMs) => {
    const error = await runProgram({ bin, cwd: tmpdir(), env: {}, timeoutMs }, []).catch(
      (e: unknown) => e,
    );
    expect(error).toBeInstanceOf(GateTrouble);
    expect((error as Error).message).not.toContain("swytchcode");
  });
});

describe("the start", () => {
  it("does a step through the program, and keeps every other key from it", async () => {
    const { bin, seen } = program(ALLOWS);
    const errands = await startErrands({
      env: errandsEnv({ program: bin }),
      registry,
      production: false,
      surroundings: {
        PATH: process.env.PATH,
        HOME: mkdtempSync(join(tmpdir(), "homer-test-home-")),
        ANTHROPIC_API_KEY: "sk-secret",
        GATEWAY_TOKEN_SECRET: "also-secret",
      },
    });
    if (!errands) throw new Error("it did not start");
    try {
      const check = errands.provider.open({ practice: true, approvedCents: null });
      const verdict = await errands.gate.act(TOOLS.lookup, {
        check_id: check.id,
        usdot: "99000001",
        practice: true,
      });
      expect(verdict).toMatchObject({ kind: "done", data: { status: "found" } });
      expect(check.arrived).toEqual(["/registrations/lookup"]);
      expect(seen()).not.toMatch(/secret|ANTHROPIC|GATEWAY/);
      expect(
        Object.keys(JSON.parse(seen()).env)
          .filter((name) => !/^__CF|^NODE_/.test(name))
          .sort(),
      ).toEqual([
        "HOME",
        "PATH",
        "SSL_CERT_FILE",
        "SWYTCHCODE_BASE_URL_HOMER_HOMER",
        "SWYTCHCODE_NO_TELEMETRY",
        "TMPDIR",
      ]);
    } finally {
      await errands.close();
    }
  });

  it("stays off in production without a key, and without a program", async () => {
    const { bin, seen } = program(ALLOWS);
    const env = errandsEnv({ program: bin });
    expect(await startErrands({ env, registry, production: true })).toBeNull();
    expect(seen()).toBe("");
  });

  it("decides nothing with a key until the workspace has said which rules it has", async () => {
    const { bin, seen } = program(`process.stderr.write("HTTP 401"); process.exit(3);`);
    const errands = await startErrands({
      env: errandsEnv({ program: bin, token: TOKEN }),
      registry,
      production: true,
    });
    if (!errands) throw new Error("it did not start");
    try {
      await expect(errands.gate.ready()).rejects.toBeInstanceOf(GateTrouble);
      expect(seen()).not.toContain('"exec"');
      expect(seen()).toContain(TOKEN); // As its key, in its surroundings, and nowhere else.
      for (const line of seen().trim().split("\n")) {
        expect(JSON.stringify(JSON.parse(line).args) + JSON.parse(line).input).not.toContain(TOKEN);
      }
    } finally {
      await errands.close();
    }
  });

  it("deletes what the program wrote down about a call, and nothing else", () => {
    const home = mkdtempSync(join(tmpdir(), "homer-test-home-"));
    const audit = join(home, ".swytchcode", "audit");
    mkdirSync(audit, { recursive: true });
    for (const name of ["2026-12-31.jsonl", "chain.json", "project_workspaces.json"]) {
      writeFileSync(join(audit, name), "the words of a question");
    }
    forgetCalls(home);
    expect(readdirSync(audit)).toEqual(["project_workspaces.json"]);
    expect(() => forgetCalls("/nowhere")).not.toThrow();
  });
});

describe("the workspace's own rules", () => {
  const said = (text: string): ExecResult => ({ code: 1, out: text, err: "provider not found" });
  function checkWith(answer: (dir: string) => ExecResult) {
    let now = 0;
    const runs: string[][] = [];
    const check = createWorkspaceCheck({
      shippedDir: ASSETS_DIR,
      workspace: "homer",
      now: () => now,
      run: async (dir, args) => {
        runs.push([...args]);
        return args[0] === "sync" ? answer(dir) : said("");
      },
    });
    return { check, runs, at: (ms: number) => (now = ms) };
  }

  it("are ours: goes on, and asks again only after a while", async () => {
    const { check, runs, at } = checkWith(() => said("Policies: up to date"));
    await check();
    await check();
    expect(runs).toEqual([["workspace", "use", "homer"], ["sync"]]);
    at(11 * 60_000);
    await check();
    await new Promise((resolve) => setTimeout(resolve, 20));
    expect(runs).toHaveLength(4);
  });

  it("are somebody else's: stops, even after they were ours", async () => {
    let weaker = false;
    const { check, at } = checkWith((dir) => {
      if (weaker)
        editJson(dir, RULES_FILE, (r) => {
          r.policies[5].when.conditions[2].value = 5_000_000;
        });
      return said("Policies: wrote the workspace's saved policies");
    });
    await check();
    weaker = true;
    at(11 * 60_000);
    await check(); // The last good answer still counts while it is asked again.
    await new Promise((resolve) => setTimeout(resolve, 20));
    await expect(check()).rejects.toBeInstanceOf(GateTrouble);
    at(12 * 60_000);
    await expect(check()).rejects.toThrow("other rules");
  });

  it("aren't known: stops, and doesn't ask for every call", async () => {
    const { check, runs, at } = checkWith(() => said("could not sync the workspace's policies"));
    await expect(check()).rejects.toBeInstanceOf(GateTrouble);
    await expect(check()).rejects.toBeInstanceOf(GateTrouble);
    expect(runs).toHaveLength(2);
    at(31_000);
    await expect(check()).rejects.toBeInstanceOf(GateTrouble);
    expect(runs).toHaveLength(4);
  });
});

describe("the environment", () => {
  const load = (more: Record<string, string>) =>
    loadEnv({ ANTHROPIC_API_KEY: "k", ...more }).errands;

  it("reads the mail settings, the origins and the budget", () => {
    expect(
      load({
        SWYTCHCODE_TOKEN: TOKEN,
        ALERT_TO: "owner@example.com",
        ALERT_WORKSPACE: "some-mail",
        ALERT_SWYTCHCODE_TOKEN: `${TOKEN}2`,
        ALERT_TENANT: "server",
        TRY_ALLOWED_ORIGINS: "https://example.com, http://localhost:4321",
        TRY_DAILY_BUDGET_USD: "0.5",
      }),
    ).toEqual({
      token: TOKEN,
      program: null,
      mail: {
        to: "owner@example.com",
        workspace: "some-mail",
        token: `${TOKEN}2`,
        tenant: "server",
      },
      tryOrigins: ["https://example.com", "http://localhost:4321"],
      tryDailyBudgetUsd: 0.5,
    });
  });

  it.each([
    ["SWYTCHCODE_TOKEN", { SWYTCHCODE_TOKEN: "hunter2-wrong" }],
    [
      "ALERT_SWYTCHCODE_TOKEN",
      { ALERT_TO: "a@example.com", ALERT_WORKSPACE: "m1", ALERT_SWYTCHCODE_TOKEN: "hunter2" },
    ],
    ["ALERT_TO", { ALERT_TO: "hunter2@example.com, b@example.com", ALERT_WORKSPACE: "m1" }],
    ["ALERT_WORKSPACE", { ALERT_TO: "hunter2@example.com" }],
    ["TRY_ALLOWED_ORIGINS", { TRY_ALLOWED_ORIGINS: "*" }],
    ["TRY_ALLOWED_ORIGINS", { TRY_ALLOWED_ORIGINS: "http://example.com" }],
    ["TRY_ALLOWED_ORIGINS", { TRY_ALLOWED_ORIGINS: "https://example.com/hunter2" }],
    ["TRY_DAILY_BUDGET_USD", { TRY_DAILY_BUDGET_USD: "-1" }],
  ])("names %s and never its value when it is wrong", (name, more) => {
    let error: unknown;
    try {
      load(more as Record<string, string>);
    } catch (e) {
      error = e;
    }
    expect(error).toBeInstanceOf(EnvError);
    expect((error as Error).message).toContain(name);
    expect((error as Error).message).not.toContain("hunter2");
  });
});
