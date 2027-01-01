/**
 * Loads walkthrough_step's eval corpus - a *session replay* harness (docs/briefs/
 * core-1-guided-walkthrough.md, "Eval walkthrough_step"), unlike the single-shot corpora
 * `loadCorpusCases`/`loadInventoryCorpusCases` load. A session case, under
 * `<corpusRoot>/walkthrough_step/<caseId>/`:
 *
 *  - `meta.json`: `{ roomKind, roomLabel, roomPlanSummary? }`.
 *  - `expected.json`: `{ items: [{ label, category, quantity }] }` - the ground-truth item list
 *    for the whole room, checked against the session's *final* known items (recall/precision).
 *  - `steps/step-0/`, `steps/step-1/`, ... : the "default" frame batches fed in order when the
 *    replay has no guidance prompt to follow - each holds `images/*.jpg` (loaded in
 *    filename-sorted order) and `response.json` (the scripted `WalkthroughStepOutput` this node
 *    "returns" when visited, for the offline FakeAdapter replay).
 *  - `followUps/<slug>/`: an alternate frame batch, keyed by `meta.json`'s `{ kind, target }`,
 *    served instead of the next default step when the model emits a `guide` action for that
 *    exact kind and target - "the replay feeds those frames back when the model asks for them,
 *    which simulates a user who follows prompts" (the brief's own words). Same `images/*.jpg` +
 *    `response.json` shape as a default step.
 *
 * Real-room sessions live in the gitignored `corpus-private/` (same root-swap convention as
 * `loadInventoryCorpusCases`); this loader returns `[]` when `<corpusRoot>/walkthrough_step`
 * does not exist, so a missing private corpus means "none yet", not an error.
 */
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import type { ItemCategory, RoomKind, RoomPlanSummary } from "@homer/contracts";

export interface WalkthroughExpectedItem {
  readonly label: string;
  readonly category: ItemCategory;
  readonly quantity: number;
}

export interface WalkthroughSessionExpected {
  readonly items: readonly WalkthroughExpectedItem[];
}

/** One raw session-output node this replay can visit: the scripted model response for that
 * visit, and the keyframes (as base64 JPEG bytes) to send alongside it. The frame array's own
 * `index`/`respondingToGuidanceId` are filled in by the replay runner at the point each frame
 * actually gets sent (./walkthrough-eval.ts), not stored here - the same frame data is reused
 * however the session graph happens to reach this node. */
/** Only explicit decisions about the exact displayed card can carry
 * into the next request. A null answer means the resident skipped. */
export interface WalkthroughReplayReply {
  readonly id: string;
  readonly aboutRef: string | null;
  readonly question: string;
  readonly answer: string | null;
}

function loadReplies(path: string): WalkthroughReplayReply[] {
  const raw: unknown = JSON.parse(readFileSync(path, "utf8"));
  if (!Array.isArray(raw)) throw new Error("Expected a list of walkthrough replies");
  const seen = new Set<string>();
  return raw.map((entry: unknown) => {
    if (
      !entry ||
      typeof entry !== "object" ||
      !("id" in entry) ||
      typeof entry.id !== "string" ||
      seen.has(entry.id) ||
      !("aboutRef" in entry) ||
      !(entry.aboutRef === null || typeof entry.aboutRef === "string") ||
      !("question" in entry) ||
      typeof entry.question !== "string" ||
      !("answer" in entry) ||
      !(entry.answer === null || typeof entry.answer === "string")
    ) {
      throw new Error("Invalid or duplicate reply in walkthrough replay");
    }
    seen.add(entry.id);
    return {
      id: entry.id,
      aboutRef: entry.aboutRef,
      question: entry.question,
      answer: entry.answer,
    };
  });
}

export interface WalkthroughSessionNode {
  readonly replies?: readonly WalkthroughReplayReply[];
  readonly frameData: readonly string[];
  readonly response: unknown;
}

export interface WalkthroughSessionCase {
  readonly id: string;
  readonly roomKind: RoomKind;
  readonly roomLabel: string;
  readonly roomPlanSummary: RoomPlanSummary | null;
  /** Default frame batches, in order - `steps[0]` always starts the session. */
  readonly steps: readonly WalkthroughSessionNode[];
  /** Follow-up frame batches, keyed by `followUpKey(kind, target)`. */
  readonly followUps: ReadonlyMap<string, WalkthroughSessionNode>;
  readonly expected: WalkthroughSessionExpected;
}

interface WalkthroughCaseMeta {
  readonly roomKind: RoomKind;
  readonly roomLabel: string;
  readonly roomPlanSummary?: RoomPlanSummary | null;
}

interface FollowUpMeta {
  readonly kind: string;
  readonly target: string;
}

const JPEG_EXTENSIONS = [".jpg", ".jpeg"];

/** The key a `guide` action's `(kind, target)` maps to in `WalkthroughSessionCase.followUps` -
 * exported so the replay runner (./walkthrough-eval.ts) builds the exact same key when looking
 * one up, rather than duplicating the join logic. */
export function followUpKey(kind: string, target: string): string {
  return `${kind}:${target}`;
}

function loadImagesAsBase64(imagesDir: string): string[] {
  if (!existsSync(imagesDir)) return [];
  return readdirSync(imagesDir)
    .filter((file) => JPEG_EXTENSIONS.some((ext) => file.toLowerCase().endsWith(ext)))
    .sort()
    .map((file) => readFileSync(join(imagesDir, file)).toString("base64"));
}

function loadNode(nodeDir: string): WalkthroughSessionNode {
  const frameData = loadImagesAsBase64(join(nodeDir, "images"));
  const response = JSON.parse(readFileSync(join(nodeDir, "response.json"), "utf8")) as unknown;
  const path = join(nodeDir, "replies.json");
  return existsSync(path)
    ? { frameData, response, replies: loadReplies(path) }
    : { frameData, response };
}

export function loadWalkthroughCorpusCases(
  corpusRoot: string,
  task: string,
): WalkthroughSessionCase[] {
  const taskRoot = join(corpusRoot, task);
  if (!existsSync(taskRoot)) return [];
  return readdirSync(taskRoot, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => entry.name)
    .sort()
    .map((caseId) => {
      const casePath = join(taskRoot, caseId);
      const meta = JSON.parse(
        readFileSync(join(casePath, "meta.json"), "utf8"),
      ) as WalkthroughCaseMeta;
      const expected = JSON.parse(
        readFileSync(join(casePath, "expected.json"), "utf8"),
      ) as WalkthroughSessionExpected;

      const stepsDir = join(casePath, "steps");
      const steps = readdirSync(stepsDir, { withFileTypes: true })
        .filter((entry) => entry.isDirectory())
        .map((entry) => entry.name)
        .sort()
        .map((stepDir) => loadNode(join(stepsDir, stepDir)));

      const followUps = new Map<string, WalkthroughSessionNode>();
      const followUpsDir = join(casePath, "followUps");
      if (existsSync(followUpsDir)) {
        for (const entry of readdirSync(followUpsDir, { withFileTypes: true })) {
          if (!entry.isDirectory()) continue;
          const followUpDir = join(followUpsDir, entry.name);
          const followUpMeta = JSON.parse(
            readFileSync(join(followUpDir, "meta.json"), "utf8"),
          ) as FollowUpMeta;
          followUps.set(followUpKey(followUpMeta.kind, followUpMeta.target), loadNode(followUpDir));
        }
      }

      return {
        id: caseId,
        roomKind: meta.roomKind,
        roomLabel: meta.roomLabel,
        roomPlanSummary: meta.roomPlanSummary ?? null,
        steps,
        followUps,
        expected,
      };
    });
}
