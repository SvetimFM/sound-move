/**
 * The device redacts before sending document text. Apply the same detection
 * again before a model request, and to untrusted response text. These patterns
 * are limited to recognizable labels near access-code values. Always minimize
 * inputs independently. See schemas/vectors/class-e-redaction.json.
 */

import type {
  GuidanceCard,
  InventoryCandidates,
  PackingGuidanceOutput,
  PackingPlan,
  WalkthroughAction,
  WalkthroughStepOutput,
} from "@homer/contracts";
import * as Access from "./access-patterns";

const cameraPrivate = new RegExp(Access.cameraPrivate, "iu");
const cameraIdentifier = new RegExp(Access.cameraIdentifier, "u");
const cameraDigits = new RegExp(Access.cameraDigits, "u");
const contact = new RegExp(Access.contactLine, "iu");

function cameraText(text: string): string {
  return text.normalize("NFKC").replace(hidden, "").replace(/[-_]/gu, " ");
}

/** Keep opaque references safe even in a prompt for an older client. */
export function safeWalkthroughReference(value: string): boolean {
  if (!cameraIdentifier.test(value) || redactClassE(value) !== value) return false;
  const plain = cameraText(value);
  return !cameraPrivate.test(plain) && !cameraDigits.test(plain) && !contact.test(value);
}

/** Typed answers may have no context label. Keep such values out of
 * prompt text even if an old client did not catch them on device. */
export function walkthroughContext(text: string): string {
  const cleaned = redactClassE(text);
  const plain = cameraText(cleaned);
  return cameraDigits.test(plain) || contact.test(plain) || contact.test(cleaned)
    ? "[REDACTED]"
    : cleaned;
}

const rules = [Access.before, Access.labeled].map((source) => new RegExp(source, "giu"));
const token = new RegExp(Access.token, "giu");
const hidden = new RegExp(Access.hidden, "gu");

export function redactClassE(text: string): string {
  const normalized = text.normalize("NFKC").replace(hidden, "");
  let clean = normalized;
  for (const rule of rules) {
    clean = clean.replace(
      rule,
      (_whole: string, prefix: string, values: string) =>
        prefix + values.replace(token, "[REDACTED]"),
    );
  }
  return clean === normalized ? text : clean;
}

// Keep the solicitation checks separate. These look for the request itself,
// even when the person hasn't entered or shown a code.
const LOCATION_KEYWORDS = [
  "gate",
  "door",
  "lockbox",
  "lock box",
  "alarm",
  "garage",
  "keypad",
  "entry",
  "access",
  "intercom",
  "buzzer",
  "key safe",
  "call box",
];
// Keywords that are already a complete label for a secret on their own - "Combo: 4521" and
// "Passcode: 2468" are how these are actually written.
const SELF_LABELING_KEYWORDS = ["combo", "passcode"];
/**
 * Security review M2 / fix round 1 ("the model must not be able to ask for codes or steer the
 * camera toward them"): detects a *solicitation* in the model's own `ask_user`/`guide` text, not
 * a leaked value. "What's the garage code?" has no digits for the code-value pattern to
 * catch, but it is exactly the question verifiers/walkthrough.ts's hard check exists to reject
 * before the user ever sees it - a frame's own text, or a note carried forward from an earlier
 * step, could otherwise talk the model into asking it or into steering the camera there.
 *
 * Two shapes:
 *  - a location/mechanism keyword (reusing the exact list above, plus the secrecy nouns a
 *    solicitation can name directly - password, pin, wifi, safe) within a short distance of
 *    "code"/"pin"/"password"/"combination", in either order - so an ordinary "open the closet
 *    door" or "check the garage for boxes" is never caught; only "garage code", "what's the pin
 *    for the safe", and the like are.
 *  - a handful of nouns the system prompt also tells the model never to ask for or steer toward
 *    (keypad, mail, a document, an ID, a screen) - these are restricted outright, no "near a
 *    secrecy word" qualifier needed, because pointing a camera at one, or asking the user to show
 *    one, is itself the risk. Word-bounded so a compound word with no space ("mailbox") doesn't
 *    match; a genuine "screen door" or "ID badge" still will - an accepted, deliberately cautious
 *    trade-off, named in the PR's threat model rather than silently traded away.
 */
const SOLICITATION_LOCATION_KEYWORDS = [
  ...LOCATION_KEYWORDS,
  ...SELF_LABELING_KEYWORDS,
  "password",
  "pin",
  "wifi",
  "wi-fi",
  "safe",
].join("|");
const SOLICITATION_SECRECY_WORD = "(?:codes?|pins?|passwords?|combinations?)";
const SOLICITATION_GAP = "(?:\\s+\\w+){0,3}\\s+";
const SOLICITATION_NEAR_PATTERN = new RegExp(
  `\\b(?:${SOLICITATION_LOCATION_KEYWORDS})\\b${SOLICITATION_GAP}${SOLICITATION_SECRECY_WORD}\\b` +
    `|\\b${SOLICITATION_SECRECY_WORD}\\b${SOLICITATION_GAP}(?:${SOLICITATION_LOCATION_KEYWORDS})\\b`,
  "i",
);
const SOLICITATION_STANDALONE_PATTERN =
  /\b(?:keypads?|mail|documents?|ids?|screens?|pass(?:words?|codes?|phrases?)|pins?|one[- ]time codes?)\b/i;

/** True when `text` (an `ask_user.question`/`options`, or a `guide.target`/`reason`) asks for, or
 * steers the user's camera toward, an access code, PIN, password, Wi-Fi key, safe combination, a
 * keypad, mail, a document, an ID or a screen. Checks only the *ask* - the value side (an actual
 * code typed back in an answer) is `redactClassE`'s job. */
export function containsSecuritySolicitation(text: string): boolean {
  const plain = cameraText(text);
  return (
    cameraPrivate.test(plain) ||
    cameraPrivate.test(plain.replace(/\./gu, " ")) ||
    cameraDigits.test(plain) ||
    contact.test(plain) ||
    SOLICITATION_NEAR_PATTERN.test(plain) ||
    SOLICITATION_STANDALONE_PATTERN.test(plain) ||
    /\b(?:tell|show|enter|share|read|what|send|give)\b(?:\W+\w+){0,4}\W+(?:codes?|combinations?)\b/iu.test(
      plain,
    )
  );
}

/**
 * Security review L3 ("untrusted text in photos"): a model's own output can echo back whatever
 * text was visible in a room photo - a sticky note with an alarm code, a letter with a name and
 * address - into a candidate item's free-text fields. The system prompt
 * (packages/ai/src/tasks/inventory-from-capture.ts) already instructs the model not to transcribe
 * that kind of text at all, but this is the same defense-in-depth pass every other path into or
 * out of a prompt gets (redactClassE's own module note): run on every inventory_from_capture
 * output before the gateway returns it to the caller, never on the copy `verify`/the
 * plausibility and duplicate checks already ran against (services/gateway/src/app.ts calls this
 * only when building the response envelope, after `buildInventoryVerificationReport`).
 */
export function redactInventoryCandidates(output: InventoryCandidates): InventoryCandidates {
  return {
    items: output.items.map((item) => ({
      ...item,
      label: redactClassE(item.label),
      disassemblyNotes: item.disassemblyNotes !== null ? redactClassE(item.disassemblyNotes) : null,
    })),
    roomNotes: output.roomNotes !== null ? redactClassE(output.roomNotes) : null,
  };
}

/**
 * The same defense-in-depth pass as `redactInventoryCandidates`, for walkthrough_step
 * (ADR-0009's hard-check list: "text runs through class E redaction"). Runs over every free-text
 * field of every action, after hard-check filtering has already removed anything structurally
 * invalid and before the gateway returns the response - never on the copy the hard-check filter
 * or the soft-flag checks ran against (services/gateway/src/app.ts).
 */
function redactWalkthroughAction(action: WalkthroughAction): WalkthroughAction {
  switch (action.type) {
    case "propose_item":
      return {
        ...action,
        label: walkthroughContext(action.label),
        disassemblyNotes:
          action.disassemblyNotes !== null ? walkthroughContext(action.disassemblyNotes) : null,
        basisReason: action.basisReason !== null ? walkthroughContext(action.basisReason) : null,
      };
    case "guide":
      return {
        ...action,
        target: walkthroughContext(action.target),
        reason: walkthroughContext(action.reason),
      };
    case "ask_user":
      return {
        ...action,
        question: walkthroughContext(action.question),
        options: action.options.map((option) => walkthroughContext(option)),
      };
    case "note":
      return { ...action, text: walkthroughContext(action.text) };
    case "room_status":
      return {
        ...action,
        remainingAreas: action.remainingAreas.map((area) => walkthroughContext(area)),
        summary: walkthroughContext(action.summary),
      };
    default:
      return action;
  }
}

export function redactWalkthroughActions(output: WalkthroughStepOutput): WalkthroughStepOutput {
  return { actions: output.actions.map(redactWalkthroughAction) };
}

/** The same defense-in-depth pass for packing_guidance (docs/briefs/core-2-3-packing.md Core 3):
 * an optional item photo can carry visible text the same way an inventory photo can, so every
 * free-text field a GuidanceCard can hold is redacted before the gateway returns it - never on
 * the copy `verify()` already ran its range-order checks against (services/gateway/src/app.ts
 * calls this only when building the response envelope). `ask_user.options` and `materials.name`/
 * `reason` are short, mostly closed-vocabulary fields, but are redacted the same way on the
 * theory that any free text a model produces is worth this cheap, deterministic pass. */
export function redactGuidanceCard(action: GuidanceCard): GuidanceCard {
  switch (action.type) {
    case "technique":
      return { ...action, steps: action.steps.map((step) => redactClassE(step)) };
    case "materials":
      return {
        ...action,
        name: redactClassE(action.name),
        reason: redactClassE(action.reason),
        quantity: {
          ...action.quantity,
          method: action.quantity.method === null ? null : redactClassE(action.quantity.method),
        },
      };
    case "time_estimate":
      return {
        ...action,
        label: redactClassE(action.label),
        minutes: {
          ...action.minutes,
          method: action.minutes.method === null ? null : redactClassE(action.minutes.method),
        },
      };
    case "warning":
      return { ...action, text: redactClassE(action.text) };
    case "ask_user":
      return {
        ...action,
        id: redactClassE(action.id),
        question: redactClassE(action.question),
        options: action.options.map((option) => redactClassE(option)),
      };
    case "note":
      return { ...action, text: redactClassE(action.text) };
    default:
      return action;
  }
}

export function redactPackingGuidanceOutput(output: PackingGuidanceOutput): PackingGuidanceOutput {
  return { actions: output.actions.map((action) => redactGuidanceCard(action)) };
}

/**
 * The same defense-in-depth pass, for plan_packing (docs/briefs/core-2-3-packing.md): every
 * free-text field the model returns - a box's packing notes, a material's name/reason, a
 * question's text and tap options, a note's text - goes through `redactClassE` before the
 * gateway returns it. The item labels a box cites (`itemRefs`) are never re-labeled here: they
 * are the caller's own already-redacted `PackingInventoryItem.label` values, echoed back only as
 * ids, never as text the model could have altered.
 */
export function redactPackingPlan(output: PackingPlan): PackingPlan {
  return {
    boxes: output.boxes.map((box) => ({
      ...box,
      estimatedWeight: {
        ...box.estimatedWeight,
        method:
          box.estimatedWeight.method === null ? null : redactClassE(box.estimatedWeight.method),
      },
      looseDescriptions: box.looseDescriptions.map((description) => redactClassE(description)),
      packingNotes: box.packingNotes !== null ? redactClassE(box.packingNotes) : null,
    })),
    materials: output.materials.map((material) => ({
      ...material,
      name: redactClassE(material.name),
      quantity: {
        ...material.quantity,
        method: material.quantity.method === null ? null : redactClassE(material.quantity.method),
      },
      why: redactClassE(material.why),
    })),
    questions: output.questions.map((question) => ({
      ...question,
      question: redactClassE(question.question),
      options: question.options.map((option) => redactClassE(option)),
    })),
    notes: output.notes.map((note) => ({ ...note, text: redactClassE(note.text) })),
  };
}
