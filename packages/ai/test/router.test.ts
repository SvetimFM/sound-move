import { describe, expect, it } from "vitest";
import { ADAPTION_MODELS } from "../src/adaption-adapter";
import { safeWalkthroughReference } from "../src/redact-class-e";
import {
  anthropicRouterConfig,
  buildAdapters,
  buildRunDeps,
  DEVICE_RECEIPT_TASKS,
  defaultRouterConfig,
  registeredTasks,
} from "../src/router";

const IMAGE_TASKS = [
  "inventory_from_capture",
  "walkthrough_step",
  "box_contents_step",
  "packing_guidance",
];
const family = (model: string) => /^[a-z]+/.exec(model)?.[0];

describe("defaultRouterConfig (open models hosted by Adaption)", () => {
  const routes = Object.entries(defaultRouterConfig);

  it("routes every registered task, and nothing else", () => {
    expect(Object.keys(defaultRouterConfig).sort()).toEqual(
      registeredTasks.map((task) => task.name).sort(),
    );
    expect(Object.keys(anthropicRouterConfig).sort()).toEqual(
      Object.keys(defaultRouterConfig).sort(),
    );
  });

  it.each(routes)("%s has a priced model first and a fallback from another family", (_t, list) => {
    expect(list.length).toBeGreaterThanOrEqual(2);
    for (const { adapter, model, effort } of list) {
      expect(adapter).toBe("adaption");
      expect(Object.keys(ADAPTION_MODELS)).toContain(model);
      if (effort) expect(ADAPTION_MODELS[model]?.efforts).toContain(effort);
    }
    expect(family(list[1]?.model ?? "")).not.toBe(family(list[0]?.model ?? ""));
  });

  it.each(IMAGE_TASKS)("%s only goes to models that take images", (task) => {
    for (const { model } of defaultRouterConfig[task] ?? []) {
      expect(ADAPTION_MODELS[model]?.images).toBe(true);
    }
  });

  it.each(DEVICE_RECEIPT_TASKS)("%s only uses model names the iPhone's receipt accepts", (task) => {
    for (const { model } of defaultRouterConfig[task] ?? []) {
      expect(safeWalkthroughReference(model)).toBe(true);
    }
    // The rule this guards is real: these two would be refused.
    expect(safeWalkthroughReference("deepseek-v4.1-flash-1017")).toBe(false);
    expect(safeWalkthroughReference("qwen3.5-397b")).toBe(false);
  });
});

describe("anthropicRouterConfig (when its key is the only one)", () => {
  it("routes classify_document to Haiku 4.5 then Sonnet 5, both on the anthropic adapter", () => {
    expect(anthropicRouterConfig.classify_document).toEqual([
      { adapter: "anthropic", model: "claude-haiku-4-5" },
      { adapter: "anthropic", model: "claude-sonnet-5", effort: "low" },
    ]);
  });

  it("routes extract_quote to Sonnet 5 then Opus 5.5, both on the anthropic adapter", () => {
    expect(anthropicRouterConfig.extract_quote).toEqual([
      { adapter: "anthropic", model: "claude-sonnet-5", effort: "high" },
      { adapter: "anthropic", model: "claude-opus-5-5", effort: "high" },
    ]);
  });

  it("routes inventory_from_capture to Sonnet 5 then Opus 5.5, both on the anthropic adapter", () => {
    expect(anthropicRouterConfig.inventory_from_capture).toEqual([
      { adapter: "anthropic", model: "claude-sonnet-5", effort: "high" },
      { adapter: "anthropic", model: "claude-opus-5-5", effort: "high" },
    ]);
  });

  it("routes walkthrough_step to Haiku 4.5 then Sonnet 5 at low effort, both on the anthropic adapter", () => {
    expect(anthropicRouterConfig.walkthrough_step).toEqual([
      { adapter: "anthropic", model: "claude-haiku-4-5" },
      { adapter: "anthropic", model: "claude-sonnet-5", effort: "low" },
    ]);
  });
  it("routes packing_guidance to Sonnet 5 then Opus 5.5 at low effort, both on the anthropic adapter", () => {
    expect(anthropicRouterConfig.packing_guidance).toEqual([
      { adapter: "anthropic", model: "claude-sonnet-5", effort: "low" },
      { adapter: "anthropic", model: "claude-opus-5-5", effort: "low" },
    ]);
  });

  it("routes plan_packing to Sonnet 5 then Opus 5.5, both on the anthropic adapter", () => {
    expect(anthropicRouterConfig.plan_packing).toEqual([
      { adapter: "anthropic", model: "claude-sonnet-5", effort: "high" },
      { adapter: "anthropic", model: "claude-opus-5-5", effort: "high" },
    ]);
  });

  it("never sets effort on claude-haiku-4-5, which rejects the parameter (claude-api skill)", () => {
    for (const candidates of Object.values(anthropicRouterConfig)) {
      for (const candidate of candidates) {
        if (candidate.model === "claude-haiku-4-5") {
          expect(candidate.effort).toBeUndefined();
        }
      }
    }
  });
});

describe("buildAdapters", () => {
  const key = "fake-key-for-construction-only";

  it.each([
    ["adaption", { adaptionApiKey: key }],
    ["anthropic", { anthropicApiKey: key }],
    ["adaption", { adaptionApiKey: key, anthropicApiKey: key }],
    ["anthropic", { adaptionApiKey: null, anthropicApiKey: key }],
  ])("registers %s alone, allowed classes A, H and S but never E", (id, options) => {
    const adapters = buildAdapters(options);
    expect(Object.keys(adapters)).toEqual([id]);
    expect(adapters[id]?.id).toBe(id);
    expect(adapters[id]?.allowedPrivacy).toEqual(["A", "H", "S"]);
  });

  it.each([{}, { adaptionApiKey: null, anthropicApiKey: "" }])(
    "refuses to build with no key",
    (options) => {
      expect(() => buildAdapters(options)).toThrow(/ADAPTION_API_KEY/);
      expect(() => buildRunDeps(options)).toThrow(/ADAPTION_API_KEY/);
    },
  );
});

describe("buildRunDeps", () => {
  it("pairs each provider with its own validated routes", () => {
    const hosted = buildRunDeps({ adaptionApiKey: "fake", anthropicApiKey: "fake" });
    expect(hosted.router).toBe(defaultRouterConfig);
    expect(Object.keys(hosted.adapters)).toEqual(["adaption"]);
    expect(buildRunDeps({ anthropicApiKey: "fake" }).router).toBe(anthropicRouterConfig);
  });
});
