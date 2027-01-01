/**
 * Loads the box type reference hints table for plan_packing (docs/briefs/core-2-3-packing.md:
 * "box types as reference hints (small, medium, large, wardrobe, dish pack, with typical CuFt
 * and weight limits and sources)"). Mirrors inventory-priors.ts's own shape and loading pattern
 * (readFileSync + JSON.parse, validated once at module load) for the same reason: this is static
 * reference data the harness equips the model with (ADR-0009: "Packing flows get box sizes and
 * materials the same way" room-type priors do), never part of PlanPackingInput's own schema -
 * the model is never asked to invent these figures, only to plan within them.
 *
 * Unlike inventory-priors.ts, there is no two-tier items/categories lookup here: every
 * PlanBoxActionBoxType has exactly one entry, so a plain `Record` is enough.
 */
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import type { PlanBoxActionBoxType } from "@homer/contracts";
import { PlanBoxActionBoxTypeValues } from "@homer/contracts";

export interface BoxTypeHint {
  readonly typicalCuFt: readonly [number, number];
  readonly weightLimitLb: readonly [number, number];
  /** A short, human-readable note on where this range comes from - shown nowhere in the UI
   * today, but kept alongside the numbers so a future reviewer never has to ask "says who?" */
  readonly source: string;
}

export type BoxTypeHintsTable = Readonly<Record<PlanBoxActionBoxType, BoxTypeHint>>;

export type RawBoxTypeHint = {
  typicalCuFt: [number, number];
  weightLimitLb: [number, number];
  source: string;
};
export type RawBoxTypeHintsFile = Record<string, RawBoxTypeHint>;

function isOrderedPair(pair: readonly [number, number]): boolean {
  return pair[0] <= pair[1];
}

/** Exported for direct unit tests of the validation itself - everything else should go through
 * `boxTypeHints`/`loadBoxTypeHints`. Throws if a PlanBoxActionBoxType value has no entry (a new
 * box type added to the schema can't silently fall through with no hint at all), or if any
 * range's low/high are out of order. */
export function validateBoxTypeHintsFile(raw: RawBoxTypeHintsFile): BoxTypeHintsTable {
  for (const boxType of PlanBoxActionBoxTypeValues) {
    const hint = raw[boxType];
    if (!hint) {
      throw new Error(`box-type-hints.json is missing an entry for "${boxType}"`);
    }
    if (!isOrderedPair(hint.typicalCuFt)) {
      throw new Error(`box-type-hints.json: "${boxType}".typicalCuFt is not low <= high`);
    }
    if (!isOrderedPair(hint.weightLimitLb)) {
      throw new Error(`box-type-hints.json: "${boxType}".weightLimitLb is not low <= high`);
    }
  }
  return raw as unknown as BoxTypeHintsTable;
}

/** Reads and validates box-type-hints.json fresh from disk. Exported mainly for tests; task and
 * verifier code should use the cached `boxTypeHints` below instead of re-reading on every call. */
export function loadBoxTypeHints(): BoxTypeHintsTable {
  const here = dirname(fileURLToPath(import.meta.url));
  const raw = JSON.parse(
    readFileSync(join(here, "box-type-hints.json"), "utf8"),
  ) as RawBoxTypeHintsFile;
  return validateBoxTypeHintsFile(raw);
}

/** Loaded once at module load - this table changes only when box-type-hints.json itself changes
 * (a deploy-time edit), never per request. */
export const boxTypeHints: BoxTypeHintsTable = loadBoxTypeHints();
