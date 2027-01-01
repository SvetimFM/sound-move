/**
 * Bundles a @homer/contracts schema into one self-contained document for a provider's
 * structured-output mechanism (docs/architecture/ai-layer.md, "Structured outputs and
 * verification": "Send the task's output schema, bundled into one document (refs inlined),
 * through the provider's structured-output or tool mechanism. Adapters strip keywords a provider
 * doesn't support; Ajv validation afterwards still enforces the full schema").
 *
 * Every cross-file "$ref" (schemas/README.md rule 2: relative paths like
 * "../common/Money.schema.json") only resolves within this repo's schemas/ layout, which a
 * provider has no access to - so every $ref reachable from the root schema is inlined here into
 * a local "$defs" entry and rewritten to "#/$defs/<Title>". Keywords outside
 * PROVIDER_SUPPORTED_KEYWORDS are dropped (the claude-api skill's "JSON Schema Limitations": no
 * minLength/minimum/pattern/etc.); this only loosens what we *ask* the model to self-constrain to
 * - the gateway always validates the raw response against the real, un-stripped schema
 * afterwards.
 *
 * `oneOf` needs its own handling: the claude-api skill's documented structured-output JSON
 * Schema support lists `anyOf`/`allOf` but not `oneOf` at all, while schemas/README.md rule 9
 * requires every union on disk to be `oneOf` + `discriminator` (there is no other sanctioned way
 * to describe a discriminated union's shape in our schemas). Core 1 W1's `walkthrough_step` is
 * the first task whose output schema actually is one (`WalkthroughAction`) - exactly the "future
 * task" this module used to flag as the open question. The fix: convert `oneOf` to `anyOf` when
 * bundling (`discriminator` itself is simply dropped, like any other keyword outside
 * PROVIDER_SUPPORTED_KEYWORDS - it was never kept even when `oneOf` was still rejected outright).
 * This is lossless for every oneOf our schemas actually produce: each member sets `type` to its
 * own distinct literal `const`, so an instance can structurally satisfy at most one member - for
 * such a member set, "matches at least one" (`anyOf`) and "matches exactly one" (`oneOf`) pick
 * out exactly the same instances. The provider-facing copy is only ever a generation aid in any
 * case; Ajv still validates the raw response against the real, un-stripped `oneOf` schema
 * afterwards (correctness review 14's original concern - silently bundling a union "with no
 * shape at all" - no longer applies, since the converted `anyOf` describes the same shape).
 */
import { schemaByTitle } from "@homer/contracts";
import type { BundledSchema } from "./types";

const SCHEMA_ID_PREFIX = "https://homer.invalid/schemas/";

/** The keywords Anthropic's structured-output JSON Schema format supports (the claude-api
 * skill's "JSON Schema Limitations"), documented here as the single source of truth: tests
 * assert against this list by name rather than maintaining their own separate copy of it
 * (correctness review 14). Notably includes `allOf` and excludes `oneOf` - see the module note
 * above. */
export const PROVIDER_SUPPORTED_KEYWORDS: readonly string[] = [
  "type",
  "description",
  "properties",
  "required",
  "additionalProperties",
  "items",
  "enum",
  "const",
  "anyOf",
  "allOf",
  "$ref",
  "format",
];

const KEPT_KEYWORDS = new Set(PROVIDER_SUPPORTED_KEYWORDS);

function relPathFromId(id: unknown): string {
  if (typeof id !== "string" || !id.startsWith(SCHEMA_ID_PREFIX)) {
    throw new Error(`schema-bundle: schema has no usable "$id": ${JSON.stringify(id)}`);
  }
  return id.slice(SCHEMA_ID_PREFIX.length);
}

/** Resolves a $ref's relative path against the repo-relative path of the file it appears in,
 * mirroring tools/codegen/src/parser.ts's resolveRefPath (posix-style, "." and ".." aware). */
function resolveRefPath(fromRelPath: string, refPath: string): string {
  const resolved = fromRelPath.split("/").slice(0, -1);
  for (const segment of refPath.split("/")) {
    if (segment === "" || segment === ".") continue;
    if (segment === "..") {
      resolved.pop();
      continue;
    }
    resolved.push(segment);
  }
  return resolved.join("/");
}

interface BundleContext {
  readonly relPathByTitle: ReadonlyMap<string, string>;
  readonly titleByRelPath: ReadonlyMap<string, string>;
  readonly defs: Record<string, unknown>;
  readonly inProgress: Set<string>;
}

function buildIndex(): Pick<BundleContext, "relPathByTitle" | "titleByRelPath"> {
  const relPathByTitle = new Map<string, string>();
  const titleByRelPath = new Map<string, string>();
  for (const [title, schema] of Object.entries(schemaByTitle)) {
    const relPath = relPathFromId((schema as Record<string, unknown>).$id);
    relPathByTitle.set(title, relPath);
    titleByRelPath.set(relPath, title);
  }
  return { relPathByTitle, titleByRelPath };
}

/**
 * Transforms one JSON Schema *node* (a struct/enum/union schema, or anything that fills the same
 * slot: a property's schema, an array's "items", a oneOf/anyOf member). Not for "properties"
 * itself, whose own keys are field names rather than schema keywords - transformPropertiesMap
 * handles that one map-shaped exception.
 */
function transformSchemaNode(node: unknown, currentRelPath: string, ctx: BundleContext): unknown {
  if (node === null || typeof node !== "object" || Array.isArray(node)) {
    return node;
  }
  const obj = node as Record<string, unknown>;

  if (typeof obj.$ref === "string") {
    const targetRelPath = resolveRefPath(currentRelPath, obj.$ref);
    const targetTitle = ctx.titleByRelPath.get(targetRelPath);
    if (!targetTitle) {
      throw new Error(`schema-bundle: cannot resolve $ref "${obj.$ref}" from "${currentRelPath}"`);
    }
    ensureDef(targetTitle, ctx);
    const bundled: Record<string, unknown> = { $ref: `#/$defs/${targetTitle}` };
    // A $ref's own sibling "description" (allowed since Draft 2019-09, used throughout
    // schemas/ e.g. EventEnvelope.streamType) carries field-specific context the def's generic
    // description doesn't - keep it rather than letting the bare $ref swallow it.
    if (typeof obj.description === "string") {
      bundled.description = obj.description;
    }
    return bundled;
  }

  const out: Record<string, unknown> = {};
  for (const key of Object.keys(obj)) {
    if (key === "oneOf") {
      // See this module's own doc comment: converted losslessly to anyOf, never kept as-is.
      out.anyOf = (obj.oneOf as unknown[]).map((member) =>
        transformSchemaNode(member, currentRelPath, ctx),
      );
      continue;
    }
    if (!KEPT_KEYWORDS.has(key)) continue;
    if (key === "properties") {
      out.properties = transformPropertiesMap(obj.properties, currentRelPath, ctx);
      continue;
    }
    if (key === "items") {
      out.items = transformSchemaNode(obj.items, currentRelPath, ctx);
      continue;
    }
    if (key === "anyOf" || key === "allOf") {
      out[key] = (obj[key] as unknown[]).map((member) =>
        transformSchemaNode(member, currentRelPath, ctx),
      );
      continue;
    }
    if (key === "additionalProperties" && typeof obj.additionalProperties === "object") {
      // Always literal `false` in every schema on disk today (schemas/README.md rule 5/6: a
      // map type uses "additionalProperties": <schema> instead of "properties" - no map type
      // exists yet), but handled as a schema node too in case one is added later.
      out.additionalProperties = transformSchemaNode(obj.additionalProperties, currentRelPath, ctx);
      continue;
    }
    // type, description, required, additionalProperties: false, enum, const, format - plain
    // values (or arrays of plain strings), copied as-is.
    out[key] = obj[key];
  }
  return out;
}

/** "properties" maps a field name to its own schema node - the keys here are never JSON Schema
 * keywords, so (unlike transformSchemaNode's own keys) every one of them is kept. */
function transformPropertiesMap(
  properties: unknown,
  currentRelPath: string,
  ctx: BundleContext,
): Record<string, unknown> {
  const map = properties as Record<string, unknown>;
  const out: Record<string, unknown> = {};
  for (const propertyName of Object.keys(map)) {
    out[propertyName] = transformSchemaNode(map[propertyName], currentRelPath, ctx);
  }
  return out;
}

function ensureDef(title: string, ctx: BundleContext): void {
  if (ctx.defs[title] !== undefined || ctx.inProgress.has(title)) return;
  const relPath = ctx.relPathByTitle.get(title);
  if (!relPath) {
    throw new Error(`schema-bundle: unknown schema title "${title}"`);
  }
  ctx.inProgress.add(title);
  ctx.defs[title] = transformSchemaNode(schemaByTitle[title], relPath, ctx);
  ctx.inProgress.delete(title);
}

/** Bundles the named @homer/contracts schema (by title) into one `{ title, schema }` ready to
 * hand a ModelAdapter as `ModelRequest.responseSchema`. */
export function bundleSchemaForProvider(title: string): BundledSchema {
  const { relPathByTitle, titleByRelPath } = buildIndex();
  const ctx: BundleContext = { relPathByTitle, titleByRelPath, defs: {}, inProgress: new Set() };
  const rootRelPath = relPathByTitle.get(title);
  if (!rootRelPath) {
    throw new Error(`schema-bundle: unknown schema title "${title}"`);
  }
  const root = transformSchemaNode(schemaByTitle[title], rootRelPath, ctx) as Record<
    string,
    unknown
  >;
  const schema = Object.keys(ctx.defs).length > 0 ? { ...root, $defs: ctx.defs } : root;
  return { title, schema };
}
