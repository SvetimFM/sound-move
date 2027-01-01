import {
  AdapterAllowsClassEError,
  PrivacyGateError,
  TaskPrivacyClassEError,
  TaskWithoutCandidatesError,
  UnknownAdapterError,
  UnknownRouterTaskError,
} from "./errors";
import type { ModelAdapter, RouterConfig, TaskDefinition } from "./types";

/**
 * Validates a router config against the registered tasks and adapters. Run once, at config load
 * (docs/architecture/ai-layer.md, "Router": "Config loading fails on an unknown task name, a task
 * without candidates, an unknown adapter, any adapter that accepts class E, or a task routed to
 * an adapter that isn't allowed its class"). Throws a typed error on the first violation found:
 *
 *  - `UnknownRouterTaskError`: a router key that isn't a registered task
 *  - `TaskWithoutCandidatesError`: a registered task with no candidates (no entry, or an empty list)
 *  - `UnknownAdapterError`: a candidate naming an adapter that isn't registered
 *  - `AdapterAllowsClassEError`: an adapter whose `allowedPrivacy` includes "E"
 *  - `TaskPrivacyClassEError`: a task whose `privacy` is "E"
 *  - `PrivacyGateError`: a candidate adapter whose `allowedPrivacy` doesn't include the task's class
 */
export function validateRouterConfig(
  tasks: readonly Pick<TaskDefinition<unknown, unknown>, "name" | "privacy">[],
  adapters: Readonly<Record<string, ModelAdapter>>,
  router: RouterConfig,
): void {
  for (const adapter of Object.values(adapters)) {
    if (adapter.allowedPrivacy.includes("E")) {
      throw new AdapterAllowsClassEError(adapter.id);
    }
  }

  for (const task of tasks) {
    if (task.privacy === "E") {
      throw new TaskPrivacyClassEError(task.name);
    }
  }

  const taskByName = new Map(tasks.map((task) => [task.name, task]));
  for (const routedTaskName of Object.keys(router)) {
    if (!taskByName.has(routedTaskName)) {
      throw new UnknownRouterTaskError(routedTaskName);
    }
  }

  for (const task of tasks) {
    const candidates = router[task.name] ?? [];
    if (candidates.length === 0) {
      throw new TaskWithoutCandidatesError(task.name);
    }
    for (const candidate of candidates) {
      const adapter = adapters[candidate.adapter];
      if (!adapter) {
        throw new UnknownAdapterError(task.name, candidate.adapter);
      }
      if (!adapter.allowedPrivacy.includes(task.privacy)) {
        throw new PrivacyGateError(task.name, adapter.id, task.privacy);
      }
    }
  }
}
