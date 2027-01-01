import {
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { runEvalCommand } from "../src/run-command";

// Never consult a developer's environment or private examples. No provider can
// send a request, even in tests that deliberately select the live route.
const provider = vi.hoisted(() => ({ created: vi.fn(), requested: vi.fn() }));
vi.mock("@homer/ai", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@homer/ai")>();
  const blocked = (id: string) =>
    class {
      readonly id = id;
      readonly allowedPrivacy = ["A", "H", "S"];
      constructor(options: { apiKey: string }) {
        provider.created(options.apiKey);
      }
      async generate(request: { model: string; effort?: string }) {
        provider.requested(request.model, request.effort);
        throw new actual.AdapterError(id, "blocked by the test", false);
      }
    };
  return {
    ...actual,
    AdaptionAdapter: blocked("adaption"),
    AnthropicAdapter: blocked("anthropic"),
  };
});

const packageRoot = join(dirname(fileURLToPath(import.meta.url)), "..");
const examples = join(packageRoot, "corpus");
const exampleKey = readFileSync(join(packageRoot, "../../.env.example"), "utf8")
  .match(/^ADAPTION_API_KEY=(.+)$/m)?.[1]
  ?.trim();
if (!exampleKey?.startsWith("replace-with-")) throw new Error("Missing provider example");
const configured = "test-only-provider";
const automatic = ["inventory_from_capture", "walkthrough_step"];
const privateTasks = [...automatic, "box_contents_step"];
const routerDefaults = ["extract_quote", "classify_document"];
const scriptedDefaults = [
  ...privateTasks,
  "extract_rental_reservation",
  "mover_check",
  "packing_guidance",
  "plan_packing",
];
const all = [...routerDefaults, ...scriptedDefaults];

let root: string;
let privateDir: string;

beforeEach(() => {
  vi.clearAllMocks();
  root = mkdtempSync(join(tmpdir(), "homer-eval-"));
  privateDir = join(root, "corpus-private");
  mkdirSync(privateDir);
});

afterEach(() => rmSync(root, { recursive: true, force: true }));

function blockPrivateReads() {
  // Reading any of these as a directory fails immediately.
  for (const task of privateTasks) writeFileSync(join(privateDir, task), "do not open");
}

function prepare(task: string, target = join(root, "corpus")) {
  cpSync(join(examples, task), join(target, task), { recursive: true });
}

function run(task: string, key: string | undefined, ...args: string[]) {
  // Effectively unpaced: these runs never reach a provider.
  const source = { ADAPTION_API_KEY: key, EVAL_REQUESTS_PER_MINUTE: "1e12" };
  return runEvalCommand(["run", task, ...args], root, source);
}

async function report(task: string, key: string | undefined, ...args: string[]) {
  return readFileSync(await run(task, key, ...args), "utf8");
}

function expectOffline() {
  expect(provider.created).not.toHaveBeenCalled();
  expect(provider.requested).not.toHaveBeenCalled();
}

function expectNoReport() {
  for (const folder of ["reports", "reports-private"]) {
    const reports = join(root, folder);
    expect(existsSync(reports) ? readdirSync(reports) : []).toEqual([]);
  }
}

describe("offline evaluation", () => {
  it.each(all)("uses just the scripted %s fixtures even with a configured key", async (task) => {
    blockPrivateReads();
    prepare(task);
    const text = await report(task, configured, "--candidates", "fake:smoke-1");
    expectOffline();
    expect(text).toContain("smoke-1");
    expect(text).toMatch(/scripted/i);
    expect(text).not.toContain(configured);
  });

  it.each(scriptedDefaults)("keeps the %s default local with a copied key", async (task) => {
    blockPrivateReads();
    prepare(task);
    for (const key of [exampleKey, "  replace-with-a-different-example  ", undefined, "  "]) {
      expect(await report(task, key)).toContain("smoke-1");
      expectOffline();
    }
  });

  it.each(automatic)("does not create a %s provider for an empty private folder", async (task) => {
    prepare(task);
    mkdirSync(join(privateDir, task));
    expect(await report(task, configured)).toContain("smoke-1");
    expectOffline();
  });

  it.each([...routerDefaults, "inventory_from_capture"])(
    "supplies a complete script to every %s candidate",
    async (task) => {
      prepare(task);
      const text = await report(task, undefined, "--candidates", "fake:first,fake:second");
      expect(text).toMatch(/\| fake \| first \| [1-9]\d* \| 0 \|/);
      expect(text).toMatch(/\| fake \| second \| [1-9]\d* \| 0 \|/);
      expectOffline();
    },
  );
});

describe("validate the request before opening a corpus", () => {
  it.each(routerDefaults)("rejects a copied key for the live %s default", async (task) => {
    prepare(task);
    await expect(run(task, exampleKey)).rejects.toThrow(/ADAPTION_API_KEY/);
    expectOffline();
    expectNoReport();
  });

  it.each(all.filter((task) => task !== "walkthrough_step"))(
    "rejects explicit live %s with a missing or copied key",
    async (task) => {
      blockPrivateReads();
      for (const key of [undefined, exampleKey]) {
        await expect(run(task, key, "--candidates", "adaption:trial")).rejects.toThrow(
          /ADAPTION_API_KEY/,
        );
      }
      expectOffline();
      expectNoReport();
    },
  );

  it.each(["ANTHROPIC_CUSTOM_HEADERS", "NODE_DEBUG"])(
    "declines live comparisons with %s before private reads but still allows rehearsal",
    async (setting) => {
      blockPrivateReads();
      const task = "inventory_from_capture";
      const source = { ADAPTION_API_KEY: configured, [setting]: "imaginary-test-value" };
      await expect(runEvalCommand(["run", task], root, source)).rejects.toThrow(
        `Unset ${setting} before provider evaluation`,
      );
      expectNoReport();
      prepare(task);
      const path = await runEvalCommand(["run", task, "--candidates", "fake:local"], root, source);
      expect(readFileSync(path, "utf8")).toContain("| fake | local |");
      expectOffline();
    },
  );

  it("never labels a scripted walkthrough as a provider run", async () => {
    prepare("walkthrough_step");
    await expect(
      run("walkthrough_step", configured, "--candidates", "adaption:trial"),
    ).rejects.toThrow(/walkthrough_step/);
    expectOffline();
    expectNoReport();
  });

  it("requires separate private and scripted box sessions", async () => {
    blockPrivateReads();
    await expect(
      run("box_contents_step", configured, "--candidates", "fake:test,adaption:trial"),
    ).rejects.toThrow(/separate/i);
    expectOffline();
    expectNoReport();
  });

  it.each(
    [
      ["--candidate", "fake:demo"],
      ["--candidates"],
      ["--candidates", ""],
      ["--candidates", "fake:demo", "--candidates", "adaption:trial"],
      ["--candidates", "fake:demo:extra"],
      ["--candidates", "fake:  "],
      ["--candidates", "adaption:--help"],
      ["--candidates", "adaption:trial@"],
      ["--candidates", "adaption:trial@none"],
      ["--candidates", "adaption:trial@low@high"],
      ["--candidates", "fake:demo,"],
      ["--candidates", "fake:demo", "extra"],
      ["--candidates", "constructor:test"],
      ["--candidates", "fake:demo\n|extra"],
      ["--candidates", "adaption:trial,not-an-adapter:example"],
    ].map((args) => ({ args })),
  )("never falls through to a live default for $args", async ({ args }) => {
    prepare("inventory_from_capture", privateDir);
    prepare("inventory_from_capture");
    await expect(run("inventory_from_capture", configured, ...args)).rejects.toThrow(
      /--candidates/,
    );
    expectOffline();
    expectNoReport();
  });
});

describe("deliberate provider selection with a blocked adapter", () => {
  it("uses Anthropic's own routes when that is the only key", async () => {
    prepare("classify_document");
    const path = await runEvalCommand(["run", "classify_document"], root, {
      ANTHROPIC_API_KEY: configured,
      EVAL_REQUESTS_PER_MINUTE: "1e12",
    });
    const text = readFileSync(path, "utf8");
    expect(text.match(/^\| anthropic \| claude/gm)?.length).toBeGreaterThanOrEqual(2);
    expect(text).not.toContain("| adaption |");
  });

  it("asks for the key of the provider that was named", async () => {
    prepare("mover_check");
    await expect(run("mover_check", configured, "--candidates", "anthropic:trial")).rejects.toThrow(
      /ANTHROPIC_API_KEY/,
    );
    expectOffline();
    expectNoReport();
  });

  it("runs provider models side by side at the effort asked for, and says so", async () => {
    prepare("mover_check");
    const text = await report(
      "mover_check",
      configured,
      "--candidates",
      "adaption:one,adaption:two@high",
    );
    expect(provider.created).toHaveBeenCalledTimes(1);
    expect(provider.requested).toHaveBeenCalledWith("one", undefined);
    expect(provider.requested).toHaveBeenCalledWith("two", "high");
    expect(text).toContain("| adaption | one |");
    expect(text).toContain("| adaption | two@high |");
    const calls = text.slice(text.indexOf("## Calls"));
    expect(calls).toMatch(/\| adaption \| one \|[\s\S]*\| adaption \| two@high \|/);
    expect(text).toMatch(/blocked by the test/);
    expect(text).not.toContain(configured);
  });

  it.each(["", "0", "-3", "many"])("refuses a rate limit of %j", async (value) => {
    prepare("mover_check");
    await expect(
      runEvalCommand(["run", "mover_check"], root, { EVAL_REQUESTS_PER_MINUTE: value }),
    ).rejects.toThrow(/EVAL_REQUESTS_PER_MINUTE/);
    expectNoReport();
  });

  it.each(routerDefaults)("uses configured router defaults for %s", async (task) => {
    prepare(task);
    blockPrivateReads();
    const text = await report(task, configured);
    expect(provider.requested).toHaveBeenCalled();
    expect(text.match(/\| adaption \|/g)?.length).toBeGreaterThanOrEqual(2);
    expect(text).not.toContain("smoke-1");
  });

  it.each(automatic)("preserves the configured %s private comparison", async (task) => {
    prepare(task, privateDir);
    const text = await report(task, `  ${configured}  `);
    expect(provider.created).toHaveBeenCalledWith(configured);
    expect(provider.requested).toHaveBeenCalled();
    expect(text).toContain("| adaption |");
    expect(text).not.toContain("smoke-1");
    expect(text).not.toContain(configured);
  });

  it("distinguishes an explicit inventory model on checked-in cases from a replay", async () => {
    blockPrivateReads();
    prepare("inventory_from_capture");
    const text = await report(
      "inventory_from_capture",
      configured,
      "--candidates",
      "adaption:trial",
    );
    expect(provider.requested).toHaveBeenCalled();
    expect(text).toContain("| adaption | trial |");
    expect(text).toMatch(/synthetic|checked-in/i);
    expect(text).not.toMatch(/FakeAdapter|scripted/i);
  });

  it("keeps a per-box report out of the shared folder and preserves the day's scripted run", async () => {
    const task = "box_contents_step";
    prepare(task);
    prepare(task, privateDir);
    const replay = await run(task, undefined);
    const before = readFileSync(replay, "utf8");
    expect(dirname(replay)).toBe(join(root, "reports"));
    expect(before).toContain("kitchen-padded");
    const personal = await run(task, configured, "--candidates", "adaption:trial");
    expect(dirname(personal)).toBe(join(root, "reports-private"));
    expect(readFileSync(replay, "utf8")).toBe(before);
    const text = readFileSync(personal, "utf8");
    expect(text).toContain("Keep the results private");
    expect(text).not.toContain("kitchen-padded");
    expect(text).toMatch(/\| trial \| 5 \|/);
    if (process.platform !== "win32") {
      expect(statSync(personal).mode & 0o077).toBe(0);
      expect(statSync(dirname(personal)).mode & 0o077).toBe(0);
    }
  });

  it("keeps private folder names out of box reports", async () => {
    const name = "fictional-household";
    cpSync(
      join(examples, "box_contents_step", "kitchen-padded"),
      join(privateDir, "box_contents_step", name),
      { recursive: true },
    );
    const text = await report("box_contents_step", configured, "--candidates", "adaption:trial");
    expect(provider.requested).toHaveBeenCalled();
    expect(text).toContain("trial");
    expect(text).not.toContain(name);
  });

  it.each(privateTasks)("keeps private names out of %s loading errors", async (task) => {
    const name = "fictional-household";
    mkdirSync(join(privateDir, task, name), { recursive: true });
    const flags = task === "box_contents_step" ? ["--candidates", "adaption:trial"] : [];
    await expect(run(task, configured, ...flags)).rejects.toMatchObject({
      message: `Could not load private cases for ${task}. Check the folder and case files locally.`,
    });
    expectOffline();
    expectNoReport();
  });
});

describe("drawn scenes", () => {
  const drawn = ["inventory_from_capture", "walkthrough_step", "box_contents_step"];
  const prepareDrawn = (task: string) =>
    cpSync(join(packageRoot, "corpus-drawn", task), join(root, "corpus-drawn", task), {
      recursive: true,
    });

  it.each(drawn)("sends only drawn %s scenes, and labels the report", async (task) => {
    blockPrivateReads();
    prepareDrawn(task);
    const path = await run(task, configured, "--drawn", "--candidates", "adaption:trial");
    expect(provider.requested).toHaveBeenCalled();
    expect(path).toMatch(/reports\/[\d-]+-[a-z_]+-drawn\.md$/);
    const text = readFileSync(path, "utf8");
    expect(text).toContain("Drawn scenes, not photos.");
    expect(text).not.toMatch(/scripted replay/i);
  });

  it.each([
    ["mover_check", "--drawn", "--candidates", "adaption:trial"],
    ["walkthrough_step", "--drawn"],
    ["walkthrough_step", "--drawn", "--candidates", "fake:one"],
    ["walkthrough_step", "--candidates", "adaption:trial", "--drawn"],
  ])("refuses %s %s %s %s", async (task, ...args) => {
    prepare(task);
    await expect(run(task, configured, ...args.filter((arg) => arg !== undefined))).rejects.toThrow(
      /--drawn|--candidates/,
    );
    expectOffline();
    expectNoReport();
  });
});
