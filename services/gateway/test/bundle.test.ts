/** Builds the bundle the image runs and starts it from another folder, where nothing of the
 * repository is beside it. A file that is read at the start and isn't copied fails here, and not
 * on the server. */
import { type ChildProcess, execFileSync, spawn } from "node:child_process";
import { existsSync, mkdtempSync, readdirSync, rmSync } from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterAll, beforeAll, expect, it } from "vitest";
import { findProgram } from "../src/errands/assets";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const out = join(mkdtempSync(join(tmpdir(), "homer-bundle-")), "app");
let gateway: ChildProcess | undefined;
let url = "";
let printed = "";

beforeAll(async () => {
  const tsdown = join(
    dirname(createRequire(import.meta.url).resolve("tsdown/package.json")),
    "dist",
    "run.mjs",
  );
  execFileSync(process.execPath, [tsdown], {
    cwd: root,
    env: { ...process.env, GATEWAY_OUT_DIR: out },
    stdio: "ignore",
  });
  gateway = spawn(process.execPath, ["index.mjs"], {
    cwd: out,
    env: {
      PATH: process.env.PATH ?? "",
      HOME: out,
      TMPDIR: tmpdir(),
      PORT: "0",
      ANTHROPIC_API_KEY: "test-only",
      SWYTCHCODE_PROGRAM: findProgram() ?? "",
      TRY_ALLOWED_ORIGINS: "https://soundmove.example",
    },
  });
  url = await new Promise<string>((resolve, reject) => {
    const listen = (chunk: Buffer): void => {
      printed += chunk.toString();
      const address = /listening on (http:\S+)/.exec(printed)?.[1];
      if (address) resolve(address);
    };
    gateway?.stdout?.on("data", listen);
    gateway?.stderr?.on("data", listen);
    gateway?.once("exit", () => reject(new Error(`the bundle did not start: ${printed}`)));
  });
}, 60_000);
afterAll(() => {
  gateway?.removeAllListeners("exit").kill("SIGKILL");
  rmSync(dirname(out), { recursive: true, force: true });
});

it("starts on its own, with the mover check and its papers", async () => {
  expect((await fetch(`${url}/health`)).status).toBe(200);
  expect(printed).toContain("mover checks are on");
  const papers = (await (await fetch(`${url}/v1/try/papers`)).json()) as { papers: unknown[] };
  expect(papers.papers).toHaveLength(3);
});

it("holds both Swytchcode projects and no sources, tests or attacks", () => {
  expect(existsSync(join(out, ".swytchcode", "integrations", "policies.json"))).toBe(true);
  expect(existsSync(join(out, "mail", ".swytchcode", "integrations", "policies.json"))).toBe(true);
  expect(readdirSync(out).filter((name) => /src|test|attacks|\.ts$|\.env/.test(name))).toEqual([]);
});
