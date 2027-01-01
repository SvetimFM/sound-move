/**
 * The stateless AI gateway's HTTP surface (ADR-0007, docs/architecture/ai-layer.md). Validates
 * input with Ajv, runs it through `runTask`, and returns the verified output - no disk, no
 * database, and nothing in logs beyond run metadata (`./logger.ts`).
 */

import { randomUUID } from "node:crypto";
import type { Attempt, RunDeps, TaskDefinition } from "@homer/ai";
import {
  AdapterError,
  AllCandidatesFailedError,
  boxContentsStep,
  boxTypeHints,
  buildInventoryVerificationReport,
  buildPackingVerificationReport,
  buildQuoteVerificationReport,
  buildReservationReport,
  buildWalkthroughVerificationReport,
  classifyDocument,
  emptyVerificationReport,
  extractQuote,
  extractRentalReservation,
  inventoryFromCapture,
  packingAttempts,
  packingGuidance,
  planPacking,
  redactInventoryCandidates,
  redactPackingGuidanceOutput,
  redactPackingPlan,
  redactWalkthroughActions,
  reservationDocument,
  reviewBoxStep,
  reviewedReservation,
  runTask,
  safeWalkthroughReference,
  TaskTimeoutError,
  toImageAttachment,
  toWalkthroughFrameAttachment,
  validatePackingContext,
  validatePageSequence,
  walkthroughStep,
} from "@homer/ai";
import type {
  DocumentText,
  InventoryFromCaptureInput,
  PackingGuidanceInput,
  VerificationReport,
  WalkthroughStepInput,
} from "@homer/contracts";
import { validateFirstError } from "@homer/contracts";
import type { RegistrationSource } from "@homer/fmcsa";
import type { Context, MiddlewareHandler } from "hono";
import { Hono } from "hono";
import { bearerAuth } from "hono/bearer-auth";
import { bodyLimit } from "hono/body-limit";
import { HTTPException } from "hono/http-exception";
import { timingSafeEqual } from "hono/utils/buffer";
import { decodeAccessToken } from "./auth/credentials";
import { registerAuthRoutes } from "./auth/routes";
import type { Env } from "./env";
import type { Errands } from "./errands/boot";
import {
  MOVER_CHECK_PATH,
  moverCheckConfig,
  registerTryRoutes,
  TRY_PATH,
  type TryOptions,
} from "./errands/routes";
import { GateTrouble } from "./errands/rules";
import { FMCSA_LOOKUP_PATH, handleFmcsaLookup } from "./fmcsa-route";
import type { LogFields, Logger } from "./logger";
import { upgradePackingInput, validateAdvice, validatePlan } from "./packing-input";
import {
  FailedAuthLogSampler,
  type FailedAuthLogSamplerOptions,
  RateLimiter,
  type RateLimiterOptions,
} from "./rate-limit";
import { DailySpendTracker, worstCaseCostMicroUsd } from "./spend-cap";

export interface AppDeps {
  readonly env: Env;
  readonly version: string;
  readonly runDeps: RunDeps;
  readonly logger: Logger;
  /** Where POST /v1/lookups/fmcsa looks (docs/briefs/phase-1d-fmcsa-lookup.md): FMCSA's QCMobile
   * API or its open data. Null/omitted means nowhere - that route then always returns 503
   * ("lookup unavailable"), and every other route is unaffected. Built by the
   * caller (services/gateway/src/index.ts for a real boot; tests construct one with a scripted
   * fetchImpl), the same way `runDeps` is - createApp only wires it to its route. */
  readonly fmcsaClient?: RegistrationSource | null;
  /** What a mover check needs to take steps (ADR-0029): the gate, its loopback provider and the
   * alerts. Null/omitted when Swytchcode isn't set up here - the mover check routes then answer
   * 503, and every other route is unaffected. */
  readonly errands?: Errands | null;
  /** The website's practice route. Overridable only for tests. */
  readonly tryOptions?: TryOptions;
  /** Request body cap in bytes, for classify_document and extract_quote. Default 2 MB. */
  readonly maxBodyBytes?: number;
  /** Request body cap in bytes for inventory_from_capture, which carries up to 10 base64-encoded
   * images and so needs a much larger cap than the text tasks (docs/briefs/phase-1c-inventory-
   * task.md: "its own body cap (about 12 MB)"). Default 12 MB. */
  readonly maxInventoryBodyBytes?: number;
  /** The most decoded bytes one image attachment may be, for inventory_from_capture (docs/briefs/
   * phase-1c-inventory-task.md: "a per-image byte cap"). Checked against `Buffer.byteLength(data,
   * "base64")` - the decoded size, not the (larger) base64 string length. Default 4 MB. */
  readonly maxInventoryImageBytes?: number;
  /** Request body cap in bytes for walkthrough_step, which carries up to 4 base64-encoded
   * keyframes (docs/briefs/core-1-guided-walkthrough.md) - fewer than inventory_from_capture's up
   * to 10 images, so a smaller default body cap than that route's 12 MB. Default 6 MB. */
  readonly maxWalkthroughBodyBytes?: number;
  /** The most decoded bytes one walkthrough_step frame may be - same per-image cap
   * inventory_from_capture uses, checked the same way. Default 4 MB. */
  readonly maxWalkthroughImageBytes?: number;
  /** Request body cap in bytes for packing_guidance (docs/briefs/core-2-3-packing.md Core 3),
   * which carries at most one optional base64-encoded photo - much smaller than
   * inventory_from_capture's up to 10. Default 6 MB. */
  readonly maxPackingGuidanceBodyBytes?: number;
  /** The most decoded bytes packing_guidance's single optional photo may be - same cap and same
   * check as `maxInventoryImageBytes` (`toImageAttachment`), just scoped to one photo instead of
   * up to 10. Default 4 MB. */
  readonly maxPackingGuidancePhotoBytes?: number;
  /** Per-token request-rate and concurrency limits (security review M2). Defaults are
   * conservative but generous for a single internal-build caller. */
  readonly rateLimit?: RateLimiterOptions;
  /** Failed-auth log sampling (security review N7). Overridable only for deterministic tests
   * (an injectable clock) - production always uses the default. */
  readonly failedAuthLogSampling?: FailedAuthLogSamplerOptions;
  /** TestFlight brief / ADR-0008: injectable clock for everything App Attest related - POST
   * /v1/auth/* (challenge/token expiry, single-use tracking) and the task/lookup routes' own
   * access-token expiry check below - overridable only for deterministic tests, so a test that
   * fast-forwards time sees the *same* clock on both sides of "issue a token" / "check whether
   * it's expired yet". Production always uses `Date.now`. */
  readonly authNow?: () => number;
  /** The trust anchor POST /v1/auth/attest verifies the App Attest certificate chain against -
   * defaults to the real `APPLE_APP_ATTEST_ROOT_PEM`. Tests pass a CA chain they generate
   * themselves (the brief: "tests can use a generated CA chain"). */
  readonly authTrustedRootPem?: string;
  /** Per-client-IP limiter options for POST /v1/auth/* - overridable only for deterministic/fast
   * tests; production always uses the default. */
  readonly authIpRateLimit?: RateLimiterOptions;
  /** Security review M1: whether POST /v1/auth/* trusts `Fly-Client-IP` at all - overridable
   * only for tests (which otherwise run with no `FLY_APP_NAME` in their environment); production
   * always defaults to that variable's presence. */
  readonly authTrustFlyClientIpHeader?: boolean;
}

const DEFAULT_MAX_BODY_BYTES = 2 * 1024 * 1024;
const DEFAULT_MAX_INVENTORY_BODY_BYTES = 12 * 1024 * 1024;
const DEFAULT_MAX_INVENTORY_IMAGE_BYTES = 4 * 1024 * 1024;
// Core 1 W1: at most 4 frames per step (vs. inventory_from_capture's up to 10 images), plus a
// much smaller session-context payload (knownItems/guidanceHistory/answers/notes) - 6 MB gives
// headroom over a realistic step (4 downsampled JPEGs well under the per-frame cap) without
// coming anywhere near the per-frame cap's own worst case (4 x 4 MB raw).
const DEFAULT_MAX_WALKTHROUGH_BODY_BYTES = 6 * 1024 * 1024;
const DEFAULT_MAX_WALKTHROUGH_IMAGE_BYTES = 4 * 1024 * 1024;
// Core 3 (docs/briefs/core-2-3-packing.md): packing_guidance carries at most one optional photo,
// so its own body/photo caps are much smaller than inventory_from_capture's (up to 10 images).
const DEFAULT_MAX_PACKING_GUIDANCE_BODY_BYTES = 6 * 1024 * 1024;
const DEFAULT_MAX_PACKING_GUIDANCE_PHOTO_BYTES = 4 * 1024 * 1024;
// Exported only so a test can assert on this default directly (security review R2 informational:
// "give the task-route limiter a maxEntries bound too") - every other consumer still goes through
// `deps.rateLimit ?? DEFAULT_RATE_LIMIT_OPTIONS` below, exactly as before.
export const DEFAULT_RATE_LIMIT_OPTIONS: RateLimiterOptions = {
  bucketCapacity: 60,
  refillPerMs: 1 / 1000, // one request per second
  maxConcurrent: 5,
  // Security review R2 informational ("task-route limiter memory"): unlike the auth routes' own
  // per-IP limiter (`./auth/routes.ts`), every key here already had to pass a genuine App Attest
  // attestation to exist at all (`installId`), so this was left unbounded on the theory that
  // growth is inherently slow. It still never shrinks over the life of the process - bounded the
  // same way, at the same 100,000-entry scale as the used-challenge tracker's own hard cap
  // (`./auth/challenge.ts`), so a device that mints an unbounded number of distinct installs
  // (threat model item 5, docs/architecture/privacy-and-security.md) can't also grow this map
  // without bound. Oldest-evicted-first (`RateLimiter`'s own doc comment): an evicted caller just
  // gets a fresh bucket next time, indistinguishable from its first-ever request.
  maxEntries: 100_000,
};
// Abuse limits (security review M2): a global ceiling on DocumentText.text (enforced by the
// schema itself - schemas/ai/DocumentText.schema.json's maxLength - so this is defense in depth)
// plus a tighter per-task cap, since classify_document only ever looks at the first couple of
// pages (packages/ai/src/tasks/classify-document.ts's minimization) and has no legitimate use for
// a document anywhere near the global limit.
const DEFAULT_MAX_TEXT_LENGTH = 200_000;
const TASK_MAX_TEXT_LENGTH: Readonly<Record<string, number>> = {
  classify_document: 50_000,
  extract_quote: 200_000,
  extract_rental_reservation: 40_000,
  mover_check: 60_000,
};
// Ajv can report many errors for one bad request (security review M2); cap how many we ever
// echo back or hold in memory for the response.
const MAX_AJV_ERROR_DETAILS = 10;

// Security review M2 ("out-of-memory via a large JSON body"): a request body can be technically
// under its byte cap while still containing an enormous number of tiny array/object tokens (for
// example a flat `[{},{},...]` repeated hundreds of thousands of times within 12 MB) - enough to
// make `JSON.parse` itself slow and memory-hungry well before Ajv's schema check ever gets a
// chance to reject it on shape. Counted with a cheap linear scan over the raw text, before
// `JSON.parse` runs at all. Scoped to the route(s) that actually need a large body cap
// (`TaskRouteConfig.maxStructuralTokens`, set only for inventory_from_capture below) -
// classify_document/extract_quote's own 2 MB cap is already small enough that this can't happen.
//
// Security review fix round 2, item 1 (M2 residual): the original version of this check counted
// only "{"/"[" - flat.mts found that a body shaped like `{"roomKind":"living",
// "roomPlanSummary":null,"images":[0,0,0,...]}` has only 2 such characters no matter how many
// millions of flat array elements it holds, so it sailed through this check and still forced
// JSON.parse/Ajv to materialize the whole array. "," is now counted too, which scales with
// element count regardless of nesting depth. A real inventory_from_capture body (10 images, each
// with index/mediaType/data/widthPx/heightPx, plus the 3 top-level fields) has at most ~63 "{"/
// "["/"," characters total outside string literals.
//
// RoomPlan 1 (docs/briefs/roomplan-1-capture-per-room.md): `roomPlanSummary` is now a structured
// RoomPlanSummary object, not free-text, so - unlike the string it replaced, which contributed
// zero structural tokens no matter how much prose it held - a real one *does* add genuine
// structural JSON to the body, bounded by RoomPlanSummary's own `maxItems: 64` on `surfaces` and
// `objects` (schemas/common/RoomPlanSummary.schema.json). A fully-populated summary (64 surfaces,
// 64 objects) contributes about 650 tokens on its own; the limit below adds headroom on top of
// the ~710 a full real body (10 images + a maximal summary) reaches, while staying minuscule next
// to the hundreds of thousands of tokens the flat-array attack this check exists for would need.
const MAX_INVENTORY_STRUCTURAL_TOKENS = 1000;
// Security review M2: a per-gateway-*instance* ceiling on simultaneous inventory_from_capture
// requests, regardless of caller token - distinct from rate-limit.ts's per-token concurrency cap,
// which bounds one caller's own concurrency but not the aggregate (up to 10 images, each up to
// several MB decoded, held in memory at once across every in-flight request combined).
const MAX_INVENTORY_IN_FLIGHT = 3;
// Core 1 W1: the same flat-array/structural-token defense as inventory_from_capture
// (countStructuralTokens below is generic), sized for walkthrough_step's own, much smaller body:
// at most 4 frames (4 fields each) plus up to 300 knownItems, 40 guidanceHistory entries, 20
// answers and 20 notes - comfortably under 3,000 "{"/"["/"," tokens for a maximal real request,
// with headroom on top, same ~1.4x ratio inventory_from_capture's own cap keeps over its real max.
const MAX_WALKTHROUGH_STRUCTURAL_TOKENS = 4000;
// Security review M2 (mirrored for walkthrough_step): a per-instance concurrency cap, distinct
// from the per-token rate limiter. Frames are smaller (at most 4, vs. inventory's up to 10) and
// steps are meant to be frequent (docs/briefs/core-1-guided-walkthrough.md: cadence "at most one
// step every ~2s"), so this allows more simultaneous requests than inventory_from_capture's 3.
const MAX_WALKTHROUGH_IN_FLIGHT = 5;

// Each mover check runs one Swytchcode program at a time. One took 28 MB when measured (2.28.5), and
// the machine has 512 MB. The website has as many of its own, so visitors can't crowd out the app.
const MAX_ERRANDS_IN_FLIGHT = 3;

const CLASSIFY_PATH = "/v1/tasks/classify_document";
const EXTRACT_PATH = "/v1/tasks/extract_quote";
const RESERVATION_PATH = "/v1/tasks/extract_rental_reservation";
const INVENTORY_PATH = "/v1/tasks/inventory_from_capture";
const BOX_STEP_PATH = "/v1/tasks/box_contents_step";
const WALKTHROUGH_PATH = "/v1/tasks/walkthrough_step";
const PLAN_PACKING_PATH = "/v1/tasks/plan_packing";
const PACKING_GUIDANCE_PATH = "/v1/tasks/packing_guidance";

/** The number of "{", "[" or "," characters in `text` that fall *outside* a JSON string literal
 * (security review M2; fix round 2, item 1) - a cheap O(n) scan, no real parsing, so it's safe to
 * run on a body up to the full 12 MB inventory cap before `JSON.parse` ever sees it. String
 * literals are tracked (respecting "\\" escapes) only so a legitimate free-text field full of
 * ordinary prose commas (an item's `label`, say) can never itself trip this check - every
 * character counted here is genuine JSON syntax, which is exactly what scales with a flat array's
 * element count regardless of how deeply nested the body is. */
function countStructuralTokens(text: string): number {
  let count = 0;
  let inString = false;
  let escaped = false;
  for (let i = 0; i < text.length; i += 1) {
    const char = text.charCodeAt(i);
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (char === 0x5c /* "\" */) {
        escaped = true;
      } else if (char === 0x22 /* '"' */) {
        inString = false;
      }
      continue;
    }
    if (char === 0x22 /* '"' */) {
      inString = true;
    } else if (char === 0x7b /* "{" */ || char === 0x5b /* "[" */ || char === 0x2c /* "," */) {
      count += 1;
    }
  }
  return count;
}

function taskNameFromPath(path: string): string {
  if (path === CLASSIFY_PATH) return "classify_document";
  if (path === EXTRACT_PATH) return "extract_quote";
  if (path === RESERVATION_PATH) return "extract_rental_reservation";
  if (path === INVENTORY_PATH) return "inventory_from_capture";
  if (path === BOX_STEP_PATH) return "box_contents_step";
  if (path === WALKTHROUGH_PATH) return "walkthrough_step";
  if (path === PLAN_PACKING_PATH) return "plan_packing";
  if (path === PACKING_GUIDANCE_PATH) return "packing_guidance";
  if (path === FMCSA_LOOKUP_PATH) return "fmcsa_lookup";
  if (path === MOVER_CHECK_PATH) return "mover_check";
  if (path === TRY_PATH) return "mover_check_try";
  return "unknown";
}

function sumAttempts(
  attempts: readonly Attempt[],
): Pick<LogFields, "inputTokens" | "outputTokens" | "costMicroUsd"> {
  return attempts.reduce(
    (totals, attempt) => ({
      inputTokens: totals.inputTokens + attempt.inputTokens,
      outputTokens: totals.outputTokens + attempt.outputTokens,
      costMicroUsd: totals.costMicroUsd + attempt.costMicroUsd,
    }),
    { inputTokens: 0, outputTokens: 0, costMicroUsd: 0 },
  );
}

/** classify_document's and extract_quote's extra validation beyond Ajv's schema check: a
 * tighter per-task text-length cap, and the "[[page N]]" marker sequence (security review
 * L3/L4/N1). Unchanged from before this route handler was generalized to more than one input
 * shape - same checks, same messages, same order. */
export function validateDocumentTextInput(taskName: string, input: DocumentText): string | null {
  const maxTextLength = TASK_MAX_TEXT_LENGTH[taskName] ?? DEFAULT_MAX_TEXT_LENGTH;
  if (input.text.length > maxTextLength) {
    return `document text exceeds the ${maxTextLength}-character limit for this task`;
  }
  return validatePageSequence(input.text, input.pageCount);
}

/** inventory_from_capture's extra validation beyond Ajv's schema check: a per-image byte cap
 * (docs/briefs/phase-1c-inventory-task.md: "a per-image byte cap"), on top of the request body
 * cap already enforced by its own `bodyLimit` middleware and the schema's own per-image
 * `data` maxLength. `Buffer.byteLength(data, "base64")` computes the decoded size without
 * allocating a decoded Buffer, so an oversized image is rejected without ever materializing its
 * decoded bytes.
 *
 * Security review M1/L1: also runs every image through `toImageAttachment` - requiring a
 * genuinely valid JPEG, stripped of metadata, with real dimensions that are both within Homer's
 * 1568px cap and equal to the caller's declared widthPx/heightPx - entirely so a malformed or
 * non-JPEG image is rejected with a clean 400 here, before the spend-cap reservation or any
 * provider call. The sanitized result itself is discarded: `inventoryFromCapture.buildRequest`
 * calls `toImageAttachment` again to build the actual request (defense in depth - the guarantee
 * holds even if this route-level check is ever bypassed or this function's caller changes). */
function validateInventoryInput(
  input: InventoryFromCaptureInput,
  maxImageBytes: number,
): string | null {
  for (const image of input.images) {
    const decodedBytes = Buffer.byteLength(image.data, "base64");
    if (decodedBytes > maxImageBytes) {
      return `image ${image.index} is approximately ${decodedBytes} bytes after decoding, over the ${maxImageBytes}-byte per-image limit`;
    }
    try {
      toImageAttachment(image);
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      return `image ${image.index} is invalid: ${message}`;
    }
  }
  return null;
}

/** walkthrough_step's own extra validation beyond Ajv's schema check - the same per-frame byte
 * cap and real-JPEG check `validateInventoryInput` runs for inventory_from_capture's images,
 * applied to `WalkthroughStepInput.frames` via `toWalkthroughFrameAttachment`. Unlike
 * `InventoryFromCaptureImage`, `WalkthroughFrame` carries no declared `widthPx`/`heightPx`
 * (docs/briefs/core-1-guided-walkthrough.md's step contract lists only `index`, `mediaType`,
 * `data` and `respondingToGuidanceId`), so there is no declared-vs-real dimension cross-check
 * here - only that each frame decodes to a genuine JPEG within Homer's 1568px cap.
 *
 * Security review L3: an action's `frameIndex` is positional - the verifier
 * (verifiers/walkthrough.ts) resolves it against `input.frames.length`, and the prompt tells the
 * model the frames are "indexed 0-N in the order attached below" - but nothing used to stop a
 * caller sending `frames` out of order or with a duplicate `index`, which would silently point a
 * box (or a kept evidence frame for a confirmed item) at the wrong image. Requiring
 * `frames[i].index === i` makes the field's own stated meaning actually true. */
function validateWalkthroughInput(
  input: Pick<WalkthroughStepInput, "frames">,
  maxImageBytes: number,
): string | null {
  for (const [position, frame] of input.frames.entries()) {
    if (frame.index !== position) {
      return `frame at position ${position} has index ${frame.index}; frames must be sent in order, index 0..N-1 matching position`;
    }
    const decodedBytes = Buffer.byteLength(frame.data, "base64");
    if (decodedBytes > maxImageBytes) {
      return `frame ${frame.index} is approximately ${decodedBytes} bytes after decoding, over the ${maxImageBytes}-byte per-frame limit`;
    }
    try {
      toWalkthroughFrameAttachment(frame);
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      return `frame ${frame.index} is invalid: ${message}`;
    }
  }
  return null;
}
/** The camera follows one explicit tap with one new frame. Stable
 * identities are part of the request, so never silently repair duplicates
 * or an ambiguous link. Return generic messages without quoting any values. */
function validateRoomContext(input: WalkthroughStepInput): string | null {
  const unique = (values: string[]) =>
    values.every(safeWalkthroughReference) &&
    values.length === new Set(values.map((v) => v.normalize("NFC"))).size;
  if (
    !unique(input.knownItems.map((item) => item.ref)) ||
    !unique(input.answers.map((value) => value.questionId)) ||
    !unique(input.guidanceHistory.map((record) => record.id))
  ) {
    return "Invalid or duplicate reference in the walkthrough.";
  }
  const done = new Set(
    input.guidanceHistory.filter((record) => record.outcome === "done").map((record) => record.id),
  );
  for (const frame of input.frames) {
    if (frame.respondingToGuidanceId !== null && !done.delete(frame.respondingToGuidanceId)) {
      return "Each follow-up needs a distinct completed guidance prompt.";
    }
  }
  return null;
}

/** packing_guidance's extra validation beyond Ajv's schema check: its single optional photo gets
 * the same per-image byte cap and `toImageAttachment` validity check inventory_from_capture's
 * `validateInventoryInput` runs per image - just scoped to at most one photo instead of up to 10.
 * `null` (no extra error) when the item has no photo at all. */
function validatePackingGuidanceInput(
  input: PackingGuidanceInput,
  maxPhotoBytes: number,
): string | null {
  const photo = input.item.photo;
  if (!photo) return null;
  const decodedBytes = Buffer.byteLength(photo.data, "base64");
  if (decodedBytes > maxPhotoBytes) {
    return `photo is approximately ${decodedBytes} bytes after decoding, over the ${maxPhotoBytes}-byte limit`;
  }
  try {
    toImageAttachment(photo);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    return `photo is invalid: ${message}`;
  }
  return null;
}

/**
 * Generic over both the task's input (`I`) and output (`O`) types so classify_document and
 * extract_quote (input `DocumentText`) and inventory_from_capture (input
 * `InventoryFromCaptureInput`) can share one request-handling skeleton (request id, logging,
 * schema validation, the spend cap, `runTask`'s error mapping) even though the two input shapes
 * need entirely different extra validation beyond Ajv - `validateInput` carries that per-route
 * difference (text length and page sequence for the text tasks; per-image byte size for
 * inventory).
 */
export type TaskRouteConfig<I, O> = TaskRouteOptions<I, O> &
  (
    | { readonly task: TaskDefinition<I, O>; readonly run?: undefined }
    /** A route whose body is more than the model's own input says itself how to run its task. */
    | {
        readonly task: { readonly name: string };
        readonly run: (input: I, signal: AbortSignal) => Promise<TaskOutcome<O>>;
      }
  );

export interface TaskOutcome<O> {
  readonly output: O;
  readonly attempts: readonly Attempt[];
  readonly report?: VerificationReport;
}

interface TaskRouteOptions<I, O> {
  /** Suppress an unverified last-candidate response for tasks requiring strict references. */
  readonly requireConsistency?: boolean;
  /** What to hold against the cap, when it depends on the input. Default: by the task's name. */
  readonly worstCaseMicroUsd?: (input: I) => number;
  /** The schema title to validate the parsed request body against (@homer/contracts). */
  readonly inputSchemaTitle: string;
  /** Extra, task-specific validation beyond what Ajv's schema check already covers. Returns an
   * error message (reported as a 400) or null when `input` is otherwise fine. */
  readonly validateInput: (input: I, legacyPacking: boolean) => string | null;
  /** The response body. A mover check takes its steps here, after the model's cost is settled, so
   * this may take a while, and it may throw a GateTrouble (reported as a 503). */
  readonly buildEnvelope: (
    output: O,
    input: I,
    attempts: readonly Attempt[],
    report: VerificationReport | undefined,
  ) => unknown;
  /** Security review M2: an upper bound on the number of "{"/"["/"," characters (outside string
   * literals) the raw request body may contain, checked before `JSON.parse` ever runs. Omitted
   * for routes whose body cap is already small enough that this can't happen (classify_document,
   * extract_quote) - set only for inventory_from_capture's much larger 12 MB cap. */
  readonly maxStructuralTokens?: number;
  /** Security review fix round 2, item 7: acquires this route's per-instance concurrency slot.
   * Called only once `c.req.text()` below has actually finished reading the full request body -
   * never by an earlier middleware that runs before any byte of the body has arrived - so a
   * stalled upload (a client that sends headers then trickles or withholds the body) can never
   * hold one of a scarce number of slots indefinitely: @hono/node-server's `bodyLimit` trusts a
   * within-cap Content-Length header and never itself reads the stream (node_modules/hono's
   * body-limit middleware), so the actual read happens only here. Returns a release callback, or
   * null when no slot is free right now (reported as a 503). Omitted for routes with no such cap
   * (classify_document, extract_quote - rate-limit.ts's per-token cap is enough for the text
   * routes' much smaller body cap). */
  readonly acquireSlot?: () => (() => void) | null;
}

export const GATE_UNAVAILABLE = "the rules can't be reached right now, so nothing was done";
const ZERO_TOTALS = { inputTokens: 0, outputTokens: 0, costMicroUsd: 0 } as const;

/** Builds a per-instance concurrency slot manager: at most `max` slots outstanding at once,
 * each released exactly once (a double-release is a no-op). Shared by inventory_from_capture's
 * and walkthrough_step's own in-flight caps (security review M2) - same counter-and-closure
 * shape, different `max` and a separate counter per call to this factory. */
export function createInFlightSlotManager(max: number): () => (() => void) | null {
  let inFlight = 0;
  return () => {
    if (inFlight >= max) return null;
    inFlight += 1;
    let released = false;
    return () => {
      if (released) return;
      released = true;
      inFlight -= 1;
    };
  };
}

export async function handleTask<I, O>(
  c: Context,
  deps: AppDeps,
  spendTracker: DailySpendTracker,
  config: TaskRouteConfig<I, O>,
): Promise<Response> {
  const requestId = randomUUID();
  c.header("X-Request-Id", requestId);
  const log = (fields: Omit<LogFields, "requestId" | "task">): void => {
    deps.logger.log({ requestId, task: config.task.name, ...fields });
  };

  const rawText = await c.req.text();

  // Security review fix round 2, item 7: the slot (if this route has one) is acquired only now -
  // after the full body has actually been read - never earlier. See `TaskRouteConfig.acquireSlot`.
  let releaseSlot: (() => void) | null = null;
  if (config.acquireSlot) {
    releaseSlot = config.acquireSlot();
    if (!releaseSlot) {
      log({
        adapter: null,
        model: null,
        ...ZERO_TOTALS,
        latencyMs: 0,
        outcome: "concurrency_limited",
      });
      return c.json(
        // Correctness fix round 1: this message used to hard-code "inventory_from_capture" even
        // when walkthrough_step (or any future route with its own `acquireSlot`) hit this same
        // cap - `config.task.name` names whichever task actually rejected the request.
        { error: `too many ${config.task.name} requests in flight for this gateway instance` },
        503,
      );
    }
  }

  try {
    if (config.maxStructuralTokens !== undefined) {
      const structuralTokens = countStructuralTokens(rawText);
      if (structuralTokens > config.maxStructuralTokens) {
        log({
          adapter: null,
          model: null,
          ...ZERO_TOTALS,
          latencyMs: 0,
          outcome: "validation_error",
        });
        return c.json(
          { error: "request body has too many nested structures to be a legitimate request" },
          400,
        );
      }
    }

    let parsed: unknown;
    try {
      parsed = JSON.parse(rawText);
    } catch {
      log({
        adapter: null,
        model: null,
        ...ZERO_TOTALS,
        latencyMs: 0,
        outcome: "validation_error",
      });
      return c.json({ error: "request body is not valid JSON" }, 400);
    }

    const legacyPacking = upgradePackingInput(config.inputSchemaTitle, parsed);
    const validation = validateFirstError<I>(config.inputSchemaTitle, parsed);
    if (!validation.valid) {
      log({
        adapter: null,
        model: null,
        ...ZERO_TOTALS,
        latencyMs: 0,
        outcome: "validation_error",
      });
      return c.json(
        {
          error: "request body failed validation",
          details: (validation.errors ?? []).slice(0, MAX_AJV_ERROR_DETAILS).map((e) => ({
            path: e.instancePath,
            message: e.message,
          })),
        },
        400,
      );
    }
    const input = validation.data;

    const inputError = config.validateInput(input, legacyPacking);
    if (inputError) {
      log({
        adapter: null,
        model: null,
        ...ZERO_TOTALS,
        latencyMs: 0,
        outcome: "validation_error",
      });
      return c.json({ error: inputError }, 400);
    }

    // Spend cap (security review M2 remainder): checked after request validation (so a malformed
    // request is still a cheap 400, not a 503) but before the model call. Above the cap, this
    // task route refuses to start a new attempt at all - never partially, and never by
    // truncating a candidate already in flight.
    const reservedMicroUsd =
      config.worstCaseMicroUsd?.(input) ?? worstCaseCostMicroUsd(config.task.name);
    const reservedDayKey = spendTracker.tryReserve(reservedMicroUsd);
    if (reservedDayKey === null) {
      log({
        adapter: null,
        model: null,
        ...ZERO_TOTALS,
        latencyMs: 0,
        outcome: "spend_cap_exceeded",
      });
      return c.json(
        { error: "daily spend cap reached for this task on this gateway instance" },
        503,
      );
    }

    // Security review L2: reserve a pessimistic worst-case cost against the cap *now*, before
    // the task actually runs, so a burst of concurrent requests can't all pass the
    // admission check above before any of them has recorded real cost. Every exit below
    // settles this reservation back out against whatever was actually spent
    // (`DailySpendTracker.settle` - `record(actual - reserved)`), so the net effect on the
    // running total is unchanged from before this reservation existed, once a request actually
    // finishes. `reservedDayKey` (security review fix round 2, item 6) identifies which UTC day
    // this reservation was recorded against, so `settle` can net it out against that same day
    // even if a UTC-midnight rollover happens while the task is still running.

    const startedAt = Date.now();
    let result: TaskOutcome<O>;
    try {
      // Security review L2: combines the task's own time budget with the request's own
      // AbortSignal (`c.req.raw.signal`, set by the HTTP layer and aborted on a client
      // disconnect - @hono/node-server wires this to the underlying connection closing), so a
      // client that disconnects mid-request stops an in-flight provider call immediately rather
      // than only once the task's own (much longer) time budget eventually expires.
      const { signal } = c.req.raw;
      result = config.run
        ? await config.run(input, signal)
        : await runTask(config.task, input, deps.runDeps, { signal });
    } catch (error) {
      const latencyMs = Date.now() - startedAt;

      if (error instanceof GateTrouble) {
        // Nothing was asked of a model yet, and without the rules nothing will be.
        spendTracker.settle(reservedMicroUsd, 0, reservedDayKey);
        log({ adapter: null, model: null, ...ZERO_TOTALS, latencyMs, outcome: "gate_unavailable" });
        return c.json({ error: GATE_UNAVAILABLE }, 503);
      }

      if (error instanceof TaskTimeoutError) {
        // Security review fix round 2, item 2: this is also the branch a client disconnect
        // takes (the HTTP signal and the task's own time-budget signal are combined via
        // `AbortSignal.any` in run-task.ts, so both surface here as a TaskTimeoutError). Either
        // way, the in-flight provider call's *real* cost is now unknowable - it may have already
        // been billed by the provider in full even though no response ever came back to record
        // it - so this settles as if the full reservation was spent, never refunding more than
        // whatever was actually, concretely billed by an earlier call in the same attempt
        // (`totals.costMicroUsd`, abort.mts's finding: a bare refund let 10 aborted calls' worth
        // of real spend vanish from the cap entirely).
        const totals = sumAttempts(error.attempts);
        spendTracker.settle(
          reservedMicroUsd,
          Math.max(totals.costMicroUsd, reservedMicroUsd),
          reservedDayKey,
        );
        log({ adapter: null, model: null, ...totals, latencyMs, outcome: "timeout" });
        return c.json({ error: "request timed out" }, 504);
      }
      if (error instanceof AllCandidatesFailedError) {
        const last = error.attempts[error.attempts.length - 1];
        const totals = sumAttempts(error.attempts);
        spendTracker.settle(reservedMicroUsd, totals.costMicroUsd, reservedDayKey);
        log({
          adapter: last?.adapter ?? null,
          model: last?.model ?? null,
          ...totals,
          latencyMs,
          outcome: "provider_error",
        });
        return c.json({ error: "extraction failed on every available model" }, 502);
      }
      if (error instanceof AdapterError) {
        // Security review N5: error.partialCost holds a repair call's already-billed first-call
        // cost (zero for every other AdapterError) - logged here instead of the flat zeros a
        // plain AdapterError used to get, so that cost is never silently dropped from the
        // metadata log or the spend cap. Security review fix round 2, item 2: when this is the
        // terminal candidate of a multi-candidate run, run-task.ts now folds every earlier,
        // escalated candidate's already-billed cost into `partialCost` too, so settling against
        // it here never refunds real spend an earlier candidate in this same run incurred.
        spendTracker.settle(reservedMicroUsd, error.partialCost.costMicroUsd, reservedDayKey);
        log({
          adapter: error.adapter,
          model: null,
          inputTokens: error.partialCost.inputTokens,
          outputTokens: error.partialCost.outputTokens,
          costMicroUsd: error.partialCost.costMicroUsd,
          latencyMs,
          outcome: "provider_error",
        });
        return c.json({ error: "the model provider call failed" }, error.retryable ? 503 : 502);
      }

      // Security review L2: an unanticipated error (anything not already typed above) never got
      // a chance to bill any real cost, so the reservation is refunded in full rather than left
      // charged against the cap until the next UTC midnight reset.
      spendTracker.settle(reservedMicroUsd, 0, reservedDayKey);
      log({ adapter: null, model: null, ...ZERO_TOTALS, latencyMs, outcome: "internal_error" });
      return c.json({ error: "internal error" }, 500);
    }

    const latencyMs = Date.now() - startedAt;
    const last = result.attempts[result.attempts.length - 1];
    const totals = sumAttempts(result.attempts);
    const task = config.task.name;
    if (
      (task === "plan_packing" || task === "packing_guidance") &&
      !packingAttempts(result.attempts, task)
    ) {
      // Withhold invalid metadata as well as the cards. Settle known charges
      // on a failed repair. A suspect accounting value cannot credit the cap.
      const charged =
        result.attempts.every(
          (entry) => Number.isSafeInteger(entry.costMicroUsd) && entry.costMicroUsd >= 0,
        ) && Number.isSafeInteger(totals.costMicroUsd)
          ? totals.costMicroUsd
          : reservedMicroUsd;
      spendTracker.settle(reservedMicroUsd, charged, reservedDayKey);
      log({
        adapter: null,
        model: null,
        ...ZERO_TOTALS,
        costMicroUsd: charged,
        latencyMs,
        outcome: "provider_error",
      });
      return c.json({ error: "could not verify the packing response" }, 502);
    }
    spendTracker.settle(reservedMicroUsd, totals.costMicroUsd, reservedDayKey);
    if (config.requireConsistency && last?.outcome === "inconsistent") {
      log({
        adapter: last.adapter,
        model: last.model,
        ...totals,
        latencyMs,
        outcome: "provider_error",
      });
      return c.json({ error: "could not verify the suggested plan" }, 502);
    }
    const logEnd = (outcome: "success" | "gate_unavailable"): void =>
      log({
        adapter: last?.adapter ?? null,
        model: last?.model ?? null,
        ...totals,
        latencyMs: Date.now() - startedAt,
        outcome,
      });
    let envelope: unknown;
    try {
      envelope = await config.buildEnvelope(result.output, input, result.attempts, result.report);
    } catch (error) {
      if (!(error instanceof GateTrouble)) throw error;
      logEnd("gate_unavailable");
      return c.json({ error: GATE_UNAVAILABLE }, 503);
    }
    logEnd("success");
    return c.json(envelope);
  } finally {
    releaseSlot?.();
  }
}

/**
 * Builds the Hono app. Takes its dependencies as a plain object (rather than reading globals)
 * so tests can construct one with a fake Env, a scripted RunDeps (FakeAdapter) and a capturing
 * Logger, and drive it through `app.request(...)` with no server listening and no network.
 */
export function createApp(deps: AppDeps) {
  const app = new Hono();
  const maxBodyBytes = deps.maxBodyBytes ?? DEFAULT_MAX_BODY_BYTES;
  const maxInventoryBodyBytes = deps.maxInventoryBodyBytes ?? DEFAULT_MAX_INVENTORY_BODY_BYTES;
  const maxInventoryImageBytes = deps.maxInventoryImageBytes ?? DEFAULT_MAX_INVENTORY_IMAGE_BYTES;
  const maxWalkthroughBodyBytes =
    deps.maxWalkthroughBodyBytes ?? DEFAULT_MAX_WALKTHROUGH_BODY_BYTES;
  const maxWalkthroughImageBytes =
    deps.maxWalkthroughImageBytes ?? DEFAULT_MAX_WALKTHROUGH_IMAGE_BYTES;
  const maxPackingGuidanceBodyBytes =
    deps.maxPackingGuidanceBodyBytes ?? DEFAULT_MAX_PACKING_GUIDANCE_BODY_BYTES;
  const maxPackingGuidancePhotoBytes =
    deps.maxPackingGuidancePhotoBytes ?? DEFAULT_MAX_PACKING_GUIDANCE_PHOTO_BYTES;
  // Security review N7: one global sampler per app instance, shared across every rejected
  // request - a flood of failed-auth attempts (no valid token to key a per-caller bucket by)
  // must not produce one log line each.
  const failedAuthSampler = new FailedAuthLogSampler(deps.failedAuthLogSampling);
  // Spend cap (security review M2 remainder): one running total per app instance, shared by
  // every task route.
  const spendTracker = new DailySpendTracker({ capUsd: deps.env.dailySpendCapUsd });

  /** A fresh id per rejection log entry (correctness review 3 / security review M2: auth and
   * body-too-large rejections must actually be logged). These never reach `handleTask` - auth
   * and the body-size limit short-circuit before it - so there is no shared "real" request id to
   * reuse; each rejection is its own, independently loggable event. `concurrency_limited` is not
   * logged through here (security review fix round 2, item 7): that rejection now happens inside
   * `handleTask`, after the body has been read and a real request id already exists, so it uses
   * the ordinary `log()` closure there instead.
   *
   * Security review N7: an `auth_error` rejection is sampled (at most 1 logged per second, plus a
   * count of how many were suppressed since the last one) rather than logged unconditionally -
   * the only outcome here with no caller identity to rate-limit by instead. Every other
   * rejection reason keeps logging every occurrence.
   */
  const logRejection = (
    c: Context,
    outcome: "auth_error" | "body_too_large" | "rate_limited",
  ): void => {
    if (outcome === "auth_error") {
      const sample = failedAuthSampler.record();
      if (!sample.shouldLog) return;
      deps.logger.log({
        requestId: randomUUID(),
        task: taskNameFromPath(c.req.path),
        adapter: null,
        model: null,
        ...ZERO_TOTALS,
        latencyMs: 0,
        outcome,
        suppressedAuthFailures: sample.suppressedSinceLast,
      });
      return;
    }
    deps.logger.log({
      requestId: randomUUID(),
      task: taskNameFromPath(c.req.path),
      adapter: null,
      model: null,
      ...ZERO_TOTALS,
      latencyMs: 0,
      outcome,
    });
  };

  // Auth (TestFlight brief / ADR-0008): a bearer token is either an access token (MACed,
  // verified against GATEWAY_TOKEN_SECRET - `decodeAccessToken` checks the MAC and expiry
  // itself, and never throws) or the dev token (security review L1: optional - when neither is
  // configured, every task route returns 401 rather than the gateway failing to boot). Built on
  // `bearerAuth`'s own `verifyToken` hook rather than a hand-written 401/400 responder, so the
  // existing "missing header" / "malformed header" / "invalid token" messages and status codes
  // (400 for a malformed header, 401 for everything else) are unchanged from before access
  // tokens existed. A successful access token also records `installId` on the context
  // (ADR-0008: "it... keys the rate limiter") for `rateLimit` below to key on, instead of the
  // raw bearer string.
  const devTokens = deps.env.gatewayDevToken;
  const tokenSecrets = deps.env.gatewayTokenSecret;
  const verifyBearerToken = async (tokenValue: string, c: Context): Promise<boolean> => {
    if (tokenSecrets) {
      const accessPayload = decodeAccessToken(
        tokenValue,
        tokenSecrets,
        (deps.authNow ?? Date.now)(),
      );
      if (accessPayload) {
        c.set("installId", accessPayload.installId);
        return true;
      }
    }
    if (devTokens) {
      // Mirrors hono's own `bearerAuth({ token: [...] })` loop (node_modules/hono's bearer-auth
      // middleware) - every entry is compared, none short-circuits the loop early, so which
      // entry (if any) matched is never observable from timing.
      let matched = false;
      for (const candidate of devTokens) {
        if (await timingSafeEqual(candidate, tokenValue)) matched = true;
      }
      if (matched) return true;
    }
    return false;
  };
  const auth: MiddlewareHandler =
    devTokens || tokenSecrets
      ? bearerAuth({
          verifyToken: verifyBearerToken,
          noAuthenticationHeader: {
            message: (c) => {
              logRejection(c, "auth_error");
              return { error: "missing Authorization header" };
            },
          },
          invalidAuthenticationHeader: {
            message: (c) => {
              logRejection(c, "auth_error");
              return { error: "malformed Authorization header" };
            },
          },
          invalidToken: {
            message: (c) => {
              logRejection(c, "auth_error");
              return { error: "invalid token" };
            },
          },
        })
      : async (c) => {
          logRejection(c, "auth_error");
          return c.json({ error: "no dev token configured" }, 401);
        };

  const limit = bodyLimit({
    maxSize: maxBodyBytes,
    onError: (c) => {
      logRejection(c, "body_too_large");
      return c.json({ error: "request body exceeds the size limit" }, 413);
    },
  });
  // inventory_from_capture carries up to 10 base64-encoded images and needs a much larger cap
  // than the text tasks (docs/briefs/phase-1c-inventory-task.md: "its own body cap
  // (about 12 MB)") - its own bodyLimit instance, not the shared `limit` above.
  const inventoryLimit = bodyLimit({
    maxSize: maxInventoryBodyBytes,
    onError: (c) => {
      logRejection(c, "body_too_large");
      return c.json({ error: "request body exceeds the size limit" }, 413);
    },
  });
  // walkthrough_step carries up to 4 base64-encoded frames plus a compact session context - its
  // own, smaller body cap (docs/briefs/core-1-guided-walkthrough.md), not the shared `limit`.
  const walkthroughLimit = bodyLimit({
    maxSize: maxWalkthroughBodyBytes,
    onError: (c) => {
      logRejection(c, "body_too_large");
      return c.json({ error: "request body exceeds the size limit" }, 413);
    },
  });
  // packing_guidance carries at most one optional photo, so its own, smaller body cap - not the
  // shared `limit` (too small for a photo) and not `inventoryLimit` (sized for up to 10 images).
  const packingGuidanceLimit = bodyLimit({
    maxSize: maxPackingGuidanceBodyBytes,
    onError: (c) => {
      logRejection(c, "body_too_large");
      return c.json({ error: "request body exceeds the size limit" }, 413);
    },
  });

  // Abuse limits (security review M2): a token bucket (request rate) plus a concurrency cap,
  // keyed by the caller's own bearer token - holds counters only, never content. Runs after
  // `auth`, so the key is the token `auth` already validated, and unauthenticated traffic never
  // allocates a bucket entry at all. TestFlight brief / ADR-0008: for an access-token caller,
  // `auth` already recorded `installId` (a hash of the key id) on the context - keyed on that
  // instead of the raw bearer string, so a token rotated on refresh doesn't reset this caller's
  // bucket, and the raw access token (which does carry some structure) is never used as a map
  // key. A dev-token caller has no installId, so it falls back to the raw token string exactly
  // as before.
  const limiter = new RateLimiter(deps.rateLimit ?? DEFAULT_RATE_LIMIT_OPTIONS);
  const rateLimit: MiddlewareHandler = async (c, next) => {
    const installId = c.get("installId") as string | undefined;
    const token = installId ?? (c.req.header("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    const release = limiter.tryAcquire(token);
    if (!release) {
      logRejection(c, "rate_limited");
      return c.json({ error: "rate limit exceeded" }, 429);
    }
    try {
      await next();
    } finally {
      release();
    }
  };

  // Security review M2: a per-*instance* concurrency cap on inventory_from_capture specifically
  // (not keyed by token at all - distinct from `rateLimit` above), since up to 10 images, each up
  // to several MB decoded, held in memory across too many simultaneous requests is a much bigger
  // per-request memory footprint than either text-only route. 503, not 429 - this isn't "slow
  // down", it's "this gateway instance has no room for another one of these right now".
  //
  // Security review fix round 2, item 7: this used to be a middleware that ran *before*
  // `inventoryLimit`/`handleTask` ever read the request body - slowbody.mts showed that a client
  // who sends headers (with an in-cap Content-Length) and then stalls or trickles the body holds
  // one of these scarce slots for as long as the stall lasts, since @hono/node-server's
  // `bodyLimit` trusts that header and never itself reads the stream. The counter and its closure
  // now live here, but the slot itself is acquired from inside `handleTask`
  // (`TaskRouteConfig.acquireSlot` below), only once the body has actually been read in full.
  const acquireInventorySlot = createInFlightSlotManager(MAX_INVENTORY_IN_FLIGHT);
  // Core 1 W1: the same per-instance concurrency cap, sized for walkthrough_step's own smaller
  // per-request footprint (at most 4 frames vs. inventory_from_capture's up to 10 images) and
  // higher expected call frequency (see MAX_WALKTHROUGH_IN_FLIGHT's own comment).
  const acquirePlanSlot = createInFlightSlotManager(2);
  const acquireWalkthroughSlot = createInFlightSlotManager(MAX_WALKTHROUGH_IN_FLIGHT);
  const acquireErrandSlot = createInFlightSlotManager(MAX_ERRANDS_IN_FLIGHT);

  app.get("/health", (c) => c.json({ status: "ok", version: deps.version }));

  // POST /v1/auth/{challenge,attest,refresh} (TestFlight brief / ADR-0008): the only routes a
  // request can reach with no access token or dev token at all. Their own small per-client-IP
  // limiter (`./auth/routes.ts`), never the per-token `rateLimit` above - there is no token yet
  // to key by.
  registerAuthRoutes(app, {
    env: deps.env,
    logger: deps.logger,
    ...(deps.authNow !== undefined ? { now: deps.authNow } : {}),
    ...(deps.authTrustedRootPem !== undefined ? { trustedRootPem: deps.authTrustedRootPem } : {}),
    ...(deps.authIpRateLimit !== undefined ? { ipRateLimit: deps.authIpRateLimit } : {}),
    ...(deps.authTrustFlyClientIpHeader !== undefined
      ? { trustFlyClientIpHeader: deps.authTrustFlyClientIpHeader }
      : {}),
  });

  app.post(CLASSIFY_PATH, auth, rateLimit, limit, (c) =>
    handleTask(c, deps, spendTracker, {
      task: classifyDocument,
      inputSchemaTitle: "DocumentText",
      validateInput: (input) => validateDocumentTextInput(classifyDocument.name, input),
      buildEnvelope: (output, _input, attempts) => ({
        output,
        verification: emptyVerificationReport,
        attempts,
      }),
    }),
  );

  app.post(EXTRACT_PATH, auth, rateLimit, limit, (c) =>
    handleTask(c, deps, spendTracker, {
      task: extractQuote,
      inputSchemaTitle: "DocumentText",
      validateInput: (input) => validateDocumentTextInput(extractQuote.name, input),
      // Performance (M3): reuse the report runTask already built once for this request
      // (TaskResult.report) instead of recomputing buildQuoteVerificationReport here - only
      // falls back to recomputing if a result somehow came back without one.
      buildEnvelope: (output, input, attempts, report) => ({
        output,
        verification: report ?? buildQuoteVerificationReport(output, input),
        attempts,
      }),
    }),
  );

  app.post(RESERVATION_PATH, auth, rateLimit, limit, (c) =>
    handleTask(c, deps, spendTracker, {
      task: extractRentalReservation,
      inputSchemaTitle: "DocumentText",
      validateInput: (input) => {
        const issue = validateDocumentTextInput(extractRentalReservation.name, input);
        if (issue) return issue;
        if (
          !reservationDocument(input)
            .text.replace(/^\[\[page \d+\]\]$/gm, "")
            .trim()
        ) {
          return "No readable reservation lines. Enter the booking manually.";
        }
        return null;
      },
      buildEnvelope: (output, input, attempts, report) => {
        const verification = report ?? buildReservationReport(output, input);
        return { output: reviewedReservation(output, verification), verification, attempts };
      },
    }),
  );

  app.post(INVENTORY_PATH, auth, rateLimit, inventoryLimit, (c) =>
    handleTask(c, deps, spendTracker, {
      task: inventoryFromCapture,
      inputSchemaTitle: "InventoryFromCaptureInput",
      validateInput: (input) => validateInventoryInput(input, maxInventoryImageBytes),
      maxStructuralTokens: MAX_INVENTORY_STRUCTURAL_TOKENS,
      acquireSlot: acquireInventorySlot,
      // inventory_from_capture declares no buildReport (packages/ai/src/tasks/inventory-from-
      // capture.ts's module note: its checks aren't spans/arithmetic/dates-shaped), so `report`
      // is always undefined here - the verification report is built directly from the
      // *unredacted* output and input (reusing the same per-check functions `verify()` already
      // called), before the response's own `output` field is redacted (security review L3: "run
      // redactClassE over output free text... before returning") - redaction must never change
      // what the deterministic checks saw.
      buildEnvelope: (output, input, attempts) => ({
        output: redactInventoryCandidates(output),
        verification: buildInventoryVerificationReport(output, input),
        attempts,
      }),
    }),
  );

  app.post(WALKTHROUGH_PATH, auth, rateLimit, walkthroughLimit, (c) =>
    handleTask(c, deps, spendTracker, {
      task: walkthroughStep,
      inputSchemaTitle: "WalkthroughStepInput",
      validateInput: (input) =>
        validateRoomContext(input) ?? validateWalkthroughInput(input, maxWalkthroughImageBytes),
      maxStructuralTokens: MAX_WALKTHROUGH_STRUCTURAL_TOKENS,
      acquireSlot: acquireWalkthroughSlot,
      // ADR-0009: "Hard checks... reject the action, not the step" - unlike inventory_from_
      // capture's checks (which only ever flag/escalate, never remove an item),
      // buildWalkthroughVerificationReport's hard-check pass actually filters `output.actions`:
      // the response's `output` is built from *survivingActions*, not the model's raw list.
      // Soft flags and the hard-check report are both built from the *unredacted* actions
      // (reusing the same functions `verify()` already called) before class-E redaction runs
      // over the survivors - same ordering rule inventory_from_capture's own route follows.
      buildEnvelope: (output, input, attempts) => {
        const { survivingActions, report } = buildWalkthroughVerificationReport(
          output.actions,
          input,
        );
        return {
          output: redactWalkthroughActions({ actions: [...survivingActions] }),
          verification: report,
          attempts,
        };
      },
    }),
  );
  // Camera tasks share frame validation and concurrency. The route only returns
  // actions whose source frame, box and (if present) temporary item reference resolve.
  app.post(BOX_STEP_PATH, auth, rateLimit, walkthroughLimit, (c) =>
    handleTask(c, deps, spendTracker, {
      task: boxContentsStep,
      inputSchemaTitle: "BoxContentsStepInput",
      validateInput: (input) =>
        validateWalkthroughInput(input, maxWalkthroughImageBytes) ?? validatePackingContext(input),
      maxStructuralTokens: MAX_WALKTHROUGH_STRUCTURAL_TOKENS,
      acquireSlot: acquireWalkthroughSlot,
      requireConsistency: true,
      buildEnvelope: (output, input, attempts) => ({ ...reviewBoxStep(output, input), attempts }),
    }),
  );

  app.post(PLAN_PACKING_PATH, auth, rateLimit, limit, (c) =>
    handleTask(c, deps, spendTracker, {
      task: planPacking,
      inputSchemaTitle: "PlanPackingInput",
      validateInput: validatePlan,
      requireConsistency: true,
      maxStructuralTokens: 8000,
      acquireSlot: acquirePlanSlot,
      buildEnvelope: (output, input, attempts) => ({
        output: redactPackingPlan(output),
        verification: buildPackingVerificationReport(output, input, boxTypeHints),
        attempts,
      }),
    }),
  );
  app.post(PACKING_GUIDANCE_PATH, auth, rateLimit, packingGuidanceLimit, (c) =>
    handleTask(c, deps, spendTracker, {
      task: packingGuidance,
      inputSchemaTitle: "PackingGuidanceInput",
      validateInput: (input, legacy) =>
        validateAdvice(input, legacy) ??
        validatePackingGuidanceInput(input, maxPackingGuidancePhotoBytes),
      requireConsistency: true,
      maxStructuralTokens: 256,
      // No document checks for item advice. Card validation must succeed
      // before either the output or any attempt history leaves this route.
      buildEnvelope: (output, _input, attempts) => ({
        output: redactPackingGuidanceOutput(output),
        verification: emptyVerificationReport,
        attempts,
      }),
    }),
  );

  // POST /v1/lookups/fmcsa (docs/briefs/phase-1d-fmcsa-lookup.md): the same dev-token auth and
  // per-token rate limiter as the task routes above, and the same shared body-size cap (its
  // request body is two small nullable string fields - nowhere near `maxBodyBytes`) - but
  // otherwise its own, much simpler handler (./fmcsa-route.ts), since there is no model, no
  // router candidate, and no spend cap for a deterministic lookup against a public registry.
  app.post(FMCSA_LOOKUP_PATH, auth, rateLimit, limit, (c) =>
    handleFmcsaLookup(c, { client: deps.fmcsaClient ?? null, logger: deps.logger }),
  );

  // POST /v1/errands/mover-check (ADR-0029): the same auth, rate limit, body cap and spend cap as
  // the document tasks above. A check starts a program for every step, so only a few run at once.
  app.post(MOVER_CHECK_PATH, auth, rateLimit, limit, (c) =>
    handleTask(c, deps, spendTracker, {
      ...moverCheckConfig(deps.errands ?? null, deps.runDeps),
      acquireSlot: acquireErrandSlot,
    }),
  );
  registerTryRoutes(app, deps, createInFlightSlotManager(MAX_ERRANDS_IN_FLIGHT));

  // Security review M5 ("no SDK leakage") and general safety: anything that escapes handleTask's
  // own try/catch (a bug in a middleware, in request parsing before validation, ...) is logged as
  // metadata only - never the raw error, which could in principle echo request content - and
  // never printed by Hono's own default handler. A thrown HTTPException (bearerAuth and
  // bodyLimit both signal their *intended* 401/400/413 rejections this way) is a normal control-
  // flow response, not a bug - registering a custom onError replaces Hono's own default
  // HTTPException handling, so this must still honor it rather than flattening every rejection to
  // a generic 500 (those rejections are already logged by `logRejection` in their own callback).
  app.onError((err, c) => {
    if (err instanceof HTTPException) {
      return err.getResponse();
    }
    deps.logger.log({
      requestId: randomUUID(),
      task: taskNameFromPath(c.req.path),
      adapter: null,
      model: null,
      ...ZERO_TOTALS,
      latencyMs: 0,
      outcome: "internal_error",
    });
    return c.json({ error: "internal error" }, 500);
  });

  return app;
}
