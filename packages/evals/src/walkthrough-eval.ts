/**
 * The session-replay eval runner for walkthrough_step (docs/briefs/core-1-guided-walkthrough.md,
 * "Eval walkthrough_step"; ADR-0009's own "Consequences": "each needs an eval that replays
 * recorded sessions"). Unlike `runEval`/`runInventoryFromCaptureEval` (one call per case), a
 * walkthrough_step case is a *session*: the replay calls the task repeatedly, carrying session
 * state forward itself (known items by ref, guidance history, notes) the way the real app's
 * HomerDomain session reducer will (W2) - a small, eval-only version of that bookkeeping, just
 * enough to drive the replay and score its end state.
 *
 * Offline replay (no provider key): each step's "model response" comes from the case's own
 * scripted `WalkthroughSessionNode.response` (a `ScriptedNodeAdapter`, reconfigured before every
 * `runTask` call rather than consumed in a fixed sequence like `FakeAdapter` - the node visited
 * next depends on what the *previous* node's response actually contained, which a fixed script
 * can't express). A real-adapter run (private corpus + a key) uses the same replay loop with a
 * real `ModelAdapter` instead - nothing about the loop itself is specific to the offline path.
 */

import type { Candidate, ModelAdapter, ModelRequest, ModelResponse, RouterConfig } from "@homer/ai";
import {
  AllCandidatesFailedError,
  allActionsRejected,
  containsSecuritySolicitation,
  filterWalkthroughActions,
  redactWalkthroughActions,
  walkthroughContext,
  walkthroughStep,
} from "@homer/ai";
import type {
  WalkthroughAction,
  WalkthroughAnswer,
  WalkthroughFrame,
  WalkthroughGuidanceRecord,
  WalkthroughKnownItem,
  WalkthroughStepInput,
} from "@homer/contracts";
import { runEvalTask } from "./metered-adapter";
import {
  followUpKey,
  type WalkthroughSessionCase,
  type WalkthroughSessionNode,
} from "./walkthrough-corpus";
import { matchWalkthroughItems } from "./walkthrough-scorers";

/** A session visits at most this many nodes before the replay gives up - guards against a
 * pathological corpus fixture whose follow-ups cycle forever (a real session ends on its own via
 * `room_status: "complete"` or running out of default steps; this is just a safety valve). */
const MAX_STEPS_PER_SESSION = 20;

/** A notes list is capped at 20 entries by the contract (schemas/ai/WalkthroughStepInput.schema.
 * json) - the replay drops the oldest when a session's own notes would exceed it, the same
 * "keep the newest" policy the real session engine (W2) is expected to use. */
const MAX_NOTES = 20;

/**
 * A `ModelAdapter` whose next `generate()` call returns whatever `setNextOutputText` last set -
 * reconfigured before every `runTask` call in the replay loop, rather than consuming a fixed
 * sequence like `FakeAdapter` (packages/ai/src/fake-adapter.ts). Needed because which session
 * node gets visited next is a *runtime* decision (which guide action the model emitted, whether
 * the case defines a matching follow-up) that a pre-built, order-fixed script cannot express.
 * Local to this eval runner - not exported from @homer/ai - since nothing else needs it.
 */
class ScriptedNodeAdapter implements ModelAdapter {
  readonly id = "scripted-node";
  readonly allowedPrivacy = ["A", "H", "S"] as const;
  private nextOutputText = "";
  private callCount = 0;

  setNextOutputText(outputText: string): void {
    this.nextOutputText = outputText;
  }

  get calls(): number {
    return this.callCount;
  }

  async generate(_request: ModelRequest & { model: string }): Promise<ModelResponse> {
    this.callCount += 1;
    return {
      outputText: this.nextOutputText,
      inputTokens: 10,
      outputTokens: 10,
      costMicroUsd: 100,
      latencyMs: 5,
    };
  }
}

export interface WalkthroughSessionScores {
  /** Matched expected items / total expected items, at the session's final known-item state. */
  readonly itemRecall: number;
  /** Matched / total predicted items at session end. */
  readonly itemPrecision: number;
  /** Of the guidance prompts the replay actually followed (a matching follow-up existed), the
   * share whose follow-up frames revealed at least one newly-matched expected item. 1 when no
   * prompt was followed (vacuously - nothing to have been useless). */
  readonly guidanceUsefulness: number;
  /** How many guide actions, across the whole session, repeated a (kind, target) pair that an
   * earlier guidanceHistory record already marked "done" or "skipped" - the no-nag rule's own
   * violation count. 0 for a well-behaved session. */
  readonly repeatedPrompts: number;
  readonly interrupted: boolean;
  readonly steps: number;
  readonly totalCostMicroUsd: number;
  readonly totalLatencyMs: number;
}

interface ReplayState {
  readonly knownItemsByRef: Map<
    string,
    Pick<WalkthroughKnownItem, "label" | "category" | "quantity">
  >;
  readonly guidanceHistory: WalkthroughGuidanceRecord[];
  readonly answers: WalkthroughAnswer[];
  readonly closedIds: Set<string>;
  readonly closedQuestions: Set<string>;
  notes: string[];
  steps: number;
  totalCostMicroUsd: number;
  totalLatencyMs: number;
  promptsFollowed: number;
  promptsUseful: number;
  repeatedPrompts: number;
}

function toKnownItemsInput(state: ReplayState): WalkthroughKnownItem[] {
  return [...state.knownItemsByRef.entries()].slice(-300).map(([ref, item]) => ({
    ref,
    ...item,
    status: "proposed",
  }));
}

function toFrames(
  nodeFrameData: readonly string[],
  respondingToGuidanceId: string | null,
): WalkthroughFrame[] {
  return nodeFrameData.map((data, index) => ({
    index,
    mediaType: "image_jpeg",
    data,
    respondingToGuidanceId: index === 0 ? respondingToGuidanceId : null,
  }));
}

function targetKey(raw: string): string {
  return raw
    .normalize("NFKD")
    .replace(/\p{M}/gu, "")
    .toLowerCase()
    .split(/[^\p{L}\p{N}]+/u)
    .filter(Boolean)
    .join(" ");
}

function recordAnswer(
  state: ReplayState,
  node: WalkthroughSessionNode,
  action: Extract<WalkthroughAction, { type: "ask_user" }>,
): void {
  const key = JSON.stringify([action.aboutRef, targetKey(action.question)]);
  if (state.closedIds.has(action.id) || state.closedQuestions.has(key)) return;
  const decision = node.replies?.find(
    (reply) =>
      reply.id === action.id &&
      reply.question === action.question &&
      reply.aboutRef === action.aboutRef,
  );
  if (!decision) return;
  state.closedIds.add(action.id);
  state.closedQuestions.add(key);
  if (decision.answer === null) return;
  const answer = decision.answer.trim();
  if (
    !answer ||
    Array.from(answer).length > 120 ||
    (action.options.length > 0 && !action.options.includes(answer)) ||
    containsSecuritySolicitation(answer) ||
    walkthroughContext(answer) !== answer
  ) {
    throw new Error("Unusable answer in a walkthrough replay");
  }
  state.answers.push({ questionId: action.id, question: action.question, answer });
  if (state.answers.length > 20) state.answers.shift();
}

type Guide = Extract<WalkthroughAction, { type: "guide" }>;
function applySurvivingActions(
  state: ReplayState,
  actions: readonly WalkthroughAction[],
  node: WalkthroughSessionNode,
): Guide[] {
  const pending: Guide[] = [];
  for (const action of actions) {
    if (action.type === "propose_item") {
      state.knownItemsByRef.set(action.ref, {
        label: action.label,
        category: action.category,
        quantity: action.quantity,
      });
      if (action.refines !== null && action.refines !== action.ref) {
        state.knownItemsByRef.delete(action.refines);
      }
    } else if (action.type === "note") {
      state.notes.push(action.text);
      if (state.notes.length > MAX_NOTES) state.notes = state.notes.slice(-MAX_NOTES);
    } else if (action.type === "ask_user") {
      recordAnswer(state, node, action);
    } else if (action.type === "guide") {
      const key = targetKey(action.target);
      const previous = state.guidanceHistory.find(
        (record) =>
          record.id === action.id ||
          (targetKey(record.target) === key &&
            (record.kind === action.kind || record.outcome === "skipped")),
      );
      if (previous) {
        if (previous.outcome !== "pending") state.repeatedPrompts++;
        continue;
      }
      if (!key) continue;
      pending.push(action);
      state.guidanceHistory.push({
        id: action.id,
        kind: action.kind,
        target: action.target,
        outcome: "pending",
      });
    }
  }
  return pending;
}

function recentGuidance(state: ReplayState, reply: string | null): WalkthroughGuidanceRecord[] {
  const record = reply
    ? state.guidanceHistory.find((h) => h.id === reply && h.outcome === "done")
    : null;
  if (!record) return state.guidanceHistory.slice(-40);
  return [...state.guidanceHistory.filter((h) => h.id !== reply).slice(-39), record];
}

/** Priority order for picking which of this step's own `guide` actions to follow next, when more
 * than one was emitted - "high" first, matching the priority field's own documented meaning
 * (schemas/ai/WalkthroughGuideAction.schema.json). */
const PRIORITY_ORDER: Readonly<Record<string, number>> = { high: 0, normal: 1, low: 2 };

function pickGuideToFollow(
  actions: readonly WalkthroughAction[],
  followUps: ReadonlyMap<string, WalkthroughSessionNode>,
): { guide: Extract<WalkthroughAction, { type: "guide" }>; node: WalkthroughSessionNode } | null {
  const guides = actions
    .filter(
      (action): action is Extract<WalkthroughAction, { type: "guide" }> => action.type === "guide",
    )
    .slice()
    .sort((a, b) => (PRIORITY_ORDER[a.priority] ?? 1) - (PRIORITY_ORDER[b.priority] ?? 1));
  for (const guide of guides) {
    const node = followUps.get(followUpKey(guide.kind, guide.target));
    if (node) return { guide, node };
  }
  return null;
}

function markGuidanceOutcome(state: ReplayState, id: string, outcome: "done" | "skipped"): void {
  const index = state.guidanceHistory.findIndex((record) => record.id === id);
  const record = state.guidanceHistory[index];
  if (index === -1 || !record) return;
  state.guidanceHistory[index] = { ...record, outcome };
}

async function replaySession(
  sessionCase: WalkthroughSessionCase,
  candidate: Candidate,
  adapter: ModelAdapter,
  nextOutputText: ((text: string) => void) | null,
): Promise<WalkthroughSessionScores> {
  const state: ReplayState = {
    knownItemsByRef: new Map(),
    guidanceHistory: [],
    answers: [],
    closedIds: new Set(),
    closedQuestions: new Set(),
    notes: [],
    steps: 0,
    totalCostMicroUsd: 0,
    totalLatencyMs: 0,
    promptsFollowed: 0,
    promptsUseful: 0,
    repeatedPrompts: 0,
  };

  let currentNode: WalkthroughSessionNode | null = sessionCase.steps[0] ?? null;
  let defaultStepIndex = 1;
  let interrupted = currentNode === null;
  let respondingToGuidanceId: string | null = null;
  let followedGuideId: string | null = null;
  const router: RouterConfig = { walkthrough_step: [candidate] };

  while (currentNode && state.steps < MAX_STEPS_PER_SESSION) {
    const input: WalkthroughStepInput = {
      roomKind: sessionCase.roomKind,
      roomLabel: sessionCase.roomLabel,
      stepIndex: state.steps,
      frames: toFrames(currentNode.frameData, respondingToGuidanceId),
      knownItems: toKnownItemsInput(state),
      guidanceHistory: recentGuidance(state, respondingToGuidanceId),
      answers: state.answers,
      notes: state.notes,
      roomPlanSummary: sessionCase.roomPlanSummary,
    };

    nextOutputText?.(JSON.stringify(currentNode.response));

    const matchedBefore = matchWalkthroughItems(
      [...state.knownItemsByRef.values()],
      sessionCase.expected.items,
    ).matchedCount;

    let survivingActions: readonly WalkthroughAction[];
    try {
      const result = await runEvalTask(walkthroughStep, input, {
        adapters: { [candidate.adapter]: adapter },
        router,
      });
      state.steps += 1;
      for (const attempt of result.attempts) {
        state.totalCostMicroUsd += attempt.costMicroUsd;
        state.totalLatencyMs += attempt.latencyMs;
      }
      const filtered = filterWalkthroughActions(result.output.actions, input);
      if (allActionsRejected(result.output.actions.length, filtered)) {
        interrupted = true;
        break;
      }
      survivingActions = redactWalkthroughActions({
        actions: [...filtered.survivingActions],
      }).actions;
    } catch (error) {
      state.steps += 1;
      if (error instanceof AllCandidatesFailedError) {
        for (const attempt of error.attempts) {
          state.totalCostMicroUsd += attempt.costMicroUsd;
          state.totalLatencyMs += attempt.latencyMs;
        }
      }
      interrupted = true;
      break;
    }

    const offered = applySurvivingActions(state, survivingActions, currentNode);

    if (followedGuideId) {
      state.promptsFollowed += 1;
      const matchedAfter = matchWalkthroughItems(
        [...state.knownItemsByRef.values()],
        sessionCase.expected.items,
      ).matchedCount;
      if (matchedAfter > matchedBefore) state.promptsUseful += 1;
      markGuidanceOutcome(state, followedGuideId, "done");
      followedGuideId = null;
    }

    const choice = pickGuideToFollow(offered, sessionCase.followUps);
    if (choice) {
      markGuidanceOutcome(state, choice.guide.id, "done");
      followedGuideId = choice.guide.id;
      respondingToGuidanceId = choice.guide.id;
      currentNode = choice.node;
    } else {
      for (const action of offered) {
        if (action.type === "guide") markGuidanceOutcome(state, action.id, "skipped");
      }
      respondingToGuidanceId = null;
      currentNode = sessionCase.steps[defaultStepIndex] ?? null;
      defaultStepIndex += 1;
    }
  }

  const finalMatch = matchWalkthroughItems(
    [...state.knownItemsByRef.values()],
    sessionCase.expected.items,
  );
  const expectedCount = sessionCase.expected.items.length;
  const predictedCount = state.knownItemsByRef.size;

  return {
    itemRecall: expectedCount > 0 ? finalMatch.matchedCount / expectedCount : 1,
    itemPrecision: predictedCount > 0 ? finalMatch.matchedCount / predictedCount : 1,
    guidanceUsefulness: state.promptsFollowed > 0 ? state.promptsUseful / state.promptsFollowed : 1,
    repeatedPrompts: state.repeatedPrompts,
    interrupted: interrupted || currentNode !== null,
    steps: state.steps,
    totalCostMicroUsd: state.totalCostMicroUsd,
    totalLatencyMs: state.totalLatencyMs,
  };
}

export interface WalkthroughStepCandidateReport {
  readonly adapter: string;
  readonly model: string;
  readonly cases: number;
  readonly failures: number;
  readonly averageItemRecall: number;
  readonly averageItemPrecision: number;
  readonly averageGuidanceUsefulness: number;
  readonly averageRepeatedPrompts: number;
  readonly averageStepsPerRoom: number;
  readonly totalCostMicroUsd: number;
  readonly averageLatencyMs: number;
}

export interface WalkthroughStepEvalReport {
  readonly task: "walkthrough_step";
  readonly candidates: readonly WalkthroughStepCandidateReport[];
}

export interface RunWalkthroughStepEvalDeps {
  /** True for the offline/smoke replay: each step's "model response" comes from the case's own
   * scripted node via `ScriptedNodeAdapter`, never a real provider call. False for a real-model
   * comparison, where `adapters` must already hold a real adapter for every candidate. */
  readonly offline: boolean;
  readonly adapters: Readonly<Record<string, ModelAdapter>>;
}

export async function runWalkthroughStepEval(
  cases: readonly WalkthroughSessionCase[],
  candidates: readonly Candidate[],
  deps: RunWalkthroughStepEvalDeps,
): Promise<WalkthroughStepEvalReport> {
  const candidateReports: WalkthroughStepCandidateReport[] = [];

  for (const candidate of candidates) {
    let totalItemRecall = 0;
    let totalItemPrecision = 0;
    let totalGuidanceUsefulness = 0;
    let totalRepeatedPrompts = 0;
    let totalSteps = 0;
    let totalCostMicroUsd = 0;
    let totalLatencyMs = 0;
    let failures = 0;

    for (const sessionCase of cases) {
      try {
        const scriptedAdapter = deps.offline ? new ScriptedNodeAdapter() : null;
        const adapter = scriptedAdapter ?? deps.adapters[candidate.adapter];
        if (!adapter) {
          throw new Error(`no adapter registered for "${candidate.adapter}"`);
        }
        const scores = await replaySession(
          sessionCase,
          candidate,
          adapter,
          scriptedAdapter ? (text) => scriptedAdapter.setNextOutputText(text) : null,
        );
        if (scores.interrupted) failures += 1;
        totalItemRecall += scores.itemRecall;
        totalItemPrecision += scores.itemPrecision;
        totalGuidanceUsefulness += scores.guidanceUsefulness;
        totalRepeatedPrompts += scores.repeatedPrompts;
        totalSteps += scores.steps;
        totalCostMicroUsd += scores.totalCostMicroUsd;
        totalLatencyMs += scores.totalLatencyMs;
      } catch {
        failures += 1;
      }
    }

    const caseCount = cases.length;
    candidateReports.push({
      adapter: candidate.adapter,
      model: candidate.model,
      cases: caseCount,
      failures,
      averageItemRecall: caseCount > 0 ? totalItemRecall / caseCount : 0,
      averageItemPrecision: caseCount > 0 ? totalItemPrecision / caseCount : 0,
      averageGuidanceUsefulness: caseCount > 0 ? totalGuidanceUsefulness / caseCount : 0,
      averageRepeatedPrompts: caseCount > 0 ? totalRepeatedPrompts / caseCount : 0,
      averageStepsPerRoom: caseCount > 0 ? totalSteps / caseCount : 0,
      totalCostMicroUsd,
      averageLatencyMs: totalSteps > 0 ? totalLatencyMs / totalSteps : 0,
    });
  }

  return { task: "walkthrough_step", candidates: candidateReports };
}
