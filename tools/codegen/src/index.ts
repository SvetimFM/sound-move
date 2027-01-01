export { runCodegen, runCodegenCoverage } from "./cli";
export { emitSwift } from "./emit-swift";
export { emitTypeScript } from "./emit-ts";
export { emitTypeScriptValidators } from "./emit-ts-validators";
export type { SchemaError } from "./errors";
export { CodegenValidationError, formatViolations, SchemaParseError } from "./errors";
export { collectFixtureCopies } from "./fixtures";
export { writeGeneratedFiles } from "./io";
export type {
  Constraints,
  EnumType,
  FieldType,
  GeneratedFile,
  IR,
  IRField,
  NamedType,
  StructType,
  TypeSlot,
  UnionMember,
  UnionType,
} from "./ir";
export { parseSchemas } from "./parser";
