/**
 * Loads the per-category (and per-label) plausibility priors table for inventory_from_capture
 * (docs/briefs/phase-1c-inventory-task.md: "plausibility against a per-category priors table (a
 * JSON file with tests, e.g. a sofa 30-80 ft^3 and 80-300 lb, a medium box 2-4 ft^3)"). Read with
 * `readFileSync` + `JSON.parse` (the same pattern packages/evals/src/corpus.ts uses for its own
 * on-disk JSON) rather than a JSON module import, so no tsconfig/loader-specific JSON-import
 * behavior is needed from either tsx (the gateway and evals CLIs) or Vitest.
 *
 * Two tiers, checked most-specific first: `items` keys an ItemCategory to a map of normalized
 * label keyword ("sofa", "box medium") -> a tight range; `categories` keys an ItemCategory
 * directly to a much wider fallback range, used when a candidate's label does not fuzzy-match any
 * specific item keyword *within its own category*. `items` is nested by category (security review
 * correctness 8: "the prior item lookup is restricted to the item's own category") rather than one
 * flat map across every category, so a label that happens to textually resemble a keyword from an
 * unrelated category (a clothing "Dress" vs the furniture item "dresser") can never match it.
 * Every ItemCategory must have a `categories` entry - `loadInventoryPriors` throws if one is
 * missing, so a new category added to the schema can't silently fall through with no prior at
 * all; an ItemCategory may have no `items` entries at all (an empty object), for categories with
 * no specific-keyword overrides over the category fallback.
 */
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import type { ItemCategory } from "@homer/contracts";
import { ItemCategoryValues } from "@homer/contracts";

export interface PlausibilityRange {
  readonly volumeCuFt: readonly [number, number];
  readonly weightLb: readonly [number, number];
}

export interface InventoryPriorsTable {
  readonly items: Readonly<
    Partial<Record<ItemCategory, Readonly<Record<string, PlausibilityRange>>>>
  >;
  readonly categories: Readonly<Record<ItemCategory, PlausibilityRange>>;
}

export type RawRange = { volumeCuFt: [number, number]; weightLb: [number, number] };

export interface RawPriorsFile {
  readonly items: Record<string, Record<string, RawRange>>;
  readonly categories: Record<string, RawRange>;
}

function isOrderedPair(pair: readonly [number, number]): boolean {
  return pair[0] <= pair[1];
}

/** Exported for direct unit tests of the validation itself (packages/ai/test/inventory-priors.
 * test.ts) - everything else should go through `inventoryPriors`/`loadInventoryPriors`. */
export function validatePriorsFile(raw: RawPriorsFile): InventoryPriorsTable {
  for (const category of ItemCategoryValues) {
    const range = raw.categories[category];
    if (!range) {
      throw new Error(`inventory-priors.json is missing a "categories" entry for "${category}"`);
    }
  }
  const itemRanges = Object.entries(raw.items).flatMap(([category, keywords]) =>
    Object.entries(keywords).map(([keyword, range]) => [`${category}.${keyword}`, range] as const),
  );
  for (const [key, range] of [...itemRanges, ...Object.entries(raw.categories)]) {
    if (!isOrderedPair(range.volumeCuFt)) {
      throw new Error(`inventory-priors.json: "${key}".volumeCuFt is not low <= high`);
    }
    if (!isOrderedPair(range.weightLb)) {
      throw new Error(`inventory-priors.json: "${key}".weightLb is not low <= high`);
    }
  }
  return raw as unknown as InventoryPriorsTable;
}

/** Reads and validates inventory-priors.json fresh from disk. Exported mainly for tests; task
 * and verifier code should use the cached `inventoryPriors` below instead of re-reading on
 * every call. */
export function loadInventoryPriors(): InventoryPriorsTable {
  const here = dirname(fileURLToPath(import.meta.url));
  const raw = JSON.parse(
    readFileSync(join(here, "inventory-priors.json"), "utf8"),
  ) as RawPriorsFile;
  return validatePriorsFile(raw);
}

/** Loaded once at module load - the priors table changes only when inventory-priors.json
 * itself changes (a deploy-time edit), never per request. */
export const inventoryPriors: InventoryPriorsTable = loadInventoryPriors();
