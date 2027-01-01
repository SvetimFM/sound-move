import type {
  InventoryCandidateItem,
  InventoryCandidates,
  InventoryFromCaptureInput,
} from "@homer/contracts";
import { validate } from "@homer/contracts";
import { describe, expect, it } from "vitest";
import type { InventoryPriorsTable } from "../src/inventory-priors";
import { inventoryPriors } from "../src/inventory-priors";
import { buildInventoryVerificationReport } from "../src/verifiers";
import {
  checkDuplicates,
  checkImageReferences,
  checkPlausibility,
  checkQuantities,
  checkRangesOrdered,
  fuzzyLabelMatch,
  matchPriorRange,
  normalizeLabel,
} from "../src/verifiers/inventory";

function item(overrides: Partial<InventoryCandidateItem> = {}): InventoryCandidateItem {
  return {
    label: "Blue sofa",
    category: "furniture",
    quantity: 1,
    quantityIsEstimate: false,
    volume: { lowCuFt: 30, highCuFt: 45, confidence: 0.6, method: "category_prior" },
    weight: { lowLb: 100, highLb: 180, confidence: 0.6, method: "category_prior" },
    dimensionRange: { lowIn: 78, highIn: 84, confidence: 0.5, method: "category_prior" },
    seenInImageIndex: 0,
    boundingBox: { x: 0.1, y: 0.4, width: 0.6, height: 0.4 },
    fragile: false,
    disassemblyNotes: null,
    confidence: 0.8,
    ...overrides,
  };
}

describe("normalizeLabel / fuzzyLabelMatch", () => {
  it("lowercases, strips punctuation and collapses whitespace", () => {
    expect(normalizeLabel("Blue  Sofa!")).toBe("blue sofa");
  });

  it("matches a specific label against a shorter keyword in either direction", () => {
    expect(fuzzyLabelMatch("Blue Sofa", "sofa")).toBe(true);
    expect(fuzzyLabelMatch("sofa", "Blue Sofa")).toBe(true);
    expect(fuzzyLabelMatch("Blue Sofa", "dresser")).toBe(false);
  });

  it("never matches an empty label", () => {
    expect(fuzzyLabelMatch("", "sofa")).toBe(false);
  });

  // Correctness review 8: "fuzzyLabelMatch drops the raw substring branch and keeps only the
  // word-token-subset match" - a contiguous-substring relationship between two whole different
  // words must never count as a match on its own.
  it("does not match on a bare contiguous substring between two different words", () => {
    expect(fuzzyLabelMatch("Dress", "dresser")).toBe(false);
    expect(fuzzyLabelMatch("dresser", "Dress")).toBe(false);
    expect(fuzzyLabelMatch("Books", "bookshelf")).toBe(false);
    expect(fuzzyLabelMatch("bookshelf", "Books")).toBe(false);
  });

  it("still matches a whole word shared between two labels, word order and extra words aside", () => {
    expect(fuzzyLabelMatch("Blue Sofa", "sofa")).toBe(true);
    expect(fuzzyLabelMatch("Medium moving box", "box medium")).toBe(true);
  });
});

describe("matchPriorRange", () => {
  it("prefers the most specific item keyword over the category fallback", () => {
    const match = matchPriorRange({ label: "Blue sofa", category: "furniture" }, inventoryPriors);
    expect(match.source).toBe("sofa");
    expect(match.range).toEqual(inventoryPriors.items.furniture?.sofa);
  });

  it("prefers the longer of two matching keywords when both match", () => {
    // A controlled fixture (not the shipped priors table) so this genuinely exercises the
    // tie-break rule: both "box" and "box medium" match "Medium moving box"'s word tokens.
    const customPriors: InventoryPriorsTable = {
      items: {
        boxes: {
          box: { volumeCuFt: [1, 10], weightLb: [1, 100] },
          "box medium": { volumeCuFt: [2, 4], weightLb: [10, 50] },
        },
      },
      categories: inventoryPriors.categories,
    };
    const match = matchPriorRange({ label: "Medium moving box", category: "boxes" }, customPriors);
    expect(match.source).toBe("box medium");
  });

  it("matches the real priors table's box-size keywords despite word-order differences", () => {
    const match = matchPriorRange(
      { label: "Medium moving box", category: "boxes" },
      inventoryPriors,
    );
    expect(match.source).toBe("box medium");
    expect(match.range).toEqual(inventoryPriors.items.boxes?.["box medium"]);
  });

  it("falls back to the category prior when no item keyword matches", () => {
    const match = matchPriorRange(
      { label: "Unusual antique curio", category: "decor" },
      inventoryPriors,
    );
    expect(match.source).toBe("decor");
    expect(match.range).toEqual(inventoryPriors.categories.decor);
  });

  // Correctness review 8: "the prior item lookup is restricted to the item's own category" - a
  // label that textually resembles another category's item keyword must never match it.
  it("never matches an item keyword that belongs to a different category, even with an identical label", () => {
    const customPriors: InventoryPriorsTable = {
      items: {
        furniture: { dresser: { volumeCuFt: [20, 45], weightLb: [80, 200] } },
        clothing: {},
      },
      categories: inventoryPriors.categories,
    };
    const match = matchPriorRange({ label: "Dresser", category: "clothing" }, customPriors);
    // Falls back to the (much wider) clothing category prior - not the furniture "dresser" item
    // keyword, even though the label matches it exactly once normalized.
    expect(match.source).toBe("clothing");
    expect(match.range).toEqual(inventoryPriors.categories.clothing);
  });

  it("does not let a clothing 'Dress' match the furniture item keyword 'dresser'", () => {
    const match = matchPriorRange({ label: "Dress", category: "clothing" }, inventoryPriors);
    expect(match.source).toBe("clothing");
  });

  it("does not let a 'Books' label match the furniture item keyword 'bookshelf'", () => {
    const match = matchPriorRange({ label: "Books", category: "books" }, inventoryPriors);
    expect(match.source).not.toBe("bookshelf");
  });
});

describe("checkRangesOrdered", () => {
  it("passes well-ordered volume, weight and dimension ranges", () => {
    const checks = checkRangesOrdered([item()]);
    expect(checks.every((c) => c.passed)).toBe(true);
    expect(checks).toHaveLength(3); // volume, weight, dimensionRange (present)
  });

  it("skips the dimension check when dimensionRange is null", () => {
    expect(checkRangesOrdered([item({ dimensionRange: null })])).toHaveLength(2);
  });

  it("fails an inverted volume range", () => {
    const checks = checkRangesOrdered([
      item({ volume: { lowCuFt: 80, highCuFt: 30, confidence: null, method: null } }),
    ]);
    const volumeCheck = checks.find((c) => c.description.includes("volume range"));
    expect(volumeCheck?.passed).toBe(false);
    expect(volumeCheck?.reason).toMatch(/greater than/);
  });

  it("fails an inverted weight range", () => {
    const checks = checkRangesOrdered([
      item({ weight: { lowLb: 200, highLb: 100, confidence: null, method: null } }),
    ]);
    expect(checks.find((c) => c.description.includes("weight range"))?.passed).toBe(false);
  });

  it("fails an inverted dimension range", () => {
    const checks = checkRangesOrdered([
      item({ dimensionRange: { lowIn: 90, highIn: 80, confidence: null, method: null } }),
    ]);
    expect(checks.find((c) => c.description.includes("dimension range"))?.passed).toBe(false);
  });
});

describe("checkImageReferences", () => {
  it("passes a valid image index and an in-bounds bounding box", () => {
    const checks = checkImageReferences([item()], 2);
    expect(checks[0]?.passed).toBe(true);
  });

  it("passes when boundingBox is null (index alone is still checked)", () => {
    const checks = checkImageReferences([item({ boundingBox: null })], 2);
    expect(checks[0]?.passed).toBe(true);
  });

  it("fails an out-of-range image index", () => {
    const checks = checkImageReferences([item({ seenInImageIndex: 5 })], 2);
    expect(checks[0]?.passed).toBe(false);
    expect(checks[0]?.reason).toMatch(/out of range/);
  });

  it("fails a negative image index", () => {
    const checks = checkImageReferences([item({ seenInImageIndex: -1 })], 2);
    expect(checks[0]?.passed).toBe(false);
  });

  it("fails a bounding box that extends past the image edge even though every field is within [0, 1]", () => {
    const checks = checkImageReferences(
      [item({ boundingBox: { x: 0.6, y: 0.6, width: 0.6, height: 0.3 } })],
      2,
    );
    expect(checks[0]?.passed).toBe(false);
    expect(checks[0]?.reason).toMatch(/past the image edge/);
  });
});

describe("checkQuantities", () => {
  it("passes quantity >= 1", () => {
    expect(checkQuantities([item({ quantity: 1 })])[0]?.passed).toBe(true);
    expect(checkQuantities([item({ quantity: 4 })])[0]?.passed).toBe(true);
  });

  it("fails a quantity under 1 (hand-constructed, bypassing the schema's own minimum: 1)", () => {
    const checks = checkQuantities([item({ quantity: 0 })]);
    expect(checks[0]?.passed).toBe(false);
    expect(checks[0]?.reason).toMatch(/at least 1/);
  });
});

describe("checkPlausibility", () => {
  it("passes a sofa whose reported ranges overlap the sofa prior (30-80 ft^3, 80-300 lb)", () => {
    expect(checkPlausibility([item()], inventoryPriors)[0]?.passed).toBe(true);
  });

  it("fails a sofa reported at an implausibly tiny volume and weight", () => {
    const tinySofa = item({
      volume: { lowCuFt: 1, highCuFt: 2, confidence: null, method: null },
      weight: { lowLb: 2, highLb: 4, confidence: null, method: null },
    });
    const check = checkPlausibility([tinySofa], inventoryPriors)[0];
    expect(check?.passed).toBe(false);
    expect(check?.reason).toMatch(/volume/);
    expect(check?.reason).toMatch(/weight/);
  });

  it("falls back to the much wider category range for a label with no specific keyword match", () => {
    const oddity = item({
      label: "Unusual antique curio",
      category: "decor",
      volume: { lowCuFt: 1, highCuFt: 2, confidence: null, method: null },
      weight: { lowLb: 2, highLb: 5, confidence: null, method: null },
    });
    const check = checkPlausibility([oddity], inventoryPriors)[0];
    expect(check?.passed).toBe(true);
    expect(check?.description).toContain("'decor' prior");
  });

  // Correctness review 7: "compare against the prior range multiplied by quantity for both
  // volume and weight" - item.volume/item.weight are for the item's *whole* quantity
  // (schemas/ai/InventoryCandidateItem.schema.json), but every prior entry is a single unit's
  // typical range, so it must be scaled by `quantity` before the two are comparable.
  describe("quantity-scaled plausibility", () => {
    it("passes 6 medium moving boxes reported at 12-24 ft^3 (implausible for one box, plausible for six)", () => {
      const sixBoxes = item({
        label: "Medium moving box",
        category: "boxes",
        quantity: 6,
        volume: { lowCuFt: 12, highCuFt: 24, confidence: null, method: null },
        weight: { lowLb: 60, highLb: 100, confidence: null, method: null },
      });
      const check = checkPlausibility([sixBoxes], inventoryPriors)[0];
      expect(check?.passed).toBe(true);
    });

    it("still fails a single box reported at the same 12-24 ft^3 - quantity scaling is not a free pass", () => {
      const oneBox = item({
        label: "Medium moving box",
        category: "boxes",
        quantity: 1,
        volume: { lowCuFt: 12, highCuFt: 24, confidence: null, method: null },
        weight: { lowLb: 30, highLb: 40, confidence: null, method: null },
      });
      const check = checkPlausibility([oneBox], inventoryPriors)[0];
      expect(check?.passed).toBe(false);
      expect(check?.reason).toMatch(/volume/);
    });

    it("passes 40 books at a realistic total volume and weight", () => {
      const books = item({
        label: "Book",
        category: "books",
        quantity: 40,
        volume: { lowCuFt: 3, highCuFt: 5, confidence: null, method: null },
        weight: { lowLb: 60, highLb: 90, confidence: null, method: null },
      });
      const check = checkPlausibility([books], inventoryPriors)[0];
      expect(check?.passed).toBe(true);
    });
  });
});

describe("checkDuplicates", () => {
  it("flags two same-category, fuzzy-matching items seen in different images", () => {
    const flags = checkDuplicates([
      item({ label: "Blue sofa", seenInImageIndex: 0 }),
      item({ label: "Sofa", seenInImageIndex: 1 }),
    ]);
    expect(flags).toHaveLength(1);
    expect(flags[0]?.passed).toBe(false);
  });

  it("does not flag the same item seen twice within the same image", () => {
    const flags = checkDuplicates([
      item({ label: "Blue sofa", seenInImageIndex: 0 }),
      item({ label: "Sofa", seenInImageIndex: 0 }),
    ]);
    expect(flags).toHaveLength(0);
  });

  it("does not flag two different categories even with matching labels", () => {
    const flags = checkDuplicates([
      item({ label: "Box", category: "boxes", seenInImageIndex: 0 }),
      item({ label: "Box", category: "other", seenInImageIndex: 1 }),
    ]);
    expect(flags).toHaveLength(0);
  });

  it("does not flag two genuinely different items in different images", () => {
    const flags = checkDuplicates([
      item({ label: "Blue sofa", seenInImageIndex: 0 }),
      item({ label: "Wooden dresser", seenInImageIndex: 1 }),
    ]);
    expect(flags).toHaveLength(0);
  });
});

// Security review fix round 2, item 3: redact.mts found that an access code the model echoed
// back from a photo survived in the response's `verification` block even though the same text
// was correctly redacted in `output` - every check that embeds a model-derived label into its
// description/reason must redact it the same way.
describe("verification checks redact class E from item labels (security review fix round 2, item 3)", () => {
  it("redacts an access code from checkRangesOrdered's description", () => {
    const checks = checkRangesOrdered([item({ label: "Sofa, gate code: 4521" })]);
    const described = checks.map((c) => c.description).join(" ");
    expect(described).not.toContain("4521");
    expect(described).toContain("[REDACTED]");
  });

  it("redacts an access code from checkImageReferences' description", () => {
    const checks = checkImageReferences([item({ label: "Sofa, gate code: 4521" })], 1);
    const described = checks.map((c) => c.description).join(" ");
    expect(described).not.toContain("4521");
    expect(described).toContain("[REDACTED]");
  });

  it("redacts an access code from checkQuantities' description", () => {
    const checks = checkQuantities([item({ label: "Sofa, gate code: 4521" })]);
    expect(checks[0]?.description).not.toContain("4521");
    expect(checks[0]?.description).toContain("[REDACTED]");
  });

  it("redacts an access code from checkPlausibility's description", () => {
    const checks = checkPlausibility([item({ label: "Sofa, gate code: 4521" })], inventoryPriors);
    expect(checks[0]?.description).not.toContain("4521");
    expect(checks[0]?.description).toContain("[REDACTED]");
  });

  it("redacts an access code from checkDuplicates' description, on either flagged item", () => {
    const flags = checkDuplicates([
      item({ label: "Sofa, gate code: 4521", seenInImageIndex: 0 }),
      item({ label: "Sofa, gate code: 4521", seenInImageIndex: 1 }),
    ]);
    expect(flags).toHaveLength(1);
    expect(flags[0]?.description).not.toContain("4521");
    expect(flags[0]?.description).toContain("[REDACTED]");
  });

  it("redacts an access code from the full InventoryVerificationReport the gateway returns to the caller", () => {
    const output: InventoryCandidates = {
      items: [item({ label: "Sofa, sticky note on it: Alarm code: 4521" })],
      roomNotes: null,
    };
    const input: InventoryFromCaptureInput = {
      roomKind: "living",
      images: [{ index: 0, mediaType: "image_jpeg", data: "AAAA", widthPx: 100, heightPx: 100 }],
      roomPlanSummary: null,
    };
    const report = buildInventoryVerificationReport(output, input);
    const serialized = JSON.stringify(report);
    expect(serialized).not.toContain("4521");
    expect(serialized).toContain("[REDACTED]");
    expect(validate("InventoryVerificationReport", report).valid).toBe(true);
  });
});

// Fix round 1 item 4: "structured duplicate pairs" - itemIndices is populated independently of
// description's free text, so a client never has to parse it to find which item(s) a check is
// about.
describe("itemIndices (fix round 1 item 4)", () => {
  it("is a single-entry array for a structural, quantity or plausibility check", () => {
    expect(checkRangesOrdered([item()])[0]?.itemIndices).toEqual([0]);
    expect(checkImageReferences([item()], 1)[0]?.itemIndices).toEqual([0]);
    expect(checkQuantities([item()])[0]?.itemIndices).toEqual([0]);
    expect(checkPlausibility([item()], inventoryPriors)[0]?.itemIndices).toEqual([0]);
  });

  it("is the two-entry [i, j] pair for a duplicate flag, regardless of each item's own label text", () => {
    // A label that itself contains the literal substring " and item 7" used to break the old
    // description-parsing approach (InventoryVerificationFlags.duplicatePair(fromDescription:)
    // on the Swift side): the parser found the first " and item " substring, which could be the
    // one inside this label, not the one separating the two real indices. itemIndices sidesteps
    // that entirely - it is never derived from the text.
    const flags = checkDuplicates([
      item({ label: "Sofa and item 7 units, blue", category: "furniture", seenInImageIndex: 0 }),
      item({ label: "Sofa", category: "furniture", seenInImageIndex: 1 }),
    ]);
    expect(flags).toHaveLength(1);
    expect(flags[0]?.itemIndices).toEqual([0, 1]);
  });
});

describe("buildInventoryVerificationReport", () => {
  it("combines structural, plausibility and duplicate checks for the same output and input", () => {
    const output: InventoryCandidates = { items: [item()], roomNotes: null };
    const input: InventoryFromCaptureInput = {
      roomKind: "living",
      images: [
        { index: 0, mediaType: "image_jpeg", data: "AAAA", widthPx: 100, heightPx: 100 },
        { index: 1, mediaType: "image_jpeg", data: "AAAA", widthPx: 100, heightPx: 100 },
      ],
      roomPlanSummary: null,
    };
    const report = buildInventoryVerificationReport(output, input);
    expect(report.structuralChecks.length).toBeGreaterThan(0);
    expect(report.structuralChecks.every((c) => c.passed)).toBe(true);
    expect(report.plausibilityChecks).toHaveLength(1);
    expect(report.duplicateFlags).toEqual([]);
    expect(validate("InventoryVerificationReport", report).valid).toBe(true);
  });
});
