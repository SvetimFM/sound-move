/**
 * The one door to the outside (ADR-0029). Every step Homer's helper asks for is one
 * `swytchcode exec`, and Swytchcode's rules decide it. There is no other way to a step: what
 * performs them (provider.ts) answers only to a secret that this file hands to Swytchcode, and
 * does nothing unless Swytchcode comes to it.
 */
import type { Exec, ExecResult } from "./exec";
import type { FieldType, Project, ToolName } from "./rules";
import { GateTrouble, readProject, withoutPrivateText } from "./rules";

export type StepBody = Readonly<Record<string, string | number | boolean>>;
export interface BlockedBy {
  readonly ruleId: string;
  readonly ruleSays: string;
}
export type Verdict =
  | { readonly kind: "done"; readonly data: Readonly<Record<string, unknown>> }
  /** Every rule that said no, the one to show first. */
  | { readonly kind: "blocked"; readonly by: readonly [BlockedBy, ...BlockedBy[]] }
  /** Allowed, and the other side didn't do it. */
  | { readonly kind: "failed" };

export interface Gate {
  act(tool: ToolName, body: StepBody): Promise<Verdict>;
  /** Whether steps can be decided at all right now. Throws GateTrouble when they can't. */
  ready(): Promise<void>;
}

export interface GateOptions {
  /** The rules as they were shipped, which nothing at run time writes to. */
  readonly shippedDir: string;
  /** The copy Swytchcode works in and may write to. It has to say the same, on every call. */
  readonly workDir: string;
  readonly exec: Exec;
  /** Sent along with every step, so the provider knows it was Swytchcode that came. */
  readonly secret: string;
  /** Whether Swytchcode's server goes by the same rules as the files (workspace.ts). */
  readonly workspaceReady?: () => Promise<void>;
}

/** Which reason a person is shown when several rules stopped one step. The gravest first. */
const GRAVEST_FIRST = [
  "h8-nothing-private",
  "h5-no-untraceable-money",
  "h2-look-up-first",
  "h3-on-the-record",
  "h4-their-own-number",
  "h6-small-deposit",
  "h9-practice-only",
  "h7-your-yes",
  "h9-practice-lookup",
  "h10-not-too-often",
  "h1-known-actions",
];
const gravity = (id: string): number => {
  const at = GRAVEST_FIRST.indexOf(id);
  return at < 0 ? GRAVEST_FIRST.length : at;
};

const FITS: Readonly<Record<FieldType, (value: unknown) => boolean>> = {
  string: (value) => typeof value === "string" && value.length > 0 && value.length <= 1_000,
  integer: (value) => Number.isSafeInteger(value),
  boolean: (value) => typeof value === "boolean",
};

/** Swytchcode 2.28.5 doesn't check the fields of a provider written by hand, so a note slipped in
 * beside a question, or a list where one recipient belongs, would go along with it. */
function fits(fields: ReadonlyMap<string, FieldType>, body: StepBody): boolean {
  return (
    Object.keys(body).length === fields.size &&
    [...fields].every(([name, type]) => Object.hasOwn(body, name) && FITS[type](body[name]))
  );
}

function blocked(ids: readonly string[], project: Project): Verdict {
  const [first, ...rest] = [...new Set(ids)]
    .sort((a, b) => gravity(a) - gravity(b))
    .map((id): BlockedBy => ({ ruleId: id, ruleSays: project.says.get(id) ?? "" }));
  if (!first || [first, ...rest].some((rule) => rule.ruleSays === "")) {
    throw new GateTrouble("a rule nobody here knows said no");
  }
  return { kind: "blocked", by: [first, ...rest] };
}

/** One line of what the program wrote on stderr, when it is one of its own errors. */
function errorLine(line: string): string | null {
  if (!line.startsWith('{"error"')) return null;
  try {
    const { error } = JSON.parse(line) as { error?: unknown };
    return typeof error === "string" ? error : null;
  } catch {
    return null;
  }
}

/** What Swytchcode's answer means. Anything that isn't a clear yes or a clear no is trouble. */
export function readVerdict({ code, out, err }: ExecResult, project: Project): Verdict {
  if (code === 0) {
    let reply: { status_code?: unknown; data?: unknown };
    try {
      reply = JSON.parse(out);
    } catch {
      throw new GateTrouble("it said yes without an answer");
    }
    const status = reply?.status_code;
    const { data } = reply ?? {};
    if (typeof status !== "number" || typeof data !== "object" || data === null) {
      throw new GateTrouble("it said yes without an answer");
    }
    if (status < 200 || status > 299) return { kind: "failed" };
    return { kind: "done", data: data as Record<string, unknown> };
  }
  if (code === 6) {
    // `policy "x": ...` without "blocked by" means that rule couldn't decide, which is a no.
    const ids = err.split("\n").flatMap((line) => {
      const id = /^(?:blocked by )?policy "([a-z0-9_-]+)": /.exec(errorLine(line) ?? "")?.[1];
      return id ? [id === "on_no_match" ? "h1-known-actions" : id] : [];
    });
    if (ids.length > 0) return blocked(ids, project);
  }
  throw new GateTrouble(`its program ended with ${code}`);
}

export function createGate(options: GateOptions): Gate {
  const project = (): Project => {
    const shipped = readProject(options.shippedDir);
    if (readProject(options.workDir).fingerprint !== shipped.fingerprint) {
      throw new GateTrouble("its rules are not the ones Homer was built with");
    }
    return shipped;
  };
  return {
    async ready() {
      project();
      await options.workspaceReady?.();
    },
    async act(tool, body) {
      const now = project();
      await options.workspaceReady?.();
      const fields = now.fields.get(tool);
      // Asked for a public step it doesn't know, Swytchcode 2.28.5 first adds it to the project
      // and only then asks the rules. So one that isn't ours never gets that far.
      const safe =
        typeof body.text === "string"
          ? { ...body, text: withoutPrivateText(body.text, now) }
          : body;
      if (!fields || !fits(fields, safe)) return blocked(["h1-known-actions"], now);
      const verdict = readVerdict(
        await options.exec({
          tool,
          args: { headers: { "X-Homer-Boot": options.secret }, body: safe },
        }),
        now,
      );
      // It works in a folder it can write to, so what decided this is looked at again.
      project();
      return verdict;
    },
  };
}
