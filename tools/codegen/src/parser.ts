/**
 * Parses schemas/**\/*.schema.json into the language-neutral IR (ir.ts), enforcing the subset
 * described in schemas/README.md. Every violation is collected (file + JSON pointer + message)
 * and thrown together as one CodegenValidationError, so a single run reports everything wrong
 * rather than just the first problem.
 */
import { readdirSync, readFileSync } from "node:fs";
import { join, posix, relative, sep } from "node:path";
import { CodegenValidationError, type SchemaError, SchemaParseError } from "./errors";
import type {
  Constraints,
  EnumType,
  FieldType,
  IR,
  IRField,
  StructType,
  TypeSlot,
  UnionMember,
} from "./ir";
import {
  capitalizeFirst,
  isCamelCase,
  isDottedLowerSnakeCase,
  isLowerSnakeCase,
  isPascalCase,
  swiftCaseNameFor,
} from "./naming";

type JsonValue = string | number | boolean | null | JsonValue[] | JsonObject;
type JsonObject = { [key: string]: JsonValue };

const FORBIDDEN_KEYWORDS = [
  "allOf",
  "if",
  "then",
  "else",
  "not",
  "patternProperties",
  "dependentSchemas",
  "unevaluatedProperties",
  "unevaluatedItems",
  "prefixItems",
  "$defs",
] as const;

const FORMAT_TYPES: Record<string, FieldType> = {
  uuid: { kind: "uuid" },
  "date-time": { kind: "dateTime" },
  date: { kind: "date" },
  uri: { kind: "uri" },
  email: { kind: "email" },
};

/** Reserved for the fallback case every generated Swift enum carries (emit-swift.ts); a schema
 * may not declare this as one of its own enum values. */
const RESERVED_ENUM_VALUE = "unrecognized";

interface FileEntry {
  relPath: string;
  json: JsonObject;
}

interface ParseContext {
  titleByFile: Map<string, string>;
  errors: SchemaError[];
  ir: IR;
  /**
   * Every generated type name registered so far (schema titles and inline-enum names
   * "<ParentTitle><PropertyName>" alike), keyed by name, to where it came from. Both share one
   * namespace in the emitted code, so a second registration under the same name - whichever side
   * it comes from - is a collision, not a redefinition.
   */
  typeOrigins: Map<string, { file: string; pointer: string }>;
}

export function parseSchemas(schemasRoot: string): IR {
  const errors: SchemaError[] = [];
  const entries = loadEntries(schemasRoot, errors);

  for (const entry of entries) {
    scanForbidden(entry.relPath, entry.json, "", errors);
  }

  const titleByFile = new Map<string, string>();
  const fileByTitle = new Map<string, string>();
  for (const entry of entries) {
    const title = validateTitleAndId(entry, errors);
    if (title === undefined) continue;
    const existing = fileByTitle.get(title);
    if (existing !== undefined) {
      errors.push({
        file: entry.relPath,
        pointer: "/title",
        message: `duplicate title "${title}", already used by ${existing}`,
      });
      continue;
    }
    titleByFile.set(entry.relPath, title);
    fileByTitle.set(title, entry.relPath);
  }

  const ir: IR = { types: new Map(), rawSchemas: new Map() };
  const context: ParseContext = { titleByFile, errors, ir, typeOrigins: new Map() };

  const unionEntries: FileEntry[] = [];
  for (const entry of entries) {
    if (!titleByFile.has(entry.relPath)) continue;
    if (Array.isArray(entry.json.oneOf)) {
      unionEntries.push(entry);
      continue;
    }
    try {
      parseNonUnion(entry, context);
    } catch (cause) {
      recordParseError(entry.relPath, cause, errors);
    }
  }

  for (const entry of unionEntries) {
    try {
      parseUnion(entry, context);
    } catch (cause) {
      recordParseError(entry.relPath, cause, errors);
    }
  }

  if (errors.length > 0) {
    throw new CodegenValidationError(errors);
  }

  return ir;
}

function recordParseError(file: string, cause: unknown, errors: SchemaError[]): void {
  if (cause instanceof SchemaParseError) {
    errors.push({ file, pointer: cause.pointer, message: cause.message });
    return;
  }
  errors.push({
    file,
    pointer: "",
    message: cause instanceof Error ? cause.message : String(cause),
  });
}

/**
 * Registers a generated type name (a schema title, or an inline enum's synthesized
 * "<ParentTitle><PropertyName>") and throws if that name was already registered by a different
 * title or inline enum - titles and inline-enum names share one namespace in the emitted code,
 * so a silent second registration would make one of the two sources quietly disappear (it would
 * keep whichever was registered first) instead of being a build error.
 */
function registerTypeName(
  context: ParseContext,
  name: string,
  file: string,
  pointer: string,
): void {
  const existing = context.typeOrigins.get(name);
  if (existing !== undefined) {
    throw new SchemaParseError(
      pointer,
      `generated type name "${name}" collides with ${existing.file}#${existing.pointer}; every schema title and inline-enum name ("<ParentTitle><PropertyName>") must be unique`,
    );
  }
  context.typeOrigins.set(name, { file, pointer });
}

/**
 * Rejects an enum's values at the point they're parsed (both a standalone enum file and an
 * inline enum): none may be the reserved fallback-case value "unrecognized"
 * (RESERVED_ENUM_VALUE), and no two may normalize to the same Swift case name
 * (naming.ts's swiftCaseNameFor - for example "foo_bar" and "foo__bar" both become "fooBar").
 */
function validateEnumValueNames(values: string[], pointerPrefix: string): void {
  const seenCaseNames = new Map<string, string>();
  values.forEach((value, index) => {
    if (value === RESERVED_ENUM_VALUE) {
      throw new SchemaParseError(
        `${pointerPrefix}/${index}`,
        `enum value "${RESERVED_ENUM_VALUE}" is reserved for the generated Swift fallback case and cannot be used as a value`,
      );
    }
    const caseName = swiftCaseNameFor(value);
    const existing = seenCaseNames.get(caseName);
    if (existing !== undefined) {
      throw new SchemaParseError(
        `${pointerPrefix}/${index}`,
        `enum values "${existing}" and "${value}" both normalize to the Swift case name "${caseName}"`,
      );
    }
    seenCaseNames.set(caseName, value);
  });
}

function loadEntries(schemasRoot: string, errors: SchemaError[]): FileEntry[] {
  const entries: FileEntry[] = [];
  for (const absPath of listSchemaFiles(schemasRoot)) {
    const relPath = toPosix(relative(schemasRoot, absPath));
    let parsed: JsonValue;
    try {
      parsed = JSON.parse(readFileSync(absPath, "utf8")) as JsonValue;
    } catch (cause) {
      errors.push({
        file: relPath,
        pointer: "",
        message: `invalid JSON: ${(cause as Error).message}`,
      });
      continue;
    }
    if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) {
      errors.push({
        file: relPath,
        pointer: "",
        message: "a schema file's top level must be a JSON object",
      });
      continue;
    }
    entries.push({ relPath, json: parsed });
  }
  return entries;
}

function listSchemaFiles(schemasRoot: string): string[] {
  const results: string[] = [];
  const stack: string[] = [schemasRoot];
  while (stack.length > 0) {
    const dir = stack.pop();
    if (dir === undefined) continue;
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      if (entry.isDirectory()) {
        if (entry.name === "fixtures") continue;
        stack.push(join(dir, entry.name));
        continue;
      }
      if (entry.isFile() && entry.name.endsWith(".schema.json")) {
        results.push(join(dir, entry.name));
      }
    }
  }
  return results.sort();
}

function toPosix(p: string): string {
  return p.split(sep).join("/");
}

function resolveRefPath(fromRelPath: string, refPath: string): string {
  return posix.normalize(posix.join(posix.dirname(fromRelPath), refPath));
}

// --- Pass 1: title / $id -----------------------------------------------------------------

function validateTitleAndId(entry: FileEntry, errors: SchemaError[]): string | undefined {
  const { json, relPath } = entry;
  const title = json.title;
  if (typeof title !== "string" || !isPascalCase(title)) {
    errors.push({
      file: relPath,
      pointer: "/title",
      message: `"title" must be a PascalCase type name, got ${JSON.stringify(title)}`,
    });
    return undefined;
  }
  const expectedFileName = `${title}.schema.json`;
  if (posix.basename(relPath) !== expectedFileName) {
    errors.push({
      file: relPath,
      pointer: "/title",
      message: `title "${title}" must match the filename (expected ${expectedFileName})`,
    });
    return undefined;
  }
  const expectedId = `https://homer.invalid/schemas/${relPath}`;
  const actualId = json.$id;
  if (actualId !== expectedId) {
    errors.push({
      file: relPath,
      pointer: "/$id",
      message: `"$id" must mirror the file path: expected ${JSON.stringify(expectedId)}, got ${JSON.stringify(actualId)}`,
    });
    return undefined;
  }
  return title;
}

// --- Forbidden keywords, anyOf shape, oneOf placement -----------------------------------

function scanForbidden(
  file: string,
  node: JsonValue,
  pointer: string,
  errors: SchemaError[],
): void {
  if (Array.isArray(node)) {
    node.forEach((child, i) => {
      scanForbidden(file, child, `${pointer}/${i}`, errors);
    });
    return;
  }
  if (typeof node !== "object" || node === null) return;

  for (const keyword of FORBIDDEN_KEYWORDS) {
    if (keyword in node) {
      errors.push({
        file,
        pointer: `${pointer}/${keyword}`,
        message: `"${keyword}" is not allowed in the schema subset`,
      });
    }
  }
  if ("anyOf" in node && !isNullableAnyOfShape(node.anyOf)) {
    errors.push({
      file,
      pointer: `${pointer}/anyOf`,
      message: '"anyOf" is only allowed in the nullable form: [ <schema>, { "type": "null" } ]',
    });
  }
  if ("oneOf" in node && pointer !== "") {
    errors.push({
      file,
      pointer: `${pointer}/oneOf`,
      message: '"oneOf" is only allowed at the top level of a discriminated union file',
    });
  }

  for (const [key, value] of Object.entries(node)) {
    scanForbidden(file, value, `${pointer}/${key}`, errors);
  }
}

function isNullableAnyOfShape(anyOf: JsonValue): boolean {
  if (!Array.isArray(anyOf) || anyOf.length !== 2) return false;
  return anyOf.some(isPlainNullSchema) && anyOf.some((m) => !isPlainNullSchema(m));
}

function isPlainNullSchema(value: JsonValue): boolean {
  return (
    typeof value === "object" &&
    value !== null &&
    !Array.isArray(value) &&
    Object.keys(value).length === 1 &&
    value.type === "null"
  );
}

// --- Structural parsing: structs and enums -----------------------------------------------

function requireDescription(obj: JsonObject, pointerPrefix: string): string {
  const description = obj.description;
  if (typeof description !== "string" || description.trim().length === 0) {
    throw new SchemaParseError(`${pointerPrefix}/description`, "a description is required");
  }
  return description;
}

function parseNonUnion(entry: FileEntry, context: ParseContext): void {
  const { json, relPath } = entry;
  const title = context.titleByFile.get(relPath);
  if (title === undefined) return;
  const typeKeyword = json.type;

  if (typeKeyword === "string" && json.properties === undefined && Array.isArray(json.enum)) {
    registerTypeName(context, title, relPath, "/title");
    context.ir.types.set(title, parseEnumFile(entry, title));
    context.ir.rawSchemas.set(title, json);
    return;
  }
  if (typeKeyword === "object") {
    registerTypeName(context, title, relPath, "/title");
    context.ir.types.set(title, parseStructFile(entry, title, context));
    context.ir.rawSchemas.set(title, json);
    return;
  }
  throw new SchemaParseError(
    "",
    'unrecognized schema shape: expected "type": "object" (a struct), "type": "string" with "enum" (an enum), or "oneOf" with "discriminator" (a union)',
  );
}

function parseEnumFile(entry: FileEntry, title: string): EnumType {
  const { json, relPath } = entry;
  const description = requireDescription(json, "");
  const rawValues = json.enum;
  if (!Array.isArray(rawValues) || rawValues.length === 0) {
    throw new SchemaParseError("/enum", '"enum" must be a non-empty array');
  }
  const values = rawValues.map((value, index) => {
    if (typeof value !== "string" || !isLowerSnakeCase(value)) {
      throw new SchemaParseError(
        `/enum/${index}`,
        `enum values must be lower_snake_case strings, got ${JSON.stringify(value)}`,
      );
    }
    return value;
  });
  validateEnumValueNames(values, "/enum");
  return { kind: "enum", name: title, description, values, sourceFile: relPath };
}

/** Unwraps array/map layers to find the type that actually gets encoded as a date or date-time. */
function leafFieldTypeKind(type: FieldType): FieldType["kind"] {
  if (type.kind === "array") return leafFieldTypeKind(type.items.type);
  if (type.kind === "map") return leafFieldTypeKind(type.values.type);
  return type.kind;
}

/** schemas/README.md rule 11: instants end in "At", calendar dates end in "On". */
function validateFieldNameSuffix(field: IRField): void {
  const leafKind = leafFieldTypeKind(field.type);
  if (leafKind === "dateTime" && !field.name.endsWith("At")) {
    throw new SchemaParseError(
      `/properties/${field.name}`,
      `a "date-time" property's name must end in "At", got "${field.name}"`,
    );
  }
  if (leafKind === "date" && !field.name.endsWith("On")) {
    throw new SchemaParseError(
      `/properties/${field.name}`,
      `a "date" property's name must end in "On", got "${field.name}"`,
    );
  }
}

function parseStructFile(entry: FileEntry, title: string, context: ParseContext): StructType {
  const { json, relPath } = entry;
  const description = requireDescription(json, "");

  if (json.additionalProperties !== false) {
    throw new SchemaParseError(
      "/additionalProperties",
      'objects must set "additionalProperties": false',
    );
  }

  const propertiesRaw = json.properties;
  if (typeof propertiesRaw !== "object" || propertiesRaw === null || Array.isArray(propertiesRaw)) {
    throw new SchemaParseError("/properties", '"properties" must be an object');
  }
  const properties = propertiesRaw;
  const propertyKeys = Object.keys(properties);

  const requiredRaw = json.required;
  if (!Array.isArray(requiredRaw)) {
    throw new SchemaParseError("/required", '"required" must be an array');
  }
  const required = requiredRaw.map((value) => String(value));
  const requiredSet = new Set(required);
  const propertyKeySet = new Set(propertyKeys);
  const sameSize = required.length === propertyKeys.length;
  const sameMembers =
    propertyKeys.every((key) => requiredSet.has(key)) &&
    required.every((key) => propertyKeySet.has(key));
  if (!sameSize || !sameMembers) {
    throw new SchemaParseError(
      "/required",
      '"required" must list every property, and only properties, exactly once (optional fields are nullable, not absent)',
    );
  }

  const fields: IRField[] = propertyKeys.map((key) => {
    if (!isCamelCase(key)) {
      throw new SchemaParseError(
        `/properties/${key}`,
        `property names must be camelCase, got "${key}"`,
      );
    }
    const propSchema = properties[key];
    if (typeof propSchema !== "object" || propSchema === null || Array.isArray(propSchema)) {
      throw new SchemaParseError(`/properties/${key}`, "a property schema must be an object");
    }
    const fieldDescription = requireDescription(propSchema, `/properties/${key}`);
    const slot = parseSlot(
      propSchema,
      `/properties/${key}`,
      entry,
      context,
      title,
      key,
      fieldDescription,
    );
    return { ...slot, name: key, description: fieldDescription };
  });

  for (const field of fields) {
    validateFieldNameSuffix(field);
  }

  return { kind: "struct", name: title, description, fields, sourceFile: relPath };
}

/** Parses any schema that fills a type "slot": an object property, an array's items, or a map's values. */
function parseSlot(
  propSchema: JsonObject,
  pointer: string,
  entry: FileEntry,
  context: ParseContext,
  parentTitle: string,
  propertyName: string,
  fieldDescription: string,
): TypeSlot {
  if ("const" in propSchema) {
    const value = propSchema.const;
    if (typeof value !== "string") {
      throw new SchemaParseError(
        pointer,
        '"const" must be a string (used for discriminator fields)',
      );
    }
    return { type: { kind: "const", value }, nullable: false, constraints: {} };
  }

  if ("$ref" in propSchema) {
    const refPath = propSchema.$ref;
    if (typeof refPath !== "string") {
      throw new SchemaParseError(`${pointer}/$ref`, '"$ref" must be a string');
    }
    const resolved = resolveRefPath(entry.relPath, refPath);
    const targetTitle = context.titleByFile.get(resolved);
    if (targetTitle === undefined) {
      throw new SchemaParseError(`${pointer}/$ref`, `$ref target not found: ${refPath}`);
    }
    return {
      type: { kind: "ref", name: targetTitle },
      nullable: false,
      constraints: extractConstraints(propSchema, pointer),
    };
  }

  if ("anyOf" in propSchema) {
    const anyOf = propSchema.anyOf;
    if (!isNullableAnyOfShape(anyOf)) {
      throw new SchemaParseError(
        `${pointer}/anyOf`,
        '"anyOf" is only allowed in the nullable form',
      );
    }
    const members = anyOf as JsonValue[];
    const otherIndex = members.findIndex((m) => !isPlainNullSchema(m));
    const other = members[otherIndex];
    if (typeof other !== "object" || other === null || Array.isArray(other)) {
      throw new SchemaParseError(
        `${pointer}/anyOf/${otherIndex}`,
        "the non-null member of anyOf must be an object schema",
      );
    }
    const inner = parseSlot(
      other,
      `${pointer}/anyOf/${otherIndex}`,
      entry,
      context,
      parentTitle,
      propertyName,
      fieldDescription,
    );
    return { ...inner, nullable: true };
  }

  if ("enum" in propSchema) {
    const rawValues = propSchema.enum;
    if (!Array.isArray(rawValues) || rawValues.length === 0) {
      throw new SchemaParseError(`${pointer}/enum`, '"enum" must be a non-empty array');
    }
    const values = rawValues.map((value, index) => {
      if (typeof value !== "string" || !isLowerSnakeCase(value)) {
        throw new SchemaParseError(
          `${pointer}/enum/${index}`,
          `enum values must be lower_snake_case strings, got ${JSON.stringify(value)}`,
        );
      }
      return value;
    });
    validateEnumValueNames(values, `${pointer}/enum`);
    const name = `${parentTitle}${capitalizeFirst(propertyName)}`;
    registerTypeName(context, name, entry.relPath, `${pointer}/enum`);
    context.ir.types.set(name, {
      kind: "enum",
      name,
      description: fieldDescription,
      values,
      sourceFile: entry.relPath,
    });
    return {
      type: { kind: "ref", name },
      nullable: isNullableType(propSchema.type),
      constraints: {},
    };
  }

  const { base, nullable } = parseTypeKeyword(propSchema.type, pointer);

  if (base === "array") {
    const itemsSchema = propSchema.items;
    if (typeof itemsSchema !== "object" || itemsSchema === null || Array.isArray(itemsSchema)) {
      throw new SchemaParseError(`${pointer}/items`, '"items" must be an object schema');
    }
    const items = parseSlot(
      itemsSchema,
      `${pointer}/items`,
      entry,
      context,
      parentTitle,
      propertyName,
      fieldDescription,
    );
    return {
      type: { kind: "array", items },
      nullable,
      constraints: extractConstraints(propSchema, pointer),
    };
  }

  if (base === "object") {
    const additional = propSchema.additionalProperties;
    if (
      propSchema.properties !== undefined ||
      typeof additional !== "object" ||
      additional === null ||
      Array.isArray(additional)
    ) {
      throw new SchemaParseError(
        pointer,
        'an inline "object" must be a map: no "properties", "additionalProperties": <schema>',
      );
    }
    const values = parseSlot(
      additional,
      `${pointer}/additionalProperties`,
      entry,
      context,
      parentTitle,
      propertyName,
      fieldDescription,
    );
    return {
      type: { kind: "map", values },
      nullable,
      constraints: extractConstraints(propSchema, pointer),
    };
  }

  if (base === "string") {
    const format = propSchema.format;
    if (format === undefined) {
      return {
        type: { kind: "string" },
        nullable,
        constraints: extractConstraints(propSchema, pointer),
      };
    }
    if (typeof format === "string" && format in FORMAT_TYPES) {
      return {
        type: FORMAT_TYPES[format] as FieldType,
        nullable,
        constraints: extractConstraints(propSchema, pointer),
      };
    }
    throw new SchemaParseError(
      `${pointer}/format`,
      `unsupported string format: ${JSON.stringify(format)}`,
    );
  }

  if (base === "integer" || base === "number" || base === "boolean") {
    return { type: { kind: base }, nullable, constraints: extractConstraints(propSchema, pointer) };
  }

  throw new SchemaParseError(pointer, `unsupported "type": ${JSON.stringify(base)}`);
}

function isNullableType(typeField: JsonValue | undefined): boolean {
  return Array.isArray(typeField) && typeField.includes("null");
}

function parseTypeKeyword(
  typeField: JsonValue | undefined,
  pointer: string,
): { base: string; nullable: boolean } {
  if (typeof typeField === "string") {
    return { base: typeField, nullable: false };
  }
  if (Array.isArray(typeField) && typeField.length === 2 && typeField.includes("null")) {
    const base = typeField.find((t) => t !== "null");
    if (typeof base === "string") return { base, nullable: true };
  }
  throw new SchemaParseError(
    pointer,
    `"type" must be a single type, or a two-element array pairing a type with "null"; got ${JSON.stringify(typeField)}`,
  );
}

/**
 * ICU (which Swift's `.regularExpression` string matching uses) and ECMAScript (which Ajv uses)
 * agree on explicit ASCII character classes like `[0-9]` or `[A-Za-z]`, but disagree on what the
 * shorthand classes `\d`, `\D`, `\w`, `\W`, `\s`, `\S` and the word-boundary anchor `\b` match
 * (Unicode-aware in one, ASCII- or non-Unicode-leaning in the other, depending on options) -
 * schemas/README.md rule 10. A `pattern` is rejected outright rather than risk the two languages
 * validating the same event differently.
 */
const FORBIDDEN_PATTERN_ESCAPE = /\\[dDwWsSb]/;

function extractConstraints(obj: JsonObject, pointer: string): Constraints {
  const c: Constraints = {};
  if (typeof obj.minimum === "number") c.minimum = obj.minimum;
  if (typeof obj.maximum === "number") c.maximum = obj.maximum;
  if (typeof obj.exclusiveMinimum === "number") c.exclusiveMinimum = obj.exclusiveMinimum;
  if (typeof obj.exclusiveMaximum === "number") c.exclusiveMaximum = obj.exclusiveMaximum;
  if (typeof obj.minLength === "number") c.minLength = obj.minLength;
  if (typeof obj.maxLength === "number") c.maxLength = obj.maxLength;
  if (typeof obj.pattern === "string") {
    const forbidden = obj.pattern.match(FORBIDDEN_PATTERN_ESCAPE);
    if (forbidden !== null) {
      throw new SchemaParseError(
        `${pointer}/pattern`,
        `"pattern" uses "${forbidden[0]}", which Swift (ICU) and Ajv (ECMAScript) interpret ` +
          `differently; use explicit ASCII character classes instead of \\d, \\D, \\w, \\W, \\s, ` +
          `\\S and \\b (schemas/README.md rule 10)`,
      );
    }
    c.pattern = obj.pattern;
  }
  if (typeof obj.minItems === "number") c.minItems = obj.minItems;
  if (typeof obj.maxItems === "number") c.maxItems = obj.maxItems;
  if (typeof obj.uniqueItems === "boolean") c.uniqueItems = obj.uniqueItems;
  return c;
}

// --- Structural parsing: discriminated unions --------------------------------------------

function parseUnion(entry: FileEntry, context: ParseContext): void {
  const { json, relPath } = entry;
  const title = context.titleByFile.get(relPath);
  if (title === undefined) return;
  const description = requireDescription(json, "");

  const discriminatorRaw = json.discriminator;
  if (
    typeof discriminatorRaw !== "object" ||
    discriminatorRaw === null ||
    Array.isArray(discriminatorRaw)
  ) {
    throw new SchemaParseError("/discriminator", '"discriminator" is required for a union');
  }
  const propertyName = discriminatorRaw.propertyName;
  if (typeof propertyName !== "string") {
    throw new SchemaParseError(
      "/discriminator/propertyName",
      '"discriminator.propertyName" must be a string',
    );
  }

  const oneOf = json.oneOf;
  if (!Array.isArray(oneOf) || oneOf.length === 0) {
    throw new SchemaParseError("/oneOf", '"oneOf" must be a non-empty array');
  }

  const isEventUnion = relPath.startsWith("events/");
  const discriminatorPattern = isEventUnion ? isDottedLowerSnakeCase : isLowerSnakeCase;

  const members: UnionMember[] = oneOf.map((member, index) => {
    const pointer = `/oneOf/${index}`;
    if (
      typeof member !== "object" ||
      member === null ||
      Array.isArray(member) ||
      Object.keys(member).length !== 1 ||
      typeof member.$ref !== "string"
    ) {
      throw new SchemaParseError(
        pointer,
        'a union\'s "oneOf" members must be exactly { "$ref": "..." }',
      );
    }
    const refPath = member.$ref;
    const resolved = resolveRefPath(relPath, refPath);
    const memberTitle = context.titleByFile.get(resolved);
    if (memberTitle === undefined) {
      throw new SchemaParseError(pointer, `$ref target not found: ${refPath}`);
    }
    const memberType = context.ir.types.get(memberTitle);
    if (memberType === undefined || memberType.kind !== "struct") {
      throw new SchemaParseError(pointer, `union member "${memberTitle}" must be an object type`);
    }
    const discriminatorField = memberType.fields.find((f) => f.name === propertyName);
    if (discriminatorField === undefined || discriminatorField.type.kind !== "const") {
      throw new SchemaParseError(
        pointer,
        `union member "${memberTitle}" must declare "${propertyName}": { "const": "<value>" } and list it in required`,
      );
    }
    const discriminatorValue = discriminatorField.type.value;
    if (!discriminatorPattern(discriminatorValue)) {
      throw new SchemaParseError(
        pointer,
        `discriminator value "${discriminatorValue}" must be ${isEventUnion ? 'dotted lower_snake_case (e.g. "move.created")' : "lower_snake_case"}`,
      );
    }
    return { typeName: memberTitle, discriminatorValue };
  });

  const seenValues = new Set<string>();
  for (const member of members) {
    if (seenValues.has(member.discriminatorValue)) {
      throw new SchemaParseError(
        "/oneOf",
        `duplicate discriminator value "${member.discriminatorValue}"`,
      );
    }
    seenValues.add(member.discriminatorValue);
  }

  registerTypeName(context, title, relPath, "/title");
  context.ir.types.set(title, {
    kind: "union",
    name: title,
    description,
    discriminatorProperty: propertyName,
    members,
    sourceFile: relPath,
  });
  context.ir.rawSchemas.set(title, json);
}
