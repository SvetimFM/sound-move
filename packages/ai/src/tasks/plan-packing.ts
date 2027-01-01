/** Room-indexed drafts. Human approval is required before creating boxes.
 * Only malformed references, structure or unsafe text require repair.
 * Oversized and fragile loads remain visible for review (ADR-0009). */
import type { PackingPlan, PackingRoomGroup, PlanPackingInput } from "@homer/contracts";
import type { BoxTypeHintsTable } from "../box-type-hints";
import { boxTypeHints } from "../box-type-hints";
import { packingContext, packingPolicy } from "../packing-review";
import { bundleSchemaForProvider } from "../schema-bundle";
import type { ModelRequest, TaskDefinition, VerificationIssue } from "../types";
import { packingStructure } from "../verifiers/packing";

const SYSTEM_PROMPT = [
  "You are planning which boxes to use for a household move. Work room by room.",
  "Use only the listed inventory. Use each itemId at most once, in its own zero-based roomIndex. Keep its whole quantity together.",
  "Leave looseDescriptions empty. Mention large, ill-fitting, heavy, or uncertain groups to review in notes. Leave questionable items out of boxes.",
  "A box needs a short unique ref, a type from the hints, its itemRefs, a weight range for the whole load and a fragile flag. Add a short note when useful.",
  "Choose a reasonable number of boxes. Separate heavy and delicate items. The suggested weight targets and volumes are for planning only. Check actual capacity before packing.",
  "When information is missing, ask focused questions with useful choices. Use notes for overall concerns. Recommend supplies as ranges with brief reasons.",
  "Never assume who packs a specific item in a mixed plan. No legal or insurance advice.",
  packingPolicy,
].join("\n");

function formatBoxTypeHints(hints: BoxTypeHintsTable): string {
  const lines = ["Box type hints (nominal volume and weight targets for planning only):"];
  for (const [boxType, hint] of Object.entries(hints)) {
    const [lowCuFt, highCuFt] = hint.typicalCuFt;
    const [lowLb, highLb] = hint.weightLimitLb;
    lines.push(`- ${boxType}: ${lowCuFt}-${highCuFt} ft^3, planning target ${lowLb}-${highLb} lb.`);
  }
  return lines.join("\n");
}

/** Use the reviewed room type and position even for older clients that
 * send descriptive room names. Only the client knows the real room ID. */
function formatRoom(room: PackingRoomGroup, index: number): string {
  const kind = room.roomKind.charAt(0).toUpperCase() + room.roomKind.slice(1);
  const title = ["living", "dining"].includes(room.roomKind) ? `${kind} room` : kind;
  const lines = [`Room ${index}: ${title}, ${room.items.length} item(s):`];
  for (const item of room.items) {
    const parts = [
      `  - itemId ${item.itemId}: ${packingContext(item.label)} (${item.category}), qty ${item.quantityIsEstimate ? "about " : ""}${item.quantity}`,
      `volume ${item.volume.lowCuFt}-${item.volume.highCuFt} ft^3 (confidence ${item.volume.confidence ?? "not recorded"})`,
      `weight ${item.weight.lowLb}-${item.weight.highLb} lb (confidence ${item.weight.confidence ?? "not recorded"})`,
      item.fragile ? "fragile" : "not fragile",
    ];
    const length = item.dimensionRange;
    if (length)
      parts.push(
        `longest dimension ${length.lowIn}-${length.highIn} in (confidence ${length.confidence ?? "not recorded"})`,
      );
    lines.push(parts.join(", "));
  }
  return lines.join("\n");
}

function buildUserPrompt(input: PlanPackingInput): string {
  const lines = [
    `Who packs: ${input.whoPacks}.`,
    input.dateWindow
      ? `Pickup window: ${input.dateWindow.earliestOn} to ${input.dateWindow.latestOn} (${input.dateWindow.flexibility}).`
      : "Pickup window: not shared.",
    "",
    formatBoxTypeHints(boxTypeHints),
    "",
    `${input.rooms.length} room(s), indexed 0-${input.rooms.length - 1} in the order below:`,
  ];
  for (const [index, room] of input.rooms.entries()) {
    lines.push("", formatRoom(room, index));
  }
  return lines.join("\n");
}

/**
 * Reduces the structural checks to an escalation signal (see the module note above for why).
 * Compacted into at most one VerificationIssue regardless of how many boxes are affected, the
 * same way inventory_from_capture's own structural issues are - any occurrence is worth a retry,
 * but the repair prompt stays short even when several boxes are affected.
 */
function toVerificationIssues(output: PackingPlan, input: PlanPackingInput): VerificationIssue[] {
  const structuralChecks = packingStructure(output, input);
  const failed = structuralChecks.filter((check) => !check.passed);
  if (failed.length === 0) return [];
  return [
    {
      code: "packing_structural_issue",
      message: `${failed.length} of ${structuralChecks.length} structural checks failed. Use unique box refs and one reference per item in its own room. Keep ranges ordered. Use plain packing advice only. Keep measurements, number ranges and item ids out of sentences and choices, because a run of digits reads as a code. Remove links, contact or payment instructions and requests for sensitive information.`,
    },
  ];
}

export const planPacking: TaskDefinition<PlanPackingInput, PackingPlan> = {
  name: "plan_packing",
  version: "2",
  outputSchema: "PackingPlan",
  // Class S (docs/architecture/privacy-and-security.md): the move's own dateWindow is a vacancy
  // window, which the privacy table classes as S regardless of the rest of this input being
  // ordinary household (H) data - the same class extract_quote/inventory_from_capture already run
  // at for their own date fields.
  privacy: "S",
  buildRequest: (input): ModelRequest => ({
    system: SYSTEM_PROMPT,
    prompt: buildUserPrompt(input),
    responseSchema: bundleSchemaForProvider("PackingPlan"),
    // Headroom for adaptive thinking (router.ts sets `effort` on both of this task's candidates)
    // plus a potentially long boxes array across many rooms - mirrors inventory_from_capture's own
    // 16,000 cap for the same reason (thinking tokens count toward max_tokens).
    maxOutputTokens: 16_000,
  }),
  verify: (output, input) => toVerificationIssues(output, input),
};
