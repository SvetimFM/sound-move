/** Single-item advice stays outside inventory and evidence. See ADR-0009.
 * The schema and checkGuidance protect structure, references and privacy.
 * Legacy images still follow the original attachment path. The reviewed
 * iPhone flow never prepares a photo or sends disassembly notes here. */
import type { PackingGuidanceInput, PackingGuidanceOutput } from "@homer/contracts";
import { toImageAttachment } from "../image-attachment";
import { formatPackingHints, packingHints } from "../packing-hints";
import { checkGuidance, packingContext, packingPolicy } from "../packing-review";
import { bundleSchemaForProvider } from "../schema-bundle";
import type { ModelRequest, TaskDefinition } from "../types";

const SYSTEM_PROMPT_HEADER = [
  "You are giving self-packing guidance for one household item (or a small group of identical",
  "items) ahead of a move. Ground every card in the item's own facts given below - its label,",
  "category, size, weight and whether it is marked fragile - never generic,",
  "one-size-fits-all packing tips. Choose whichever cards actually help: ordered technique steps,",
  "a material to buy, a time estimate, a warning, a question only the user can answer, or a short",
  "note. Every numeric estimate (a material's quantity, a time estimate) must be a range, never a",
  "single number. Never give legal or insurance advice. Keep every card's text short, plain and",
  "calm - this becomes a card or checklist line, never a conversation.",
  "",
  "If a photo is attached, use it only to inform packing guidance for this item - never transcribe",
  "or describe any text, codes, names or addresses visible in it.",
].join("\n");

function buildSystemPrompt(): string {
  return [SYSTEM_PROMPT_HEADER, packingPolicy, "", formatPackingHints(packingHints)].join("\n");
}

function formatRange(low: number, high: number, unit: string, confidence: number | null): string {
  return `${low}-${high} ${unit} (confidence ${confidence ?? "not recorded"})`;
}

function buildUserPrompt(input: PackingGuidanceInput): string {
  const { item } = input;
  const lines = [
    `Item: ${packingContext(item.label)} (category: ${item.category}, quantity: ${item.quantityIsEstimate ? "about " : ""}${item.quantity})`,
    `Fragile: ${item.fragile ? "yes" : "no"}`,
    "Disassembly notes: kept on device",
    `Longest dimension: ${item.dimensionRange ? formatRange(item.dimensionRange.lowIn, item.dimensionRange.highIn, "in", item.dimensionRange.confidence) : "not recorded"}`,
    `Volume: ${item.volume ? formatRange(item.volume.lowCuFt, item.volume.highCuFt, "cu ft", item.volume.confidence) : "not recorded"}`,
    `Weight: ${item.weight ? formatRange(item.weight.lowLb, item.weight.highLb, "lb", item.weight.confidence) : "not recorded"}`,
    `Room: ${input.roomKind}`,
    `Who packs this: ${input.whoPacks === "household" ? "the household packs this themselves" : "the moving company's crew packs this"}`,
    `Pickup window: ${input.moveDateWindow ? `${input.moveDateWindow.earliestOn} to ${input.moveDateWindow.latestOn} (${input.moveDateWindow.flexibility})` : "not shared"}`,
    `Photo attached: ${item.photo ? "yes" : "no"}`,
  ];
  if (input.whoPacks === "mover") {
    lines.push(
      "",
      "A professional crew packs this item, so technique and material cards are rarely useful -",
      "focus on potential restrictions and questions for the crew.",
      "Do not assume the company accepts or refuses any particular item.",
    );
  }
  return lines.join("\n");
}

export const packingGuidance: TaskDefinition<PackingGuidanceInput, PackingGuidanceOutput> = {
  name: "packing_guidance",
  version: "2",
  outputSchema: "PackingGuidanceOutput",
  privacy: "S",
  buildRequest: (input): ModelRequest => ({
    system: buildSystemPrompt(),
    prompt: buildUserPrompt(input),
    attachments: input.item.photo ? [toImageAttachment(input.item.photo)] : [],
    responseSchema: bundleSchemaForProvider("PackingGuidanceOutput"),
    maxOutputTokens: 4_000,
  }),
  verify: checkGuidance,
};
