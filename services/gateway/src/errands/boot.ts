/**
 * Puts the mover check together for a running gateway: a folder of its own for Swytchcode to work
 * in, the loopback provider, the gate and the alerts. Answers null when Swytchcode isn't set up,
 * so the rest of the gateway starts without it.
 */
import {
  chmodSync,
  cpSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { rootCertificates } from "node:tls";
import type { TryPaper } from "@homer/contracts";
import { type Alerts, createAlerts, gmailSender, NO_ALERTS } from "./alerts";
import { ASSETS_DIR, findProgram } from "./assets";
import type { ErrandsEnv } from "./env";
import { createExec, runProgram } from "./exec";
import { createGate } from "./gate";
import type { MoverCheckDeps } from "./mover-check";
import { readPapers } from "./practice";
import { type MoverRegistry, startProvider } from "./provider";
import { createWorkspaceCheck } from "./workspace";

export interface Errands extends MoverCheckDeps {
  readonly papers: readonly TryPaper[];
  close(): Promise<void>;
}

export interface StartOptions {
  readonly env: ErrandsEnv;
  readonly registry: MoverRegistry;
  /** In production a key is needed: signed out, Swytchcode counts for nobody and stops soon. */
  readonly production: boolean;
  /** Where the process itself finds things. Only PATH and HOME are read, and passed on. */
  readonly surroundings?: Readonly<Record<string, string | undefined>>;
}

const WORKSPACE = "homer";

/** Swytchcode writes every request it makes, words included, to a file in its home folder. No
 * text from a check may stay in any log, so that file goes after every call. */
export function forgetCalls(home: string): void {
  const dir = join(home, ".swytchcode", "audit");
  try {
    for (const name of readdirSync(dir)) {
      if (/^[0-9-]+\.jsonl$|^chain\.json$/.test(name)) rmSync(join(dir, name), { force: true });
    }
  } catch {
    // There is no such folder before the first call.
  }
}

/** Copies a project to where Swytchcode may write in it. */
function workCopy(from: string, to: string): void {
  mkdirSync(to, { recursive: true });
  cpSync(join(from, ".swytchcode"), join(to, ".swytchcode"), { recursive: true });
}

export async function startErrands(options: StartOptions): Promise<Errands | null> {
  const { env, registry, production, surroundings = process.env } = options;
  const bin = env.program ?? findProgram();
  if (!bin || (production && !env.token)) return null;

  const state = mkdtempSync(join(tmpdir(), "homer-errands-"));
  chmodSync(state, 0o700);
  const certificates = join(state, "roots.pem");
  // The program looks for the system's root certificates, and a slim image has none.
  writeFileSync(certificates, rootCertificates.join("\n"));
  const papers = readPapers(join(ASSETS_DIR, "practice"));

  /** Only what the program needs. Never this process's own surroundings, which hold every key. */
  const environment = (home: string, token: string | null): Record<string, string> => ({
    PATH: surroundings.PATH ?? "/usr/bin:/bin",
    HOME: home,
    TMPDIR: state,
    SSL_CERT_FILE: certificates,
    SWYTCHCODE_NO_TELEMETRY: "1",
    ...(token ? { SWYTCHCODE_TOKEN: token } : {}),
  });
  /** With a key it has a home of its own here. Without one, on somebody's own computer, it is
   * signed in as them, and their files stay theirs. */
  const homeFor = (name: string, token: string | null): { home: string; after: () => void } => {
    if (!token) return { home: surroundings.HOME ?? state, after: () => {} };
    const home = join(state, name);
    mkdirSync(home, { recursive: true });
    return { home, after: () => forgetCalls(home) };
  };

  const provider = await startProvider({ registry });
  const workDir = join(state, "work");
  workCopy(ASSETS_DIR, workDir);
  const own = homeFor("home", env.token);
  const childEnv = environment(own.home, env.token);
  const exec = createExec(
    { bin, cwd: workDir, env: { ...childEnv, SWYTCHCODE_BASE_URL_HOMER_HOMER: provider.url } },
    own.after,
  );
  const gate = createGate({
    shippedDir: ASSETS_DIR,
    workDir,
    exec,
    secret: provider.secret,
    ...(env.token
      ? {
          workspaceReady: createWorkspaceCheck({
            shippedDir: ASSETS_DIR,
            workspace: WORKSPACE,
            run: (cwd, args) => runProgram({ bin, cwd, env: childEnv, timeoutMs: 60_000 }, args),
          }),
        }
      : {}),
  });

  return {
    gate,
    provider,
    alerts: mailAlerts(),
    papers,
    close: async () => {
      await provider.close();
      rmSync(state, { recursive: true, force: true });
    },
  };

  function mailAlerts(): Alerts {
    const { mail } = env;
    if (!mail || !bin) return NO_ALERTS;
    const cwd = join(state, "mail");
    workCopy(join(ASSETS_DIR, "mail"), cwd);
    const file = join(cwd, ".swytchcode", "tooling.json");
    const tooling = JSON.parse(readFileSync(file, "utf8"));
    writeFileSync(file, JSON.stringify({ ...tooling, workspace: mail.workspace }));
    const { home, after } = homeFor("mail-home", mail.token);
    const send = createExec({ bin, cwd, env: environment(home, mail.token) }, after);
    return createAlerts({
      send: gmailSender({
        to: mail.to,
        exec: send,
        ...(mail.tenant ? { tenant: mail.tenant } : {}),
      }),
    });
  }
}
