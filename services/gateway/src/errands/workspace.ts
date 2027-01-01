/**
 * Whether Swytchcode's own server goes by our rules. In a workspace, what counts is the rules it
 * was last sent, not the file beside us, so with somebody else's rules in there nothing would look
 * wrong. A server's key can only read them, so this asks for them in a copy and compares.
 */
import { cpSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { ExecResult } from "./exec";
import { GateTrouble, readProject } from "./rules";

/** What swytchcode 2.28.5 says when the copy has the workspace's rules now. `sync` always ends with
 * an error about our provider, which isn't in its catalog, so its exit code says nothing. */
const HAS_THEM = [
  "Policies: up to date",
  "Policies: wrote the workspace's saved policies",
  "so policies.json was set back to the workspace's saved policies",
];
const FRESH_MS = 10 * 60 * 1000;
const STALE_MS = 60 * 60 * 1000;
const RETRY_MS = 30 * 1000;

export interface WorkspaceOptions {
  readonly shippedDir: string;
  readonly workspace: string;
  /** Runs the program with the server's key, in this folder. Never with a person's sign-in: for
   * somebody who's signed in, the same command sends our rules there. */
  readonly run: (cwd: string, args: readonly string[]) => Promise<ExecResult>;
  readonly now?: () => number;
}

/** Resolves while the workspace has our rules, and throws GateTrouble when it hasn't or can't say.
 * An answer is good for ten minutes. After that it is asked again beside the calls, and after an
 * hour without an answer nothing goes on. */
export function createWorkspaceCheck(options: WorkspaceOptions): () => Promise<void> {
  const now = options.now ?? Date.now;
  let goodAt = -Infinity;
  let badAt = -Infinity;
  let asking: Promise<void> | null = null;

  const look = async (): Promise<void> => {
    const dir = mkdtempSync(join(tmpdir(), "homer-rules-"));
    try {
      cpSync(join(options.shippedDir, ".swytchcode"), join(dir, ".swytchcode"), {
        recursive: true,
      });
      await options.run(dir, ["workspace", "use", options.workspace]);
      const { out, err } = await options.run(dir, ["sync"]);
      if (!HAS_THEM.some((words) => `${out}${err}`.includes(words))) {
        throw new GateTrouble("the workspace didn't say which rules it has");
      }
      if (readProject(dir).fingerprint !== readProject(options.shippedDir).fingerprint) {
        goodAt = -Infinity; // Other rules. The last good answer doesn't count any more.
        throw new GateTrouble("the workspace has other rules than Homer was built with");
      }
      goodAt = now();
    } catch (error) {
      badAt = now();
      throw error;
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  };
  const ask = (): Promise<void> => {
    asking ??= look().finally(() => {
      asking = null;
    });
    return asking;
  };

  return async () => {
    const age = now() - goodAt;
    const mayAsk = now() - badAt >= RETRY_MS;
    if (age < FRESH_MS) return;
    if (age < STALE_MS) {
      if (mayAsk) ask().catch(() => {});
      return;
    }
    if (!mayAsk && !asking) throw new GateTrouble("the workspace's rules are not confirmed");
    await ask();
  };
}
