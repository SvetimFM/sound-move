/**
 * Runs `swytchcode exec`, the program whose rules decide every step. The call goes in on stdin,
 * so nothing in it can become an option.
 */
import { spawn } from "node:child_process";
import { GateTrouble } from "./rules";

export interface ExecCall {
  readonly tool: string;
  readonly args: {
    readonly body: Readonly<Record<string, unknown>>;
    readonly headers?: Readonly<Record<string, string>>;
    readonly params?: Readonly<Record<string, string>>;
  };
  /** Whose connected account to use. Only the owner's mail (alerts.ts) has one. */
  readonly tenant?: string;
}
export interface ExecResult {
  readonly code: number;
  readonly out: string;
  readonly err: string;
}
export type Exec = (call: ExecCall) => Promise<ExecResult>;

export interface ProgramOptions {
  readonly bin: string;
  readonly cwd: string;
  readonly env: Readonly<Record<string, string>>;
  readonly timeoutMs?: number;
}

// The longest answer is a mover's record, about 1 KB.
const MAX_OUTPUT_BYTES = 256 * 1024;
const DEFAULT_TIMEOUT_MS = 20_000;

/** Runs the program once. Rejects only with a GateTrouble that quotes nothing it printed. */
export function runProgram(
  options: ProgramOptions,
  args: readonly string[],
  input = "",
): Promise<ExecResult> {
  return new Promise((resolve, reject) => {
    const child = spawn(options.bin, args, {
      cwd: options.cwd,
      env: options.env,
      stdio: ["pipe", "pipe", "pipe"],
      timeout: options.timeoutMs ?? DEFAULT_TIMEOUT_MS,
      killSignal: "SIGKILL",
    });
    const said = { out: "", err: "" };
    const listen = (stream: NodeJS.ReadableStream, to: "out" | "err"): void => {
      stream.setEncoding("utf8").on("data", (chunk: string) => {
        said[to] += chunk;
        if (said[to].length > MAX_OUTPUT_BYTES) child.kill("SIGKILL");
      });
    };
    listen(child.stdout, "out");
    listen(child.stderr, "err");
    child.on("error", () => reject(new GateTrouble("its program did not start")));
    child.on("close", (code) =>
      code === null
        ? reject(new GateTrouble("its program did not finish"))
        : resolve({ code, ...said }),
    );
    // It may say no before it has read everything.
    child.stdin.on("error", () => {});
    child.stdin.end(input);
  });
}

export function createExec(options: ProgramOptions, after: () => void = () => {}): Exec {
  return async ({ tenant, ...call }) => {
    try {
      const args = ["exec", "--json", ...(tenant ? ["--tenant", tenant] : [])];
      return await runProgram(options, args, JSON.stringify(call));
    } finally {
      after();
    }
  };
}
