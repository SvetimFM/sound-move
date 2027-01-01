import { cpSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { ASSETS_DIR } from "../../src/errands/assets";
import type { Exec, ExecCall, ExecResult } from "../../src/errands/exec";

export const RULES_FILE = ".swytchcode/integrations/policies.json";
export const TOOLING_FILE = ".swytchcode/tooling.json";

/** A copy of the shipped project that a test may damage. */
export function projectCopy(): string {
  const dir = mkdtempSync(join(tmpdir(), "homer-test-project-"));
  mkdirSync(dir, { recursive: true });
  cpSync(join(ASSETS_DIR, ".swytchcode"), join(dir, ".swytchcode"), { recursive: true });
  return dir;
}
// biome-ignore lint/suspicious/noExplicitAny: tests reach into the file to damage it
export function editJson(dir: string, file: string, change: (value: any) => unknown): void {
  const path = join(dir, file);
  const value = JSON.parse(readFileSync(path, "utf8"));
  writeFileSync(path, JSON.stringify(change(value) ?? value));
}

/** An exec that answers from a script and remembers what it was asked. */
export function scriptedExec(
  answer: ExecResult | ((call: ExecCall) => ExecResult | Promise<ExecResult>),
) {
  const calls: ExecCall[] = [];
  const exec: Exec = async (call) => {
    calls.push(call);
    return typeof answer === "function" ? answer(call) : answer;
  };
  return { exec, calls };
}
export const yes = (data: unknown = {}, status = 200): ExecResult => ({
  code: 0,
  out: JSON.stringify({ data, status_code: status }),
  err: "",
});
export const no = (...errors: string[]): ExecResult => ({
  code: 6,
  out: "",
  err: errors.map((error) => JSON.stringify({ error })).join("\n"),
});
