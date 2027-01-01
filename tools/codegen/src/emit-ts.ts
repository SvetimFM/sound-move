/**
 * Emits TypeScript for packages/contracts/src/generated/: one interface/type file per named
 * type under types/, a barrel, and a schemas.ts registry of the raw schema documents (what Ajv
 * validates against and what the AI layer hands to models as structured-output schemas).
 *
 * Per-type validator guards (generated/validators.ts) are emitted by emit-ts-validators.ts,
 * which is kept separate because it depends on the hand-written packages/contracts/src/ajv.ts.
 */
import type {
  EnumType,
  FieldType,
  GeneratedFile,
  IR,
  NamedType,
  StructType,
  TypeSlot,
  UnionType,
} from "./ir";

export function emitTypeScript(ir: IR): GeneratedFile[] {
  const sortedTypes = [...ir.types.values()].sort((a, b) => a.name.localeCompare(b.name));
  const files: GeneratedFile[] = sortedTypes.map((type) => ({
    path: `types/${type.name}.ts`,
    contents: emitType(type),
  }));
  files.push({ path: "types/index.ts", contents: emitBarrel(sortedTypes) });
  files.push({ path: "schemas.ts", contents: emitSchemaRegistry(ir) });
  return files;
}

function generatedHeader(sourceFile: string): string {
  return `// GENERATED FILE - do not edit.\n// Source: schemas/${sourceFile}\n`;
}

function jsdoc(description: string, indent = ""): string {
  const safe = description.replace(/\*\//g, "*\\/").replace(/\s+/g, " ").trim();
  return `${indent}/** ${safe} */`;
}

function emitType(type: NamedType): string {
  if (type.kind === "struct") return emitStruct(type);
  if (type.kind === "enum") return emitEnum(type);
  return emitUnion(type);
}

function tsScalar(type: FieldType): string {
  switch (type.kind) {
    case "string":
    case "uuid":
    case "dateTime":
    case "date":
    case "uri":
    case "email":
      return "string";
    case "integer":
    case "number":
      return "number";
    case "boolean":
      return "boolean";
    case "const":
      return JSON.stringify(type.value);
    case "ref":
      return type.name;
    case "array":
      return `(${tsSlotType(type.items)})[]`;
    case "map":
      return `Record<string, ${tsSlotType(type.values)}>`;
  }
}

function tsSlotType(slot: TypeSlot): string {
  const base = tsScalar(slot.type);
  return slot.nullable ? `${base} | null` : base;
}

/** Every other named type referenced by a slot, so the emitting file can import it. */
function collectRefs(slot: TypeSlot, into: Set<string>): void {
  if (slot.type.kind === "ref") into.add(slot.type.name);
  else if (slot.type.kind === "array") collectRefs(slot.type.items, into);
  else if (slot.type.kind === "map") collectRefs(slot.type.values, into);
}

function importLines(refs: Set<string>, selfName: string): string {
  const names = [...refs].filter((name) => name !== selfName).sort((a, b) => a.localeCompare(b));
  if (names.length === 0) return "";
  return `${names.map((name) => `import type { ${name} } from "./${name}";`).join("\n")}\n\n`;
}

function emitStruct(type: StructType): string {
  const refs = new Set<string>();
  for (const field of type.fields) collectRefs(field, refs);

  const fieldLines = type.fields
    .map((field) => `${jsdoc(field.description, "  ")}\n  ${field.name}: ${tsSlotType(field)};`)
    .join("\n");

  return (
    `${generatedHeader(type.sourceFile)}\n` +
    importLines(refs, type.name) +
    `${jsdoc(type.description)}\n` +
    `export interface ${type.name} {\n${fieldLines}\n}\n`
  );
}

function emitEnum(type: EnumType): string {
  const union = type.values.map((v) => JSON.stringify(v)).join(" | ");
  const list = type.values.map((v) => JSON.stringify(v)).join(", ");
  return (
    `${generatedHeader(type.sourceFile)}\n` +
    `${jsdoc(type.description)}\n` +
    `export type ${type.name} = ${union};\n\n` +
    `export const ${type.name}Values = [${list}] as const;\n`
  );
}

function emitUnion(type: UnionType): string {
  const names = type.members.map((m) => m.typeName);
  const sortedForImport = [...names].sort((a, b) => a.localeCompare(b));
  return (
    `${generatedHeader(type.sourceFile)}\n` +
    `${sortedForImport.map((name) => `import type { ${name} } from "./${name}";`).join("\n")}\n\n` +
    `${jsdoc(type.description)}\n` +
    `export type ${type.name} = ${names.join(" | ")};\n`
  );
}

function emitBarrel(sortedTypes: NamedType[]): string {
  const lines = sortedTypes.map((type) => {
    if (type.kind === "enum") {
      return `export type { ${type.name} } from "./${type.name}";\nexport { ${type.name}Values } from "./${type.name}";`;
    }
    return `export type { ${type.name} } from "./${type.name}";`;
  });
  return `// GENERATED FILE - do not edit.\n// Barrel of every type generated from schemas/.\n\n${lines.join("\n")}\n`;
}

function emitSchemaRegistry(ir: IR): string {
  const titles = [...ir.rawSchemas.keys()].sort((a, b) => a.localeCompare(b));
  const entries = titles.map(
    (title) => `  ${JSON.stringify(title)}: ${JSON.stringify(ir.rawSchemas.get(title), null, 2)},`,
  );
  return (
    "// GENERATED FILE - do not edit.\n" +
    "// Every schemas/**/*.schema.json document, verbatim, keyed by title. packages/contracts's\n" +
    "// Ajv setup (src/ajv.ts) adds every entry to one Ajv instance so $ref resolution works across\n" +
    "// files, and the AI layer hands these to model providers as structured-output schemas.\n\n" +
    "export const schemaByTitle: Record<string, unknown> = {\n" +
    `${entries.join("\n")}\n` +
    "};\n"
  );
}
