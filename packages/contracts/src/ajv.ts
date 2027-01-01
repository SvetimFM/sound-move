/**
 * Hand-written: the one Ajv instance every generated validator (generated/validators.ts) shares,
 * built from the raw schemas embedded in generated/schemas.ts. Not generated because it's the
 * place that absorbs Ajv-specific wiring (including the discriminator fallback below) so the
 * generated code stays trivial.
 */

import type { ErrorObject, ValidateFunction } from "ajv";
import Ajv2020 from "ajv/dist/2020";
import addFormats from "ajv-formats";
import { schemaByTitle } from "./generated/schemas";

export class SchemaValidationError extends Error {
  readonly title: string;
  readonly errors: ErrorObject[] | null;

  constructor(title: string, errors: ErrorObject[] | null) {
    super(`"${title}" failed schema validation: ${summarize(errors)}`);
    this.name = "SchemaValidationError";
    this.title = title;
    this.errors = errors;
  }
}

function summarize(errors: ErrorObject[] | null): string {
  if (!errors || errors.length === 0) return "(no error detail)";
  return errors.map((e) => `${e.instancePath || "/"} ${e.message ?? ""}`.trim()).join("; ");
}

export type ValidationResult<T> =
  | { valid: true; data: T }
  | { valid: false; errors: ErrorObject[] | null };

function buildAjv(allErrors: boolean): Ajv2020 {
  const ajv = new Ajv2020({ allErrors, strict: true, discriminator: true });
  addFormats(ajv);
  for (const [title, schema] of Object.entries(schemaByTitle)) {
    ajv.addSchema(forAjv(schema as Record<string, unknown>), title);
  }
  return ajv;
}

/**
 * Ajv's discriminator fast path expects oneOf members to be inline objects with their own
 * "properties", not members referenced by $ref, and throws a strict-mode error once a schema
 * that uses it is actually compiled (lazily, on first use - not at addSchema time). Every
 * discriminated union in this schema subset references members by $ref instead
 * (schemas/README.md rule 9), so Ajv can never use that fast path here. We always drop the
 * keyword before handing a schema to Ajv and rely on plain oneOf + const, which is exclusive on
 * its own; the schema file on disk keeps "discriminator" for the Swift/TS emitters. See ADR-0002.
 */
function forAjv(schema: Record<string, unknown>): Record<string, unknown> {
  if (!("discriminator" in schema)) return schema;
  const { discriminator: _discriminator, ...withoutDiscriminator } = schema;
  return withoutDiscriminator;
}

const ajv = buildAjv(true);
const compiled = new Map<string, ValidateFunction>();

// Security review fix round 2, item 1: a second Ajv instance, compiled with `allErrors: false`,
// for the gateway's own request-body validation only (services/gateway/src/app.ts). ajvflat.mts
// (the fix-round-2 reproduction) showed that `allErrors: true`'s error collection is itself a
// memory/time amplifier independent of JSON.parse: a body that is schema-shaped-wrong at scale
// (for example a flat array of numbers where an array of objects was expected) makes Ajv walk
// and collect one error per failing element/property, however many that is. The gateway only ever
// echoes the first `MAX_AJV_ERROR_DETAILS` errors back to the caller anyway, so stopping at the
// very first error loses no caller-visible behavior there. Every other caller of this module -
// fixtures tests, evals, the codegen-emitted validators' own `validate()` below - keeps the
// original `allErrors: true` instance, unchanged, since they rely on seeing every violation a
// fixture or input actually has, not just the first.
const ajvFirstError = buildAjv(false);
const compiledFirstError = new Map<string, ValidateFunction>();

function getValidateFunction(
  title: string,
  instance: Ajv2020,
  cache: Map<string, ValidateFunction>,
): ValidateFunction {
  const cached = cache.get(title);
  if (cached) return cached;
  const fn = instance.getSchema(title);
  if (!fn) throw new Error(`No schema registered for title "${title}"`);
  cache.set(title, fn);
  return fn;
}

export function validate<T>(title: string, data: unknown): ValidationResult<T> {
  const fn = getValidateFunction(title, ajv, compiled);
  const valid = fn(data) as boolean;
  if (valid) return { valid: true, data: data as T };
  return { valid: false, errors: fn.errors ? [...fn.errors] : null };
}

/** Identical to `validate` except it stops at Ajv's first error instead of collecting every
 * one (security review fix round 2, item 1) - see the module note on `ajvFirstError` above. Used
 * by the gateway's own request-body validation; every other caller should keep using `validate`. */
export function validateFirstError<T>(title: string, data: unknown): ValidationResult<T> {
  const fn = getValidateFunction(title, ajvFirstError, compiledFirstError);
  const valid = fn(data) as boolean;
  if (valid) return { valid: true, data: data as T };
  return { valid: false, errors: fn.errors ? [...fn.errors] : null };
}
