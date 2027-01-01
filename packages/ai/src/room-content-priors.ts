/**
 * Loads the per-room-kind "typical contents" hint table for walkthrough_step (docs/briefs/
 * core-1-guided-walkthrough.md: "typical contents for this room kind (the existing priors and
 * RoomPlan, as hints)"). This is deliberately not a rule or a checklist the harness enforces -
 * ADR-0009: "Room-type priors, typical contents per room... go to the model as hints in context,
 * never as rules that reject its output." It is sent to the model so it can decide what is worth
 * a closer look (a hint, never ground truth): a room that looks mostly empty of what's typical
 * for its kind is a cue to ask for a wider view or to check a closet, not a mismatch to flag.
 *
 * Read with `readFileSync` + `JSON.parse`, the same pattern inventory-priors.ts uses, rather than
 * a JSON module import.
 */
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import type { RoomKind } from "@homer/contracts";
import { RoomKindValues } from "@homer/contracts";

export type RoomContentPriorsTable = Readonly<Record<RoomKind, readonly string[]>>;

/** Exported for direct unit tests of the validation itself; everything else should use the
 * cached `roomContentPriors` below instead of re-reading on every call. */
export function validateRoomContentPriors(raw: Record<string, string[]>): RoomContentPriorsTable {
  for (const kind of RoomKindValues) {
    if (!raw[kind]) {
      throw new Error(`room-content-priors.json is missing a "${kind}" entry`);
    }
  }
  return raw as unknown as RoomContentPriorsTable;
}

/** Reads and validates room-content-priors.json fresh from disk. Exported mainly for tests. */
export function loadRoomContentPriors(): RoomContentPriorsTable {
  const here = dirname(fileURLToPath(import.meta.url));
  const raw = JSON.parse(readFileSync(join(here, "room-content-priors.json"), "utf8")) as Record<
    string,
    string[]
  >;
  return validateRoomContentPriors(raw);
}

/** Loaded once at module load - the table changes only when room-content-priors.json itself
 * changes (a deploy-time edit), never per request. */
export const roomContentPriors: RoomContentPriorsTable = loadRoomContentPriors();
