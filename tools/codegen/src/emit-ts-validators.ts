/**
 * Emits packages/contracts/src/generated/validators.ts: one type guard and one parser per
 * schema title, built on the hand-written Ajv instance in packages/contracts/src/ajv.ts.
 * Kept separate from emit-ts.ts only because it depends on that hand-written module.
 */
import type { GeneratedFile, IR } from "./ir";

export function emitTypeScriptValidators(ir: IR): GeneratedFile {
  const titles = [...ir.rawSchemas.keys()].sort((a, b) => a.localeCompare(b));
  const typeImports = titles
    .map((title) => `import type { ${title} } from "./types/${title}";`)
    .join("\n");

  const body = titles
    .map((title) =>
      [
        `export function is${title}(value: unknown): value is ${title} {`,
        `  return validate<${title}>(${JSON.stringify(title)}, value).valid;`,
        `}`,
        ``,
        `export function parse${title}(value: unknown): ${title} {`,
        `  const result = validate<${title}>(${JSON.stringify(title)}, value);`,
        `  if (!result.valid) {`,
        `    throw new SchemaValidationError(${JSON.stringify(title)}, result.errors);`,
        `  }`,
        `  return result.data;`,
        `}`,
      ].join("\n"),
    )
    .join("\n\n");

  return {
    path: "validators.ts",
    contents:
      "// GENERATED FILE - do not edit.\n" +
      "// One type guard and one parser per schema title, built on ../ajv.ts.\n\n" +
      `import { SchemaValidationError, validate } from "../ajv";\n${typeImports}\n\n${body}\n`,
  };
}
