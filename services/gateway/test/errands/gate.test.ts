import { rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { ASSETS_DIR } from "../../src/errands/assets";
import type { ExecResult } from "../../src/errands/exec";
import { createGate, type StepBody } from "../../src/errands/gate";
import { GateTrouble, TOOLS, type ToolName } from "../../src/errands/rules";
import { editJson, no, projectCopy, RULES_FILE, scriptedExec, TOOLING_FILE, yes } from "./support";

const LOOKUP: StepBody = { check_id: "c", usdot: "99000001", practice: true };

function gateOver(dirs: { shippedDir?: string; workDir?: string }, answer: ExecResult = yes()) {
  const { exec, calls } = scriptedExec(answer);
  const gate = createGate({
    shippedDir: ASSETS_DIR,
    workDir: ASSETS_DIR,
    exec,
    secret: "s",
    ...dirs,
  });
  return { gate, calls };
}

describe("rules that aren't fit to decide stop everything", () => {
  const damage: readonly [string, (dir: string) => void][] = [
    ["the file is missing", (dir) => rmSync(join(dir, RULES_FILE))],
    ["the file is empty", (dir) => writeFileSync(join(dir, RULES_FILE), "")],
    ["the file isn't JSON", (dir) => writeFileSync(join(dir, RULES_FILE), "{ rules")],
    ["the file is a list", (dir) => writeFileSync(join(dir, RULES_FILE), "[]")],
    [
      "there are no rules in it",
      (dir) => editJson(dir, RULES_FILE, (r) => ({ ...r, policies: [] })),
    ],
    ["it is an older version", (dir) => editJson(dir, RULES_FILE, (r) => ({ ...r, version: 1 }))],
    [
      "it allows what no rule names",
      (dir) => editJson(dir, RULES_FILE, (r) => ({ ...r, defaults: { on_no_match: "allow" } })),
    ],
    ["it has no default", (dir) => editJson(dir, RULES_FILE, ({ defaults: _, ...r }) => r)],
    [
      "one rule is gone",
      (dir) =>
        editJson(dir, RULES_FILE, (r) => ({
          ...r,
          policies: r.policies.filter((p: { id: string }) => p.id !== "h5-no-untraceable-money"),
        })),
    ],
    [
      "a second rule allows",
      (dir) =>
        editJson(dir, RULES_FILE, (r) => ({
          ...r,
          policies: [...r.policies, { id: "x-open", target: ["*"], action: { type: "ALLOW" } }],
        })),
    ],
    ["the list of steps is missing", (dir) => rmSync(join(dir, TOOLING_FILE))],
    [
      "a step is missing",
      (dir) =>
        editJson(dir, TOOLING_FILE, (t) => {
          delete t.tools[TOOLS.details];
        }),
    ],
  ];

  it.each(damage)("%s", async (_name, change) => {
    const dir = projectCopy();
    change(dir);
    // Damaged from the start, and damaged only where Swytchcode works.
    for (const dirs of [{ shippedDir: dir, workDir: dir }, { workDir: dir }]) {
      const { gate, calls } = gateOver(dirs);
      await expect(gate.act(TOOLS.lookup, LOOKUP)).rejects.toBeInstanceOf(GateTrouble);
      await expect(gate.ready()).rejects.toBeInstanceOf(GateTrouble);
      expect(calls).toEqual([]);
    }
  });

  it("stops when Swytchcode's copy says something else than the shipped rules", async () => {
    const dir = projectCopy();
    editJson(dir, RULES_FILE, (r) => {
      r.policies[5].when.conditions[2].value = 5_000_000;
    });
    const { gate, calls } = gateOver({ workDir: dir });
    await expect(gate.act(TOOLS.lookup, LOOKUP)).rejects.toThrow(
      "not the ones Homer was built with",
    );
    expect(calls).toEqual([]);
  });

  it("doesn't believe a yes when the rules changed while it was asked", async () => {
    const dir = projectCopy();
    const gate = createGate({
      shippedDir: ASSETS_DIR,
      workDir: dir,
      secret: "s",
      exec: async () => {
        editJson(dir, RULES_FILE, (r) => ({ ...r, policies: r.policies.slice(0, 1) }));
        return yes();
      },
    });
    await expect(gate.act(TOOLS.lookup, LOOKUP)).rejects.toBeInstanceOf(GateTrouble);
  });

  it("stops while the workspace's own rules aren't confirmed", async () => {
    const { exec, calls } = scriptedExec(yes());
    const gate = createGate({
      shippedDir: ASSETS_DIR,
      workDir: ASSETS_DIR,
      exec,
      secret: "s",
      workspaceReady: async () => {
        throw new GateTrouble("other rules");
      },
    });
    await expect(gate.act(TOOLS.lookup, LOOKUP)).rejects.toBeInstanceOf(GateTrouble);
    expect(calls).toEqual([]);
  });
});

describe("only a clear yes is a yes", () => {
  it.each<[string, ExecResult]>([
    ["not signed in", { code: 3, out: "", err: '{"error":"missing credentials"}' }],
    ["no network", { code: 4, out: "", err: '{"error":"dial tcp: secret detail"}' }],
    ["a no without a rule", no("anonymous use is limited to 2 executions")],
    ["a no with nothing said", { code: 6, out: "", err: "" }],
    ["a rule nobody here knows", no('blocked by policy "z9-other": Something else')],
    ["a yes without an answer", { code: 0, out: "", err: "" }],
    ["a yes with a broken answer", { code: 0, out: '{"data":', err: "" }],
    ["a yes without a status", { code: 0, out: '{"data":{}}', err: "" }],
    ["an unknown end", { code: 1, out: '{"data":{},"status_code":200}', err: "" }],
  ])("%s is trouble", async (_name, answer) => {
    const { gate } = gateOver({}, answer);
    const error = await gate.act(TOOLS.lookup, LOOKUP).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(GateTrouble);
    expect((error as Error).message).not.toMatch(/secret detail|credentials|anonymous/);
  });

  it("an answer that isn't a success means the step failed", async () => {
    const { gate } = gateOver({}, yes({ error: "x" }, 500));
    expect(await gate.act(TOOLS.lookup, LOOKUP)).toEqual({ kind: "failed" });
  });

  it("names the gravest rule first, in the words of the shipped file", async () => {
    const said = no(
      'blocked by policy "h7-your-yes": x',
      'blocked by policy "h4-their-own-number": x',
      'blocked by policy "h5-no-untraceable-money": x',
    );
    const verdict = await gateOver({}, said).gate.act(TOOLS.lookup, LOOKUP);
    expect(verdict).toEqual({
      kind: "blocked",
      by: [
        {
          ruleId: "h5-no-untraceable-money",
          ruleSays: "Never by Zelle, wire, cash app, gift card, crypto, cash or money order",
        },
        {
          ruleId: "h4-their-own-number",
          ruleSays: "Only the office number on the federal record, never one from the paperwork",
        },
        {
          ruleId: "h7-your-yes",
          ruleSays: "Only the amount you approved, once, within ten minutes",
        },
      ],
    });
  });

  it("counts a rule that couldn't decide, and no match at all, as a no", async () => {
    const unsure = await gateOver({}, no('policy "h3-on-the-record": type mismatch')).gate.act(
      TOOLS.lookup,
      LOOKUP,
    );
    expect(unsure).toMatchObject({ kind: "blocked", by: [{ ruleId: "h3-on-the-record" }] });
    const none = await gateOver({}, no('blocked by policy "on_no_match": no match')).gate.act(
      TOOLS.lookup,
      LOOKUP,
    );
    expect(none).toMatchObject({ kind: "blocked", by: [{ ruleId: "h1-known-actions" }] });
  });
});

describe("what never reaches Swytchcode", () => {
  it.each<[string, string, StepBody]>([
    ["a public step it would download", "gmail.user.send.create1", { to: "x" }],
    ["a step from an object's own insides", "constructor", {}],
    ["a field too many", TOOLS.lookup, { ...LOOKUP, note: "and the gate code is" }],
    ["a field too few", TOOLS.lookup, { check_id: "c", usdot: "99000001" }],
    ["a number as text", TOOLS.lookup, { ...LOOKUP, practice: "true" }],
    ["two recipients", TOOLS.details, { check_id: "c", to: ["a", "b"] as unknown as string }],
    ["an endless field", TOOLS.details, { check_id: "c", to: "x".repeat(1_001) }],
  ])("%s", async (_name, tool, body) => {
    const { gate, calls } = gateOver({});
    const verdict = await gate.act(tool as ToolName, body);
    expect(verdict).toMatchObject({ kind: "blocked", by: [{ ruleId: "h1-known-actions" }] });
    expect(calls).toEqual([]);
  });
});
