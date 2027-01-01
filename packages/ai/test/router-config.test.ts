import { describe, expect, it } from "vitest";
import {
  AdapterAllowsClassEError,
  PrivacyGateError,
  TaskPrivacyClassEError,
  TaskWithoutCandidatesError,
  UnknownAdapterError,
  UnknownRouterTaskError,
} from "../src/errors";
import { FakeAdapter } from "../src/fake-adapter";
import type { PrivacyClass } from "../src/privacy";
import { validateRouterConfig } from "../src/router-config";
import type { RouterConfig } from "../src/types";

function task(name: string, privacy: PrivacyClass) {
  return { name, privacy };
}

describe("validateRouterConfig", () => {
  it("passes a well-formed config: every registered task has candidates naming a registered adapter allowed its class", () => {
    const adapter = new FakeAdapter({ id: "fake", allowedPrivacy: ["A", "H"], script: [] });
    const router: RouterConfig = { extract_money: [{ adapter: "fake", model: "fake-1" }] };

    expect(() =>
      validateRouterConfig([task("extract_money", "A")], { fake: adapter }, router),
    ).not.toThrow();
  });

  it("throws UnknownRouterTaskError when a router key is not a registered task", () => {
    const adapter = new FakeAdapter({ id: "fake", allowedPrivacy: ["A"], script: [] });
    const router: RouterConfig = { not_a_real_task: [{ adapter: "fake", model: "fake-1" }] };

    expect(() =>
      validateRouterConfig([task("extract_money", "A")], { fake: adapter }, router),
    ).toThrow(UnknownRouterTaskError);
  });

  it("throws TaskWithoutCandidatesError when a registered task has no router entry at all", () => {
    const adapter = new FakeAdapter({ id: "fake", allowedPrivacy: ["A"], script: [] });
    const router: RouterConfig = {};

    expect(() =>
      validateRouterConfig([task("extract_money", "A")], { fake: adapter }, router),
    ).toThrow(TaskWithoutCandidatesError);
  });

  it("throws TaskWithoutCandidatesError when a task's candidate list is empty", () => {
    const adapter = new FakeAdapter({ id: "fake", allowedPrivacy: ["A"], script: [] });
    const router: RouterConfig = { extract_money: [] };

    expect(() =>
      validateRouterConfig([task("extract_money", "A")], { fake: adapter }, router),
    ).toThrow(TaskWithoutCandidatesError);
  });

  it("throws UnknownAdapterError when a candidate names an adapter that isn't registered", () => {
    const router: RouterConfig = { extract_money: [{ adapter: "ghost", model: "x" }] };

    expect(() => validateRouterConfig([task("extract_money", "A")], {}, router)).toThrow(
      UnknownAdapterError,
    );
  });

  it('throws AdapterAllowsClassEError when any registered adapter\'s allowedPrivacy includes "E"', () => {
    const adapter = new FakeAdapter({ id: "fake", allowedPrivacy: ["A", "E"], script: [] });
    const router: RouterConfig = { extract_money: [{ adapter: "fake", model: "fake-1" }] };

    expect(() =>
      validateRouterConfig([task("extract_money", "A")], { fake: adapter }, router),
    ).toThrow(AdapterAllowsClassEError);
  });

  it('throws TaskPrivacyClassEError when a task\'s own privacy is "E"', () => {
    const adapter = new FakeAdapter({ id: "fake", allowedPrivacy: ["A"], script: [] });
    const router: RouterConfig = { extract_secret: [{ adapter: "fake", model: "fake-1" }] };

    expect(() =>
      validateRouterConfig([task("extract_secret", "E")], { fake: adapter }, router),
    ).toThrow(TaskPrivacyClassEError);
  });

  it("throws PrivacyGateError when a candidate adapter's allowedPrivacy doesn't include the task's class", () => {
    const adapter = new FakeAdapter({ id: "fake", allowedPrivacy: ["A"], script: [] });
    const router: RouterConfig = { extract_quote: [{ adapter: "fake", model: "fake-1" }] };

    expect(() =>
      validateRouterConfig([task("extract_quote", "S")], { fake: adapter }, router),
    ).toThrow(PrivacyGateError);
  });
});
