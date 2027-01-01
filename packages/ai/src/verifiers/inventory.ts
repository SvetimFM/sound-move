/**
 * Deterministic checks for inventory_from_capture (docs/briefs/phase-1c-inventory-task.md,
 * "Verifiers"): ranges ordered (low <= high), bounding boxes inside 0-1 with valid image
 * indexes, quantity >= 1, plausibility against a per-category priors table, and likely
 * duplicates across images. All pure, output-only checks (and `checkImageReferences`'s
 * `imageCount` argument) - no document to scan, so (unlike extract_quote's span checks) there is
 * nothing here that is expensive to run twice: once from `inventoryFromCapture.verify()` for the
 * escalation decision, and again in the gateway route to build the full InventoryVerificationReport
 * the response returns (docs/architecture/ai-layer.md's `buildReport`/`TaskResult.report` slot is
 * typed to the shared, spans/arithmetic/dates-shaped VerificationReport, which does not fit this
 * task's checks - see packages/ai/src/tasks/inventory-from-capture.ts's module note).
 *
 * Every check returns an InventoryCheck (schemas/gateway/InventoryCheck.schema.json): a
 * description, pass/fail, and a reason when it failed - the same generic shape DateCheck already
 * uses, scoped to this task under its own name.
 */
import type { InventoryCandidateItem, InventoryCheck } from "@homer/contracts";
import type { InventoryPriorsTable, PlausibilityRange } from "../inventory-priors";
import { redactClassE } from "../redact-class-e";

/** Security review fix round 2, item 3: every check below embeds an item's own `label` - a
 * model-derived free-text field - into its human-readable `description`/`reason` string, which
 * the gateway returns verbatim in the response's `verification` block
 * (services/gateway/src/app.ts's `buildInventoryVerificationReport` call, *before*
 * `redactInventoryCandidates` redacts the separate `output.items[].label` field). redact.mts
 * found that an access code the model echoed back from a photo (against its own system prompt)
 * survived in `verification` even though the same text was correctly redacted in `output` - this
 * is the same defense-in-depth pass every other path into or out of a prompt gets
 * (redact-class-e.ts's module note), applied here too. */
function itemLabel(items: readonly InventoryCandidateItem[], index: number): string {
  return redactClassE(items[index]?.label ?? "");
}

/** Lowercased, punctuation-stripped, whitespace-collapsed - for fuzzy label matching against the
 * priors table and against another item's label (duplicate detection). Deliberately simple: this
 * is a plausibility net and a duplicate hint, not an identity check. */
export function normalizeLabel(label: string): string {
  return label
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, " ")
    .trim()
    .replace(/\s+/g, " ");
}

function wordTokens(label: string): Set<string> {
  return new Set(
    normalizeLabel(label)
      .split(" ")
      .filter((token) => token.length > 0),
  );
}

/** Whether two labels plausibly name the same kind of thing: equal once normalized, or every
 * word of the shorter one appears somewhere in the longer one regardless of order or adjacency
 * ("Medium moving box" vs the priors key "box medium" - a priors key and a model's own phrasing
 * don't always agree on word order). Used both for the priors lookup and for flagging likely
 * duplicates across images.
 *
 * Security/correctness review 8: no longer treats one normalized label containing the other as a
 * *contiguous substring* match - "Dress" is not "dresser", and "Books" is not "bookshelf", even
 * though each is a literal substring of the other. A whole-word match ("Blue Sofa" vs "sofa")
 * still matches via the word-token check below, since "sofa" is a complete token of "Blue Sofa",
 * not merely a substring of a longer word. */
export function fuzzyLabelMatch(a: string, b: string): boolean {
  const normA = normalizeLabel(a);
  const normB = normalizeLabel(b);
  if (normA.length === 0 || normB.length === 0) return false;
  if (normA === normB) return true;

  const tokensA = wordTokens(a);
  const tokensB = wordTokens(b);
  const [smaller, larger] = tokensA.size <= tokensB.size ? [tokensA, tokensB] : [tokensB, tokensA];
  if (smaller.size === 0) return false;
  return [...smaller].every((token) => larger.has(token));
}

interface MatchedPrior {
  readonly range: PlausibilityRange;
  /** The matched priors key, for the check's description (e.g. "sofa" or, on fallback, the
   * category itself). */
  readonly source: string;
}

/**
 * The most specific plausibility range for `item`: the longest `priors.items[item.category]` key
 * that fuzzy-matches its label (so "sofa" beats a shorter accidental match, and a specific item
 * always wins over the much wider category fallback), or `priors.categories[item.category]` when
 * no item keyword in that same category matches at all.
 *
 * Correctness review 8: the item-keyword lookup is restricted to `item.category`'s own keywords -
 * never the whole table - so a label cannot accidentally match a specific-item prior that belongs
 * to a different category (a "Dress" labeled `category: "clothing"` can never match the
 * `furniture` category's "dresser" keyword, regardless of how `fuzzyLabelMatch` itself behaves).
 */
export function matchPriorRange(
  item: Pick<InventoryCandidateItem, "label" | "category">,
  priors: InventoryPriorsTable,
): MatchedPrior {
  const normalizedLabel = normalizeLabel(item.label);
  const categoryItems = priors.items[item.category] ?? {};
  let best: { key: string; range: PlausibilityRange } | null = null;
  for (const [key, range] of Object.entries(categoryItems)) {
    if (!fuzzyLabelMatch(normalizedLabel, key)) continue;
    if (!best || key.length > best.key.length) best = { key, range };
  }
  if (best) return { range: best.range, source: best.key };
  return { range: priors.categories[item.category], source: item.category };
}

/** Exported for reuse by verifiers/walkthrough.ts's own plausibility check, which compares the
 * same kind of [low, high] pairs against the same priors table but for WalkthroughProposeItemAction
 * (a different shape than InventoryCandidateItem). */
export function rangesOverlap(a: readonly [number, number], b: readonly [number, number]): boolean {
  return a[0] <= b[1] && b[0] <= a[1];
}

/** "ranges ordered (low <= high)" - volume, weight and, when given, dimensionRange. One check
 * per present range on each item. */
export function checkRangesOrdered(items: readonly InventoryCandidateItem[]): InventoryCheck[] {
  const checks: InventoryCheck[] = [];
  items.forEach((item, index) => {
    const label = itemLabel(items, index);
    const volumeOrdered = item.volume.lowCuFt <= item.volume.highCuFt;
    checks.push({
      description: `item ${index} ('${label}'): volume range`,
      passed: volumeOrdered,
      reason: volumeOrdered
        ? null
        : `lowCuFt (${item.volume.lowCuFt}) is greater than highCuFt (${item.volume.highCuFt})`,
      itemIndices: [index],
    });
    const weightOrdered = item.weight.lowLb <= item.weight.highLb;
    checks.push({
      description: `item ${index} ('${label}'): weight range`,
      passed: weightOrdered,
      reason: weightOrdered
        ? null
        : `lowLb (${item.weight.lowLb}) is greater than highLb (${item.weight.highLb})`,
      itemIndices: [index],
    });
    if (item.dimensionRange) {
      const dimensionOrdered = item.dimensionRange.lowIn <= item.dimensionRange.highIn;
      checks.push({
        description: `item ${index} ('${label}'): dimension range`,
        passed: dimensionOrdered,
        reason: dimensionOrdered
          ? null
          : `lowIn (${item.dimensionRange.lowIn}) is greater than highIn (${item.dimensionRange.highIn})`,
        itemIndices: [index],
      });
    }
  });
  return checks;
}

const UNIT_MIN = 0;
const UNIT_MAX = 1;

/** "bounding boxes inside 0-1, and image indexes valid" - one combined check per item.
 * `imageCount` is the number of images actually sent in this request (InventoryFromCaptureInput.
 * images.length), which can be fewer than the schema's own 0-9 bound on `seenInImageIndex`
 * allows, so this must be checked against the real request, not just the schema. A bounding
 * box's own x/y/width/height are already schema-bounded to 0-1 individually, but `x + width` and
 * `y + height` staying within 1 (the box fits inside the image) is a cross-field constraint
 * JSON Schema cannot express (schemas/README.md rule 10), so it is checked here. */
export function checkImageReferences(
  items: readonly InventoryCandidateItem[],
  imageCount: number,
): InventoryCheck[] {
  return items.map((item, index) => {
    const label = itemLabel(items, index);
    const description = `item ${index} ('${label}'): image reference`;
    if (item.seenInImageIndex < 0 || item.seenInImageIndex >= imageCount) {
      return {
        description,
        passed: false,
        reason: `seenInImageIndex ${item.seenInImageIndex} is out of range for the ${imageCount} image(s) sent`,
        itemIndices: [index],
      };
    }
    const box = item.boundingBox;
    if (!box) return { description, passed: true, reason: null, itemIndices: [index] };
    const withinUnitRange = [box.x, box.y, box.width, box.height].every(
      (value) => value >= UNIT_MIN && value <= UNIT_MAX,
    );
    if (!withinUnitRange) {
      return {
        description,
        passed: false,
        reason: `boundingBox has a field outside [0, 1]: ${JSON.stringify(box)}`,
        itemIndices: [index],
      };
    }
    if (box.x + box.width > UNIT_MAX || box.y + box.height > UNIT_MAX) {
      return {
        description,
        passed: false,
        reason: `boundingBox extends past the image edge: ${JSON.stringify(box)}`,
        itemIndices: [index],
      };
    }
    return { description, passed: true, reason: null, itemIndices: [index] };
  });
}

/** "quantity >= 1" - already enforced by schemas/ai/InventoryCandidateItem.schema.json's
 * `minimum: 1` for any output that reaches this far, but kept as its own, independently testable
 * check: evals and future callers may construct an InventoryCandidateItem by hand, bypassing Ajv
 * (docs/briefs/phase-1c-inventory-task.md lists it as its own verifier). */
export function checkQuantities(items: readonly InventoryCandidateItem[]): InventoryCheck[] {
  return items.map((item, index) => {
    const passed = item.quantity >= 1;
    return {
      description: `item ${index} ('${itemLabel(items, index)}'): quantity`,
      passed,
      reason: passed ? null : `quantity ${item.quantity} must be at least 1`,
      itemIndices: [index],
    };
  });
}

function formatRange(range: readonly [number, number]): string {
  return `${range[0]}-${range[1]}`;
}

/** Scales a per-unit (quantity-1) prior range up to `quantity` units: `item.volume`/`item.weight`
 * are "for the whole quantity, not per unit" (schemas/ai/InventoryCandidateItem.schema.json), but
 * every prior - the specific item keywords and the category fallback alike - is a single unit's
 * typical range, so it must be multiplied by the reported quantity before the two are comparable
 * (correctness review 7: "6 medium boxes at 12-24 ft^3" is implausible against one box's 2-4 ft^3
 * prior, but plausible against 6x that same prior). A no-op at quantity 1. */
/** Exported for reuse by verifiers/walkthrough.ts's own plausibility check (same reason
 * `rangesOverlap` is exported above). */
export function scaleRange(range: PlausibilityRange, quantity: number): PlausibilityRange {
  return {
    volumeCuFt: [range.volumeCuFt[0] * quantity, range.volumeCuFt[1] * quantity],
    weightLb: [range.weightLb[0] * quantity, range.weightLb[1] * quantity],
  };
}

/** "plausibility against a per-category priors table" - for each item, the reported volume and
 * weight ranges (for the item's whole quantity) must each overlap the matched prior's range
 * (the specific item keyword's range when the label fuzzy-matches one in the item's own category,
 * else the much wider category fallback), scaled by the item's own `quantity` (correctness review
 * 7). */
export function checkPlausibility(
  items: readonly InventoryCandidateItem[],
  priors: InventoryPriorsTable,
): InventoryCheck[] {
  return items.map((item, index) => {
    const label = itemLabel(items, index);
    const prior = matchPriorRange(item, priors);
    const scaled = scaleRange(prior.range, item.quantity);
    const volumeOk = rangesOverlap([item.volume.lowCuFt, item.volume.highCuFt], scaled.volumeCuFt);
    const weightOk = rangesOverlap([item.weight.lowLb, item.weight.highLb], scaled.weightLb);
    const description = `item ${index} ('${label}', ${item.category}): plausibility vs '${prior.source}' prior (x${item.quantity})`;
    if (volumeOk && weightOk) {
      return { description, passed: true, reason: null, itemIndices: [index] };
    }
    const reasons: string[] = [];
    if (!volumeOk) {
      reasons.push(
        `volume ${formatRange([item.volume.lowCuFt, item.volume.highCuFt])} ft^3 does not overlap the typical ${formatRange(scaled.volumeCuFt)} ft^3 (${formatRange(prior.range.volumeCuFt)} ft^3 x${item.quantity})`,
      );
    }
    if (!weightOk) {
      reasons.push(
        `weight ${formatRange([item.weight.lowLb, item.weight.highLb])} lb does not overlap the typical ${formatRange(scaled.weightLb)} lb (${formatRange(prior.range.weightLb)} lb x${item.quantity})`,
      );
    }
    return { description, passed: false, reason: reasons.join("; "), itemIndices: [index] };
  });
}

/** "likely duplicates across images flagged" - a pair of items in *different* images (the same
 * item appearing twice within one image is just quantity, not a duplicate) sharing a category
 * and a fuzzy-matching label probably show the same physical object counted twice. Always
 * reported as `passed: false` - being flagged at all is the signal, matching
 * schemas/gateway/InventoryCheck.schema.json's description of this field. Purely informational
 * (does not feed escalation): the model may legitimately see the same real object in two photos
 * of the same room, so this is for the human reviewer, not proof of a broken extraction. */
export function checkDuplicates(items: readonly InventoryCandidateItem[]): InventoryCheck[] {
  const flags: InventoryCheck[] = [];
  for (let i = 0; i < items.length; i += 1) {
    for (let j = i + 1; j < items.length; j += 1) {
      const a = items[i];
      const b = items[j];
      if (!a || !b) continue;
      if (a.seenInImageIndex === b.seenInImageIndex) continue;
      if (a.category !== b.category) continue;
      if (!fuzzyLabelMatch(a.label, b.label)) continue;
      flags.push({
        description: `item ${i} ('${redactClassE(a.label)}') and item ${j} ('${redactClassE(b.label)}') may be the same object`,
        passed: false,
        reason: `both are category '${a.category}', seen in image ${a.seenInImageIndex} and image ${b.seenInImageIndex} respectively - check whether this is one item counted twice`,
        itemIndices: [i, j],
      });
    }
  }
  return flags;
}
