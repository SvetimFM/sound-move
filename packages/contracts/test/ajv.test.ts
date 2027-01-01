/**
 * Security review fix round 2, item 1: `validateFirstError` is a second Ajv instance compiled
 * with `allErrors: false`, used by the gateway's own request-body validation
 * (services/gateway/src/app.ts) so a schema-shaped-wrong body with many failing
 * elements/properties (ajvflat.mts: a flat array of numbers where an array of objects was
 * expected) can never force Ajv to collect one error per failure. `validate` (allErrors: true,
 * unchanged) still collects every error, for every other caller.
 */
import { describe, expect, it } from "vitest";
import { validate, validateFirstError } from "../src/ajv";

describe("validateFirstError", () => {
  it("stops at the first error instead of collecting one per failing array element", () => {
    const manyWrongElements = Array.from({ length: 5_000 }, () => 0);
    const data = {
      roomKind: "living",
      roomPlanSummary: null,
      images: manyWrongElements,
    };

    const result = validateFirstError("InventoryFromCaptureInput", data);

    expect(result.valid).toBe(false);
    if (result.valid) return;
    expect(result.errors).not.toBeNull();
    expect(result.errors?.length).toBe(1);
  });

  it("still reports a valid instance as valid, with the typed data returned", () => {
    const data = {
      roomKind: "living",
      roomPlanSummary: null,
      images: [{ index: 0, mediaType: "image_jpeg", data: "AAAA", widthPx: 10, heightPx: 10 }],
    };
    const result = validateFirstError("InventoryFromCaptureInput", data);
    expect(result.valid).toBe(true);
  });

  it("differs from validate() only in how many errors it collects, for the same invalid input", () => {
    const manyWrongElements = Array.from({ length: 5_000 }, () => 0);
    const data = {
      roomKind: "living",
      roomPlanSummary: null,
      images: manyWrongElements,
    };

    const allErrorsResult = validate("InventoryFromCaptureInput", data);
    const firstErrorResult = validateFirstError("InventoryFromCaptureInput", data);

    expect(allErrorsResult.valid).toBe(false);
    expect(firstErrorResult.valid).toBe(false);
    if (allErrorsResult.valid || firstErrorResult.valid) return;
    expect(allErrorsResult.errors?.length ?? 0).toBeGreaterThan(1);
    expect(firstErrorResult.errors?.length).toBe(1);
  });

  it("throws on an unregistered schema title, the same as validate()", () => {
    expect(() => validateFirstError("NotARealSchema", {})).toThrow(/No schema registered/);
  });
});
