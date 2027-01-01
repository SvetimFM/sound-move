/**
 * Emits one Swift file per named type into
 * ios/Packages/HomerContracts/Sources/HomerContracts/Generated/. Every type is `Codable,
 * Hashable, Sendable` with explicit CodingKeys/init(from:)/encode(to:): see schemas/README.md
 * rule 8-9 and docs/briefs/phase-0-workspace.md for the exact Swift shape expected.
 */
import type {
  Constraints,
  EnumType,
  FieldType,
  GeneratedFile,
  IR,
  IRField,
  NamedType,
  StructType,
  TypeSlot,
  UnionType,
} from "./ir";
import { lowercaseFirst, swiftCaseNameFor } from "./naming";

/**
 * Emits Swift for every type in `ir`. `extraImport`, when given, adds `import <extraImport>` to
 * every generated file - used only when emitting the same IR into a *different* Swift module
 * than the one holding the hand-written support types (`CalendarDate`, `JSONValue`): see
 * `runCodegenCoverage` in tools/codegen/src/cli.ts, which emits the codegen's test-only schema
 * set into the CodegenCoverage target and must import HomerContracts to resolve them.
 */
export function emitSwift(ir: IR, extraImport?: string): GeneratedFile[] {
  return [...ir.types.values()]
    .sort((a, b) => a.name.localeCompare(b.name))
    .map((type) => ({ path: `${type.name}.swift`, contents: emitType(type, extraImport) }));
}

function emitType(type: NamedType, extraImport: string | undefined): string {
  if (type.kind === "struct") return emitStruct(type, extraImport);
  if (type.kind === "enum") return emitEnum(type, extraImport);
  return emitUnion(type, extraImport);
}

function generatedHeader(sourceFile: string): string {
  return `// GENERATED FILE - do not edit.\n// Source: schemas/${sourceFile}\n`;
}

function importLines(extraImport: string | undefined): string[] {
  return extraImport === undefined
    ? ["import Foundation"]
    : ["import Foundation", `import ${extraImport}`];
}

function docComment(description: string, indentStr: string): string {
  const safe = description.replace(/\s+/g, " ").trim();
  return `${indentStr}/// ${safe}`;
}

function indent(lines: string[], spaces: number): string[] {
  const pad = " ".repeat(spaces);
  return lines.map((line) => (line.length === 0 ? line : `${pad}${line}`));
}

function swiftScalar(type: FieldType): string {
  switch (type.kind) {
    case "string":
    case "uri":
    case "email":
    case "const":
      return "String";
    case "integer":
      return "Int";
    case "number":
      return "Double";
    case "boolean":
      return "Bool";
    case "uuid":
      return "UUID";
    case "dateTime":
      return "Date";
    case "date":
      return "CalendarDate";
    case "ref":
      return type.name;
    case "array":
      return `[${swiftSlotType(type.items)}]`;
    case "map":
      return `[String: ${swiftSlotType(type.values)}]`;
  }
}

function swiftSlotType(slot: TypeSlot): string {
  const base = swiftScalar(slot.type);
  return slot.nullable ? `${base}?` : base;
}

// --- Struct --------------------------------------------------------------------------------

function decodeLines(field: IRField): string[] {
  if (field.type.kind === "uuid") {
    const debugDescription = `"Invalid UUID string for ${field.name}"`;
    if (field.nullable) {
      return [
        `if let ${field.name}String = try container.decodeIfPresent(String.self, forKey: .${field.name}) {`,
        `    guard let ${field.name}Value = UUID(uuidString: ${field.name}String) else {`,
        `        throw DecodingError.dataCorruptedError(forKey: .${field.name}, in: container, debugDescription: ${debugDescription})`,
        `    }`,
        `    self.${field.name} = ${field.name}Value`,
        `} else {`,
        `    self.${field.name} = nil`,
        `}`,
      ];
    }
    return [
      `let ${field.name}String = try container.decode(String.self, forKey: .${field.name})`,
      `guard let ${field.name}Value = UUID(uuidString: ${field.name}String) else {`,
      `    throw DecodingError.dataCorruptedError(forKey: .${field.name}, in: container, debugDescription: ${debugDescription})`,
      `}`,
      `self.${field.name} = ${field.name}Value`,
    ];
  }
  const base = swiftScalar(field.type);
  const method = field.nullable ? "decodeIfPresent" : "decode";
  return [`self.${field.name} = try container.${method}(${base}.self, forKey: .${field.name})`];
}

// Swift's UUID.encode writes uppercase letters. Keep every UUID leaf in
// the same canonical spelling, even inside nullable lists and maps. Leave
// ordinary strings, map keys and nested Codable structs untouched.
function wireValue(slot: TypeSlot, name: string, depth = 0): string {
  const suffix = slot.nullable ? "?." : ".";
  const t = slot.type;
  if (t.kind === "uuid") return `${name}${suffix}uuidString.lowercased()`;
  if (t.kind !== "array" && t.kind !== "map") return name;
  const child = `value${depth}`;
  const expr = wireValue(t.kind === "map" ? t.values : t.items, child, depth + 1);
  if (expr === child) return name;
  const method = t.kind === "map" ? "mapValues" : "map";
  return `${name}${suffix}${method} { ${child} in ${expr} }`;
}

function encodeLines(field: IRField): string[] {
  // Keep absent Optionals explicitly null as required by the schema.
  return [`try container.encode(${wireValue(field, field.name)}, forKey: .${field.name})`];
}

function emitStruct(type: StructType, extraImport: string | undefined): string {
  const propertyLines = type.fields.flatMap((f) => [
    docComment(f.description, "    "),
    `    public let ${f.name}: ${swiftSlotType(f)}`,
  ]);
  const initParams = type.fields.map((f) => `${f.name}: ${swiftSlotType(f)}`).join(", ");
  const initBody = type.fields.map((f) => `        self.${f.name} = ${f.name}`);
  const codingKeys = type.fields.map((f) => `        case ${f.name}`);
  const decodeBody = type.fields.flatMap((f) => indent(decodeLines(f), 8));
  const encodeBody = type.fields.flatMap((f) => indent(encodeLines(f), 8));
  const validateBody = indent(
    type.fields
      .filter((f) => f.type.kind !== "const")
      .flatMap((f) => emitSlotValidation(f, `self.${f.name}`, swiftStringLiteral(`/${f.name}`), 0)),
    8,
  );

  return `${[
    generatedHeader(type.sourceFile),
    ...importLines(extraImport),
    "",
    docComment(type.description, ""),
    `public struct ${type.name}: Codable, Hashable, Sendable {`,
    ...propertyLines,
    "",
    `    public init(${initParams}) {`,
    ...initBody,
    "    }",
    "",
    "    private enum CodingKeys: String, CodingKey {",
    ...codingKeys,
    "    }",
    "",
    "    public init(from decoder: Decoder) throws {",
    "        let container = try decoder.container(keyedBy: CodingKeys.self)",
    ...decodeBody,
    "    }",
    "",
    "    public func encode(to encoder: Encoder) throws {",
    "        var container = encoder.container(keyedBy: CodingKeys.self)",
    ...encodeBody,
    "    }",
    "",
    "    /// Checks every constraint this type's schema declares (schemas/README.md \"Validation",
    '    /// in each language"). Decoding stays lenient; the app calls this before committing an',
    "    /// event it wrote. Recurses into every nested value, so one call validates the whole tree.",
    "    public func validate() throws {",
    ...validateBody,
    "    }",
    "}",
    "",
  ].join("\n")}`;
}

// --- validate() ------------------------------------------------------------------------------
//
// One recursive function pair (emitSlotValidation / emitNonNullValidation) walks a TypeSlot the
// same way swiftSlotType/decodeLines do, but emits *validation* statements instead of a type or
// decode step: nullability first, then every constraint keyword the slot's schema declared, then
// recursion into whatever the slot's type contains (a $ref's own validate(), each array item,
// each map value). `pointerExpr` is Swift source for a String expression evaluating to this
// value's JSON pointer - a literal at a struct field, or a computed expression once inside a
// loop (schemas/README.md "Validation in each language": strict on write, lenient on read).
//
// `depth` increases by exactly one each time a slot's own value is unwrapped one level further
// (an Optional's `if let`, one array's items, one map's values), and every local variable this
// emits is named from that depth, so two slots at the same depth - which are always in disjoint
// `{ }` scopes, one per field or one per loop iteration - can never collide, and a slot nested
// several levels deep never shadows an ancestor's binding.

function swiftStringLiteral(value: string): string {
  return JSON.stringify(value);
}

function emitSlotValidation(
  slot: TypeSlot,
  valueExpr: string,
  pointerExpr: string,
  depth: number,
): string[] {
  const name = `v${depth}`;
  const body = emitNonNullValidation(slot.type, slot.constraints, name, pointerExpr, depth);
  if (body.length === 0) return [];
  if (slot.nullable) {
    return [`if let ${name} = ${valueExpr} {`, ...indent(body, 4), `}`];
  }
  // Scoped in a `do { }` (not a bare `{ }`, which Swift would parse as a closure literal) purely
  // to give `name` its own block scope; nothing inside requires `catch` here - a `throw` just
  // propagates to this generated method's own `throws`, and a nested ref's do/catch (below)
  // handles its own rethrow.
  return [`do {`, `    let ${name} = ${valueExpr}`, ...indent(body, 4), `}`];
}

function emitNonNullValidation(
  type: FieldType,
  constraints: Constraints,
  name: string,
  pointerExpr: string,
  depth: number,
): string[] {
  switch (type.kind) {
    case "string":
      return emitStringConstraints(name, constraints, pointerExpr);
    case "integer":
    case "number":
      return emitNumericConstraints(name, constraints, pointerExpr);
    case "array": {
      const arrayLines = emitArrayConstraints(name, constraints, pointerExpr);
      const itemDepth = depth + 1;
      const indexName = `i${itemDepth}`;
      const itemName = `e${itemDepth}`;
      const itemPointerExpr = `${pointerExpr} + "/\\(${indexName})"`;
      const itemLines = emitSlotValidation(type.items, itemName, itemPointerExpr, itemDepth);
      if (itemLines.length === 0) return arrayLines;
      return [
        ...arrayLines,
        `for (${indexName}, ${itemName}) in ${name}.enumerated() {`,
        ...indent(itemLines, 4),
        `}`,
      ];
    }
    case "map": {
      const valueDepth = depth + 1;
      const keyName = `k${valueDepth}`;
      const valueName = `e${valueDepth}`;
      const valuePointerExpr = `${pointerExpr} + "/" + ${keyName}`;
      const valueLines = emitSlotValidation(type.values, valueName, valuePointerExpr, valueDepth);
      if (valueLines.length === 0) return [];
      return [
        `for ${keyName} in ${name}.keys.sorted() {`,
        `    let ${valueName} = ${name}[${keyName}]!`,
        ...indent(valueLines, 4),
        `}`,
      ];
    }
    case "ref":
      // Unconditional and identical whether the ref is a struct, an enum or a union: every
      // generated type has a `validate()` (a struct checks its own fields; an enum or a union
      // rejects `.unrecognized` - see emitEnum/emitUnion below), so recursing is always
      // meaningful and never depends on knowing the target's shape at this call site.
      return [
        `do {`,
        `    try ${name}.validate()`,
        `} catch let error as ValidationError {`,
        `    throw error.prefixed(with: ${pointerExpr})`,
        `}`,
      ];
    default:
      // uuid, dateTime, date, uri, email, const, boolean: schemas/README.md's allowed validation
      // keywords never apply to these (format is a decode-time, not validate() concern, and a
      // discriminator's `const` is always correct by construction).
      return [];
  }
}

function emitStringConstraints(name: string, c: Constraints, pointerExpr: string): string[] {
  const lines: string[] = [];
  if (c.minLength !== undefined) {
    lines.push(
      `if ${name}.count < ${c.minLength} {`,
      `    throw ValidationError(pointer: ${pointerExpr}, keyword: "minLength", message: "expected at least ${c.minLength} character(s), got \\(${name}.count)")`,
      `}`,
    );
  }
  if (c.maxLength !== undefined) {
    lines.push(
      `if ${name}.count > ${c.maxLength} {`,
      `    throw ValidationError(pointer: ${pointerExpr}, keyword: "maxLength", message: "expected at most ${c.maxLength} character(s), got \\(${name}.count)")`,
      `}`,
    );
  }
  if (c.pattern !== undefined) {
    lines.push(
      `if ${name}.range(of: ${swiftStringLiteral(c.pattern)}, options: .regularExpression) == nil {`,
      `    throw ValidationError(pointer: ${pointerExpr}, keyword: "pattern", message: "does not match pattern " + ${swiftStringLiteral(c.pattern)})`,
      `}`,
    );
  }
  return lines;
}

function emitNumericConstraints(name: string, c: Constraints, pointerExpr: string): string[] {
  const lines: string[] = [];
  if (c.minimum !== undefined) {
    lines.push(
      `if ${name} < ${c.minimum} {`,
      `    throw ValidationError(pointer: ${pointerExpr}, keyword: "minimum", message: "must be >= ${c.minimum}, got \\(${name})")`,
      `}`,
    );
  }
  if (c.maximum !== undefined) {
    lines.push(
      `if ${name} > ${c.maximum} {`,
      `    throw ValidationError(pointer: ${pointerExpr}, keyword: "maximum", message: "must be <= ${c.maximum}, got \\(${name})")`,
      `}`,
    );
  }
  if (c.exclusiveMinimum !== undefined) {
    lines.push(
      `if ${name} <= ${c.exclusiveMinimum} {`,
      `    throw ValidationError(pointer: ${pointerExpr}, keyword: "exclusiveMinimum", message: "must be > ${c.exclusiveMinimum}, got \\(${name})")`,
      `}`,
    );
  }
  if (c.exclusiveMaximum !== undefined) {
    lines.push(
      `if ${name} >= ${c.exclusiveMaximum} {`,
      `    throw ValidationError(pointer: ${pointerExpr}, keyword: "exclusiveMaximum", message: "must be < ${c.exclusiveMaximum}, got \\(${name})")`,
      `}`,
    );
  }
  return lines;
}

function emitArrayConstraints(name: string, c: Constraints, pointerExpr: string): string[] {
  const lines: string[] = [];
  if (c.minItems !== undefined) {
    lines.push(
      `if ${name}.count < ${c.minItems} {`,
      `    throw ValidationError(pointer: ${pointerExpr}, keyword: "minItems", message: "expected at least ${c.minItems} item(s), got \\(${name}.count)")`,
      `}`,
    );
  }
  if (c.maxItems !== undefined) {
    lines.push(
      `if ${name}.count > ${c.maxItems} {`,
      `    throw ValidationError(pointer: ${pointerExpr}, keyword: "maxItems", message: "expected at most ${c.maxItems} item(s), got \\(${name}.count)")`,
      `}`,
    );
  }
  if (c.uniqueItems === true) {
    lines.push(
      `if Set(${name}).count != ${name}.count {`,
      `    throw ValidationError(pointer: ${pointerExpr}, keyword: "uniqueItems", message: "items must be unique")`,
      `}`,
    );
  }
  return lines;
}

// --- Enum ------------------------------------------------------------------------------------

/**
 * "unrecognized" is reserved for the fallback case every generated enum carries (so decoding an
 * unrecognized value never throws); the parser rejects a schema that declares it as a value, or
 * where two values normalize to the same Swift case name (tools/codegen/src/parser.ts). So every
 * value here already maps to a distinct, non-reserved case name - a legitimate domain value
 * spelled "unknown" (for example DateWindow.flexibility) is unaffected and becomes `case unknown`.
 */
function resolveEnumCaseNames(values: string[]): Map<string, string> {
  const names = new Map<string, string>();
  for (const value of values) {
    names.set(value, swiftCaseNameFor(value));
  }
  return names;
}

function emitEnum(type: EnumType, extraImport: string | undefined): string {
  const caseNames = resolveEnumCaseNames(type.values);
  const caseLines = type.values.map((v) => `    case ${caseNames.get(v)}`);
  const allKnownList = type.values.map((v) => `.${caseNames.get(v)}`).join(", ");
  const rawValueCases = type.values.map(
    (v) => `        case .${caseNames.get(v)}: return ${JSON.stringify(v)}`,
  );
  const initCases = type.values.map(
    (v) => `        case ${JSON.stringify(v)}: self = .${caseNames.get(v)}`,
  );

  return `${[
    generatedHeader(type.sourceFile),
    ...importLines(extraImport),
    "",
    docComment(type.description, ""),
    `public enum ${type.name}: Codable, Hashable, Sendable {`,
    ...caseLines,
    "    case unrecognized(String)",
    "",
    `    public static let allKnown: [${type.name}] = [${allKnownList}]`,
    "",
    "    public var rawValue: String {",
    "        switch self {",
    ...rawValueCases,
    "        case .unrecognized(let value): return value",
    "        }",
    "    }",
    "",
    "    public init(rawValue: String) {",
    "        switch rawValue {",
    ...initCases,
    "        default: self = .unrecognized(rawValue)",
    "        }",
    "    }",
    "",
    "    public init(from decoder: Decoder) throws {",
    "        let container = try decoder.singleValueContainer()",
    "        let raw = try container.decode(String.self)",
    `        self = ${type.name}(rawValue: raw)`,
    "    }",
    "",
    "    public func encode(to encoder: Encoder) throws {",
    "        var container = encoder.singleValueContainer()",
    "        try container.encode(rawValue)",
    "    }",
    "",
    "    /// An unrecognized value is always invalid to write, even though decoding it succeeds",
    '    /// (schemas/README.md "Validation in each language"): a case this app version does not',
    "    /// know cannot have been a value it chose deliberately.",
    "    public func validate() throws {",
    "        if case .unrecognized(let raw) = self {",
    `            throw ValidationError(pointer: "", keyword: "enum", message: "unrecognized value \\(raw)")`,
    "        }",
    "    }",
    "}",
    "",
  ].join("\n")}`;
}

// --- Discriminated union -----------------------------------------------------------------

function emitUnion(type: UnionType, extraImport: string | undefined): string {
  const members = type.members.map((m) => ({ member: m, caseName: lowercaseFirst(m.typeName) }));
  const caseLines = members.map(
    ({ member, caseName }) => `    case ${caseName}(${member.typeName})`,
  );
  const decodeCases = members.flatMap(({ member, caseName }) => [
    `        case ${JSON.stringify(member.discriminatorValue)}:`,
    `            self = .${caseName}(try ${member.typeName}(from: decoder))`,
  ]);
  const encodeCases = members.map(
    ({ caseName }) => `        case .${caseName}(let value): try value.encode(to: encoder)`,
  );
  const validateCases = members.map(
    ({ caseName }) => `        case .${caseName}(let value): try value.validate()`,
  );

  return `${[
    generatedHeader(type.sourceFile),
    ...importLines(extraImport),
    "",
    docComment(type.description, ""),
    `public enum ${type.name}: Codable, Hashable, Sendable {`,
    ...caseLines,
    "    case unrecognized(type: String, raw: JSONValue)",
    "",
    "    private enum DiscriminatorKey: String, CodingKey {",
    `        case ${type.discriminatorProperty}`,
    "    }",
    "",
    "    public init(from decoder: Decoder) throws {",
    "        let container = try decoder.container(keyedBy: DiscriminatorKey.self)",
    `        let discriminatorValue = try container.decode(String.self, forKey: .${type.discriminatorProperty})`,
    "        switch discriminatorValue {",
    ...decodeCases,
    "        default:",
    "            let raw = try JSONValue(from: decoder)",
    "            self = .unrecognized(type: discriminatorValue, raw: raw)",
    "        }",
    "    }",
    "",
    "    public func encode(to encoder: Encoder) throws {",
    "        switch self {",
    ...encodeCases,
    "        case .unrecognized(_, let raw): try raw.encode(to: encoder)",
    "        }",
    "    }",
    "",
    "    /// Recurses into the active member's own `validate()`, without prefixing its pointer:",
    "    /// a member's fields sit at the same JSON level as the union itself (there is no",
    "    /// wrapper key for the case name). An unrecognized member is always invalid to write,",
    '    /// even though decoding it succeeds (schemas/README.md "Validation in each language").',
    "    public func validate() throws {",
    "        switch self {",
    ...validateCases,
    "        case .unrecognized(let type, _):",
    `            throw ValidationError(pointer: "", keyword: "discriminator", message: "unrecognized discriminator value \\(type)")`,
    "        }",
    "    }",
    "}",
    "",
  ].join("\n")}`;
}
