import { packingContext } from "@homer/ai";
import type {
  DateWindow,
  PackingGuidanceInput,
  PackingGuidanceItem,
  PackingInventoryItem,
  PlanPackingInput,
} from "@homer/contracts";

function object(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/**
 * Run only on a fresh JSON parse, before the complete contract check.
 * A pre-review phone has no count-accuracy field, and for a box plan no
 * length field. Upgrade only that exact shape. Never infer a firm count.
 * Mixed layouts stay unchanged so the contract validator rejects them.
 */
export function upgradePackingInput(schema: string, value: unknown): boolean {
  if (!object(value)) return false;
  if (schema === "PackingGuidanceInput") {
    if (!object(value.item) || Object.hasOwn(value.item, "quantityIsEstimate")) return false;
    value.item.quantityIsEstimate = true;
    return true;
  }
  if (schema !== "PlanPackingInput" || !Array.isArray(value.rooms) || value.rooms.length > 64)
    return false;
  const legacy: Record<string, unknown>[] = [];
  for (const room of value.rooms) {
    if (!object(room) || !Array.isArray(room.items) || room.items.length > 500) return false;
    for (const item of room.items) {
      if (
        !object(item) ||
        Object.hasOwn(item, "quantityIsEstimate") ||
        Object.hasOwn(item, "dimensionRange")
      )
        return false;
      legacy.push(item);
    }
  }
  for (const item of legacy) {
    item.quantityIsEstimate = true;
    item.dimensionRange = null;
  }
  return legacy.length > 0;
}

function validWindow(window: DateWindow | null): boolean {
  if (!window) return true;
  return (
    window.latestOn >= window.earliestOn &&
    (window.flexibility !== "exact" || window.latestOn === window.earliestOn)
  );
}

function validItem(item: PackingGuidanceItem | PackingInventoryItem, legacy: boolean): boolean {
  const { weight, volume, dimensionRange: length } = item;
  if (
    !legacy &&
    (item.disassemblyNotes !== null ||
      packingContext(item.label) !== item.label ||
      [weight, volume, length].some((r) => r && r.method !== null && r.method !== "inventory"))
  )
    return false;
  return (
    (!weight || (weight.lowLb <= weight.highLb && weight.highLb > 0)) &&
    (!volume || (volume.lowCuFt <= volume.highCuFt && volume.highCuFt > 0)) &&
    (!length || (length.lowIn <= length.highIn && length.highIn > 0))
  );
}

export function validateAdvice(input: PackingGuidanceInput, legacy: boolean): string | null {
  if (!validWindow(input.moveDateWindow)) return "check the pickup dates";
  if ((!legacy && input.item.photo !== null) || !validItem(input.item, legacy))
    return "check the item details and sizes before requesting text advice";
  return null;
}

export function validatePlan(input: PlanPackingInput, legacy: boolean): string | null {
  if (!validWindow(input.dateWindow)) return "check the pickup dates";
  const refs = new Set<string>();
  for (const [index, room] of input.rooms.entries()) {
    if ((!legacy && room.roomName !== `Room ${index + 1}`) || !room.items.length)
      return "use a numbered room with at least one item";
    for (const item of room.items) {
      const key = item.itemId.toLowerCase();
      if (refs.has(key)) return "each item must appear once";
      refs.add(key);
      if (refs.size > 200) return "plan up to 200 lines at a time";
      if (!validItem(item, legacy)) return "check item details and sizes";
    }
  }
  return refs.size ? null : "add at least one item";
}
