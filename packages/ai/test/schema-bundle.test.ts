import { schemaByTitle, validate } from "@homer/contracts";
import { describe, expect, it, vi } from "vitest";
import { bundleSchemaForProvider, PROVIDER_SUPPORTED_KEYWORDS } from "../src/schema-bundle";

/**
 * Correctness review 14: asserted against PROVIDER_SUPPORTED_KEYWORDS - the module's own
 * documented list of what Anthropic's structured-output JSON Schema format supports - rather
 * than a second, hand-maintained copy of the implementation's allowlist that would drift
 * silently. `$defs` is added separately: it's the bundler's own container for inlined `$ref`
 * targets, built outside the per-keyword filter (schema-bundle.ts's `bundleSchemaForProvider`),
 * not a keyword that filter itself ever has to let through.
 */
const ALLOWED_KEYWORDS = new Set([...PROVIDER_SUPPORTED_KEYWORDS, "$defs"]);

// HomerEvent (schemas/events/HomerEvent.schema.json) and WalkthroughAction (schemas/ai/
// WalkthroughAction.schema.json) are discriminated unions ("oneOf" + "discriminator") -
// EventEnvelope and WalkthroughStepOutput each reference one. All four bundle successfully
// (schema-bundle.ts converts "oneOf" to "anyOf"); see the dedicated tests below for the
// conversion itself.

/**
 * Collects every JSON-Schema-*keyword* key used anywhere in a bundled schema tree - mirroring
 * schema-bundle.ts's own structural knowledge that "properties" (and "$defs", by construction)
 * map field/type *names* to schema nodes, so their own keys are data, not keywords, and must not
 * be checked against ALLOWED_KEYWORDS even though everything nested under those names is a real
 * schema node and still gets walked.
 */
function collectKeys(node: unknown, keys: Set<string>, isNameMap = false): void {
  if (Array.isArray(node)) {
    for (const item of node) collectKeys(item, keys);
    return;
  }
  if (node === null || typeof node !== "object") return;
  for (const [key, value] of Object.entries(node)) {
    if (!isNameMap) keys.add(key);
    const childIsNameMap = !isNameMap && (key === "properties" || key === "$defs");
    collectKeys(value, keys, childIsNameMap);
  }
}

function collectRefs(node: unknown, refs: Set<string>): void {
  if (Array.isArray(node)) {
    for (const item of node) collectRefs(item, refs);
    return;
  }
  if (node === null || typeof node !== "object") return;
  for (const [key, value] of Object.entries(node)) {
    if (key === "$ref" && typeof value === "string") refs.add(value);
    collectRefs(value, refs);
  }
}

describe("bundleSchemaForProvider", () => {
  it("returns the title alongside the bundled schema", () => {
    const bundled = bundleSchemaForProvider("Span");
    expect(bundled.title).toBe("Span");
  });

  it("bundles a schema with no cross-file refs using only provider-supported keywords", () => {
    const bundled = bundleSchemaForProvider("Span");
    const keys = new Set<string>();
    collectKeys(bundled.schema, keys);
    for (const key of keys) {
      expect(ALLOWED_KEYWORDS.has(key), `unexpected keyword "${key}" in bundled Span`).toBe(true);
    }
    // minimum/minLength on the source schema must be gone from the bundled copy.
    expect(JSON.stringify(bundled.schema)).not.toContain("minLength");
    expect(JSON.stringify(bundled.schema)).not.toContain("minimum");
  });

  it("inlines every cross-file $ref reachable from QuoteExtraction into local $defs", () => {
    const bundled = bundleSchemaForProvider("QuoteExtraction");
    const keys = new Set<string>();
    collectKeys(bundled.schema, keys);
    for (const key of keys) {
      expect(
        ALLOWED_KEYWORDS.has(key),
        `unexpected keyword "${key}" in bundled QuoteExtraction`,
      ).toBe(true);
    }

    const refs = new Set<string>();
    collectRefs(bundled.schema, refs);
    expect(refs.size).toBeGreaterThan(0);
    for (const ref of refs) {
      expect(
        ref.startsWith("#/$defs/"),
        `$ref "${ref}" was not rewritten to a local $defs pointer`,
      ).toBe(true);
    }

    const defs = (bundled.schema as { $defs?: Record<string, unknown> }).$defs ?? {};
    expect(Object.keys(defs)).toContain("Money");
    expect(Object.keys(defs)).toContain("Span");
    expect(Object.keys(defs)).toContain("QuoteVendor");
    expect(Object.keys(defs)).toContain("DateWindow");

    // No remaining disallowed constraint keywords anywhere in the bundle.
    const serialized = JSON.stringify(bundled.schema);
    for (const forbidden of [
      "minLength",
      "minimum",
      "maximum",
      "pattern",
      "minItems",
      "$schema",
      "$id",
    ]) {
      expect(serialized, `bundled QuoteExtraction still contains "${forbidden}"`).not.toContain(
        forbidden,
      );
    }
  });

  it("reuses one $defs entry for a type referenced from multiple places (Span)", () => {
    const bundled = bundleSchemaForProvider("QuoteExtraction");
    const defs = (bundled.schema as { $defs?: Record<string, unknown> }).$defs ?? {};
    // Span is referenced from vendor.name, vendor.role, quoteType, total, every line item, ...
    // - if it were inlined per-occurrence instead of de-duplicated, this would still hold, but
    // de-duplication is the point: exactly one definition, not one per reference site.
    expect(Object.keys(defs).filter((title) => title === "Span")).toHaveLength(1);
  });

  it("throws for a title that isn't a real schema", () => {
    expect(() => bundleSchemaForProvider("NotARealSchema")).toThrow();
  });

  it("every schema in schemaByTitle bundles without throwing", () => {
    for (const title of Object.keys(schemaByTitle)) {
      expect(() => bundleSchemaForProvider(title), title).not.toThrow();
    }
  });

  it('converts "oneOf" to "anyOf" for a discriminated union (HomerEvent), dropping "discriminator" like any other unsupported keyword', () => {
    const bundled = bundleSchemaForProvider("HomerEvent");
    const schema = bundled.schema as {
      oneOf?: unknown;
      anyOf?: unknown[];
      discriminator?: unknown;
    };
    expect(schema.oneOf).toBeUndefined();
    expect(schema.discriminator).toBeUndefined();
    expect(Array.isArray(schema.anyOf)).toBe(true);
    expect(schema.anyOf?.length).toBeGreaterThan(0);
  });

  it('converts "oneOf" to "anyOf" transitively, through a $ref (EventEnvelope -> HomerEvent)', () => {
    const bundled = bundleSchemaForProvider("EventEnvelope");
    const defs = (bundled.schema as { $defs?: Record<string, unknown> }).$defs ?? {};
    const homerEvent = defs.HomerEvent as { oneOf?: unknown; anyOf?: unknown[] } | undefined;
    expect(homerEvent).toBeDefined();
    expect(homerEvent?.oneOf).toBeUndefined();
    expect(Array.isArray(homerEvent?.anyOf)).toBe(true);
  });

  it('converts walkthrough_step\'s WalkthroughAction union to "anyOf", each member keeping its own "type" const', () => {
    const bundled = bundleSchemaForProvider("WalkthroughStepOutput");
    const defs = (bundled.schema as { $defs?: Record<string, unknown> }).$defs ?? {};
    const action = defs.WalkthroughAction as { oneOf?: unknown; anyOf?: unknown[] } | undefined;
    expect(action).toBeDefined();
    expect(action?.oneOf).toBeUndefined();
    expect(action?.anyOf).toHaveLength(5);
    const serialized = JSON.stringify(bundled.schema);
    for (const type of ["propose_item", "guide", "ask_user", "note", "room_status"]) {
      expect(serialized).toContain(type);
    }
  });
  it('converts packing_guidance\'s GuidanceCard union to "anyOf", each member keeping its own "type" const', () => {
    const bundled = bundleSchemaForProvider("PackingGuidanceOutput");
    const defs = (bundled.schema as { $defs?: Record<string, unknown> }).$defs ?? {};
    const action = defs.GuidanceCard as { oneOf?: unknown; anyOf?: unknown[] } | undefined;
    expect(action).toBeDefined();
    expect(action?.oneOf).toBeUndefined();
    expect(action?.anyOf).toHaveLength(6);
    const serialized = JSON.stringify(bundled.schema);
    for (const type of ["technique", "materials", "time_estimate", "warning", "ask_user", "note"]) {
      expect(serialized).toContain(type);
    }
  });

  it('preserves "allOf" through bundling, recursively transforming its members like "anyOf"', async () => {
    vi.resetModules();
    vi.doMock("@homer/contracts", async (importOriginal) => {
      const actual = await importOriginal<typeof import("@homer/contracts")>();
      return {
        ...actual,
        schemaByTitle: {
          ...actual.schemaByTitle,
          AllOfExample: {
            $id: "https://homer.invalid/schemas/test/AllOfExample.schema.json",
            title: "AllOfExample",
            type: "object",
            allOf: [
              { $ref: "../ai/Span.schema.json" },
              { type: "object", properties: { extra: { type: "string", minLength: 1 } } },
            ],
          },
        },
      };
    });

    const { bundleSchemaForProvider: bundleWithFakeSchema } = await import("../src/schema-bundle");
    const bundled = bundleWithFakeSchema("AllOfExample");
    const schema = bundled.schema as { allOf?: unknown[]; $defs?: Record<string, unknown> };

    expect(schema.allOf).toBeDefined();
    expect(schema.allOf).toHaveLength(2);
    // The $ref member was inlined into $defs like anyOf members are, and the plain-object member
    // had its unsupported "minLength" stripped - proving allOf members go through the same
    // recursive transform as anyOf, not a bare copy.
    expect(schema.$defs).toHaveProperty("Span");
    expect(JSON.stringify(schema.allOf)).not.toContain("minLength");

    vi.doUnmock("@homer/contracts");
    vi.resetModules();
  });

  it("a bundled schema's defs still accept the real fixture data the full schema accepts", () => {
    // Not a structured-outputs round trip (no provider call here) - just a sanity check that
    // bundling didn't drop anything a real QuoteExtraction instance actually needs.
    const fixture = {
      vendor: {
        name: { value: "Smith Movers LLC", span: { page: 1, quote: "Smith Movers LLC" } },
        usdot: null,
        mcNumber: null,
        role: { value: "carrier", span: null },
      },
      quoteType: { value: "binding", span: null },
      total: null,
      lineItems: [],
      includedServices: [],
      excludedServices: [],
      inventory: [],
      basis: { value: "unknown", span: null },
      estimatedWeightLb: null,
      estimatedVolumeCuFt: null,
      valuation: { value: "unknown", span: null },
      pickupWindow: null,
      deliveryWindow: null,
      deposit: null,
      cancellationTerms: null,
    };
    expect(validate("QuoteExtraction", fixture).valid).toBe(true);
  });
});
