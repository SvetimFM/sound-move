/**
 * Deterministic checks for plan_packing (docs/briefs/core-2-3-packing.md): room/item references
 * resolve (structural - escalates, mirroring inventory_from_capture's own structural checks), and
 * soft flags - over a weight limit, fragile mixed with heavy, an item too large for any box type
 * (ADR-0009: "soft flags, not rejections"). All pure, output-only checks against `boxTypeHints`
 * (and the input's own items), so - like inventory.ts's checks - there is nothing expensive to
 * run twice: once from `planPacking.verify()` for the escalation decision, and again in the
 * gateway route to build the full PackingVerificationReport the response returns.
 *
 * Every check returns a PackingCheck (schemas/gateway/PackingCheck.schema.json): a description,
 * pass/fail, a reason when it failed, and the box ref(s) it concerns - the same shape
 * InventoryCheck already uses, scoped to this task under its own name.
 */
import type {
  PackingCheck,
  PackingInventoryItem,
  PackingPlan,
  PackingRoomGroup,
  PackingVerificationReport,
  PlanBoxAction,
  PlanPackingInput,
} from "@homer/contracts";
import { PlanBoxActionBoxTypeValues } from "@homer/contracts";
import type { BoxTypeHintsTable } from "../box-type-hints";
import {
  packingContext,
  packingMethod,
  packingOptions,
  packingRef,
  packingText,
} from "../packing-review";

/** Every item across every room, keyed by its own id - the lookup every check below resolves a
 * box's `itemRefs` against. */
export function indexItemsById(
  rooms: readonly PackingRoomGroup[],
): Map<string, PackingInventoryItem> {
  const map = new Map<string, PackingInventoryItem>();
  for (const room of rooms) {
    for (const item of room.items) {
      map.set(item.itemId, item);
    }
  }
  return map;
}

/** "room/item references resolve" - a box's `roomIndex` must be a real position in
 * PlanPackingInput.rooms. Schema bounds (0-63) already constrain the value; this checks it
 * against the room list actually sent in *this* request, which can be shorter. */
export function checkRoomReferences(
  boxes: readonly PlanBoxAction[],
  roomCount: number,
): PackingCheck[] {
  return boxes.map((box) => {
    const inRange = box.roomIndex >= 0 && box.roomIndex < roomCount;
    return {
      description: `box '${box.ref}': room reference`,
      passed: inRange,
      reason: inRange
        ? null
        : `roomIndex ${box.roomIndex} is out of range for the ${roomCount} room(s) sent`,
      boxRefs: [box.ref],
    };
  });
}

/**
 * "item references resolve" - every `itemRefs` entry must name an item this request actually
 * sent, and the same item id must never be claimed by two different boxes (a real contradiction,
 * not a plausibility judgment call - the physical item cannot be in two boxes at once, so this
 * escalates the same way an unknown reference does, unlike inventory_from_capture's duplicate
 * flags, which are informational only because the *same real object* legitimately can appear in
 * two different photos).
 */
export function checkItemReferences(
  boxes: readonly PlanBoxAction[],
  itemsById: ReadonlyMap<string, PackingInventoryItem>,
): PackingCheck[] {
  const checks: PackingCheck[] = [];
  const claimedBy = new Map<string, string>();
  for (const box of boxes) {
    for (const itemId of box.itemRefs) {
      const known = itemsById.has(itemId);
      checks.push({
        description: `box '${box.ref}': item reference`,
        passed: known,
        reason: known
          ? null
          : `itemId ${itemId} is not one of the items sent in this room's inventory`,
        boxRefs: [box.ref],
      });
      if (!known) continue;
      const existingRef = claimedBy.get(itemId);
      if (existingRef === undefined) {
        claimedBy.set(itemId, box.ref);
      } else {
        checks.push({
          description: `item ${itemId} is claimed by both box '${existingRef}' and box '${box.ref}'`,
          passed: false,
          reason: "An inventory line cannot be assigned more than once.",
          boxRefs: [existingRef, box.ref],
        });
      }
    }
  }
  return checks;
}

/** The top end is a possible load. This is a planning flag, never lifting advice. */
export function checkWeightLimits(
  boxes: readonly PlanBoxAction[],
  hints: BoxTypeHintsTable,
): PackingCheck[] {
  const checks: PackingCheck[] = [];
  for (const box of boxes) {
    const limit = hints[box.boxType].weightLimitLb[1];
    if (box.estimatedWeight.highLb <= limit) continue;
    checks.push({
      description: `box '${box.ref}' (${box.boxType}): weight limit`,
      passed: false,
      reason: `The weight estimate exceeds the ${limit} lb planning target. Consider splitting the load and check the carton rating.`,
      boxRefs: [box.ref],
    });
  }
  return checks;
}

/** A single item this heavy, packed alongside anything fragile, is worth flagging regardless of
 * the box's own total weight (docs/briefs/core-2-3-packing.md: "fragile mixed with heavy"). */
const HEAVY_ITEM_THRESHOLD_LB = 20;

/** "fragile mixed with heavy" - a box holding at least one fragile item (or itself marked
 * fragile) alongside at least one non-fragile item heavier than `HEAVY_ITEM_THRESHOLD_LB`. */
export function checkFragileMixedWithHeavy(
  boxes: readonly PlanBoxAction[],
  itemsById: ReadonlyMap<string, PackingInventoryItem>,
): PackingCheck[] {
  const checks: PackingCheck[] = [];
  for (const box of boxes) {
    const items = box.itemRefs
      .map((itemId) => itemsById.get(itemId))
      .filter((item): item is PackingInventoryItem => item !== undefined);
    const hasFragile = box.fragile || items.some((item) => item.fragile);
    const heavyItem = items.find(
      (item) => !item.fragile && item.weight.highLb > HEAVY_ITEM_THRESHOLD_LB,
    );
    if (!hasFragile || !heavyItem) continue;
    checks.push({
      description: `box '${box.ref}': fragile mixed with heavy`,
      boxRefs: [box.ref],
      passed: false,
      reason: `${packingContext(heavyItem.label) === "[REDACTED]" ? "A heavy item" : packingContext(heavyItem.label)} shares a carton with fragile contents. Consider separate boxes.`,
    });
  }
  return checks;
}

/** The largest typical volume any box type holds, from the hints table - the ceiling
 * `checkOversizedItems` compares against. */
function largestTypicalCuFt(hints: BoxTypeHintsTable): number {
  return Math.max(...PlanBoxActionBoxTypeValues.map((boxType) => hints[boxType].typicalCuFt[1]));
}

/**
 * "an item too large for any box" - an item whose own estimated volume (low end) already exceeds
 * the largest box type's typical capacity, wherever it was planned into a box anyway. Scoped to
 * boxes the model actually proposed (so this can cite a `boxRefs` entry, the same as every other
 * check here) - an oversized item the model left out of every box entirely is expected to surface
 * through its own `note`/`ask_user` instead (the system prompt asks for that), not this check.
 */
export function checkOversizedItems(
  boxes: readonly PlanBoxAction[],
  itemsById: ReadonlyMap<string, PackingInventoryItem>,
  hints: BoxTypeHintsTable,
): PackingCheck[] {
  const limit = largestTypicalCuFt(hints);
  const checks: PackingCheck[] = [];
  for (const box of boxes) {
    for (const itemId of box.itemRefs) {
      const item = itemsById.get(itemId);
      if (!item || item.volume.lowCuFt <= limit) continue;
      checks.push({
        description: `box '${box.ref}': check volume`,
        passed: false,
        reason: `An item may exceed the largest typical box at ${limit} cubic feet. It may need to move loose or crated.`,
        boxRefs: [box.ref],
      });
    }
  }
  return checks;
}

/**
 * Every deterministic check plan_packing's output gets, bundled into the
 * PackingVerificationReport shape the gateway returns. Pure: no IO, no model calls - safe to call
 * both from the task's own `verify` (to decide whether to escalate) and again by the gateway (to
 * build the response envelope for a result that already succeeded).
 */
export function packingStructure(output: PackingPlan, input: PlanPackingInput): PackingCheck[] {
  const checks = [
    ...checkRoomReferences(output.boxes, input.rooms.length),
    ...checkItemReferences(output.boxes, indexItemsById(input.rooms)),
  ];
  const byRoom = input.rooms.map((room) => new Set(room.items.map((item) => item.itemId)));
  const seen = new Set<string>();
  const normalized = new Set<string>();
  function fail(reason: string, ref?: string) {
    checks.push({
      description: "Packing plan check",
      passed: false,
      reason,
      boxRefs: ref ? [ref] : [],
    });
  }
  for (const box of output.boxes) {
    if (!packingRef(box.ref, 40) || normalized.has(box.ref.toLowerCase())) {
      fail("Use distinct short alphanumeric box references.");
    }
    normalized.add(box.ref.toLowerCase());
    seen.add(box.ref);
    if (box.itemRefs.length === 0 && box.looseDescriptions.length === 0)
      fail("A box is empty.", box.ref);
    if (box.itemRefs.some((id) => !byRoom[box.roomIndex]?.has(id)))
      fail("An item is outside the proposed room.", box.ref);
    if (box.estimatedWeight.lowLb > box.estimatedWeight.highLb)
      fail("The weight range is reversed.", box.ref);
    if (
      !packingMethod(box.estimatedWeight.method) ||
      (box.packingNotes !== null && !packingText(box.packingNotes)) ||
      !box.looseDescriptions.every(packingText)
    ) {
      fail("Check the box details. Use plain packing text only.", box.ref);
    }
  }
  for (const supply of output.materials) {
    if (supply.quantity.low > supply.quantity.high) fail("The supply quantity is reversed.");
    if (
      !packingText(supply.name) ||
      !packingText(supply.why) ||
      !packingMethod(supply.quantity.method)
    )
      fail("Check the material name, estimate and reason.");
  }
  for (const question of output.questions) {
    if (question.relatedBoxRef !== null && !seen.has(question.relatedBoxRef))
      fail("A question refers to a missing box.");
    if (!packingText(question.question) || !packingOptions(question.options))
      fail("Check the question and choices.");
  }
  if (!output.notes.every(({ text }) => packingText(text)))
    fail("Use plain packing text for notes.");
  return checks;
}

export function buildPackingVerificationReport(
  output: PackingPlan,
  input: PlanPackingInput,
  hints: BoxTypeHintsTable,
): PackingVerificationReport {
  const itemsById = indexItemsById(input.rooms);
  return {
    structuralChecks: packingStructure(output, input),
    softFlags: [
      ...checkWeightLimits(output.boxes, hints),
      ...checkFragileMixedWithHeavy(output.boxes, itemsById),
      ...checkOversizedItems(output.boxes, itemsById, hints),
    ],
  };
}
