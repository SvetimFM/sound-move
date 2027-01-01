/**
 * Each entry identifies the relevant authority, carrier policy or source of
 * the technique. These examples provide context. They cannot establish what
 * a particular company or destination will allow. See ADR-0009.
 */
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

export interface PackingHazardCategory {
  readonly category: string;
  readonly examples: readonly string[];
  readonly source: string;
}

export interface PackingPracticeHint {
  readonly text: string;
  readonly source: string;
}

export interface PackingHintsTable {
  readonly hazardCategories: readonly PackingHazardCategory[];
  readonly commonPackingPractices: readonly PackingPracticeHint[];
}

/** Exported for direct unit tests of the validation itself - everything else should go through
 * `packingHints`. Throws if any hint is missing its `source` (every hint here must be grounded,
 * never invented) or if a hazard category has no examples at all. */
export function validatePackingHintsFile(raw: PackingHintsTable): PackingHintsTable {
  for (const hazard of raw.hazardCategories) {
    if (!hazard.source || hazard.source.trim().length === 0) {
      throw new Error(
        `packing-hints.json: hazard category "${hazard.category}" is missing a source`,
      );
    }
    if (hazard.examples.length === 0) {
      throw new Error(`packing-hints.json: hazard category "${hazard.category}" has no examples`);
    }
  }
  for (const practice of raw.commonPackingPractices) {
    if (!practice.source || practice.source.trim().length === 0) {
      throw new Error(`packing-hints.json: practice hint "${practice.text}" is missing a source`);
    }
  }
  return raw;
}

/** Reads and validates packing-hints.json fresh from disk. Exported mainly for tests; task code
 * should use the cached `packingHints` below instead of re-reading on every call. */
export function loadPackingHints(): PackingHintsTable {
  const here = dirname(fileURLToPath(import.meta.url));
  const raw = JSON.parse(
    readFileSync(join(here, "packing-hints.json"), "utf8"),
  ) as PackingHintsTable;
  return validatePackingHintsFile(raw);
}

/** Loaded once at module load - the hints table changes only when packing-hints.json itself
 * changes (a deploy-time edit), never per request. */
export const packingHints: PackingHintsTable = loadPackingHints();

export function formatPackingHints(hints: PackingHintsTable): string {
  const lines: string[] = [];
  lines.push(
    "Check before packing. Examples include hazardous or non-allowable items, as well as",
    "things that may need separate travel, destination checks or personal custody.",
    "Never suggest boxing these. Use a warning. Carrier policies, routes and rules vary.",
    "Ask for the applicable policy in writing. Avoid blanket bans or promises of acceptance.",
    "Use the sources only for context. Omit citations and URLs from the cards.",
  );
  for (const hazard of hints.hazardCategories) {
    lines.push(
      `- ${hazard.category} (for example: ${hazard.examples.join(", ")}) [source: ${hazard.source}]`,
    );
  }
  lines.push("", "Reference: common professional packing practice, for grounding technique steps.");
  for (const practice of hints.commonPackingPractices) {
    lines.push(`- ${practice.text} [source: ${practice.source}]`);
  }
  return lines.join("\n");
}
