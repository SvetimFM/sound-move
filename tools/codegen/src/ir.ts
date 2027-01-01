/**
 * Language-neutral intermediate representation for schemas/**\/*.schema.json.
 *
 * The parser (parser.ts) turns raw JSON Schema files into these types. The TS and Swift
 * emitters only ever look at this IR, never at raw JSON Schema, so adding a third language
 * later only means adding a third emitter.
 */

/** A type that can be used wherever a field, array item, or map value needs one. */
export type FieldType =
  | { kind: "string" }
  | { kind: "integer" }
  | { kind: "number" }
  | { kind: "boolean" }
  | { kind: "uuid" }
  | { kind: "dateTime" }
  | { kind: "date" }
  | { kind: "uri" }
  | { kind: "email" }
  /** A literal string value, used for discriminated-union discriminator fields. */
  | { kind: "const"; value: string }
  /** A reference to another named type (struct, enum or union) declared elsewhere in the IR. */
  | { kind: "ref"; name: string }
  | { kind: "array"; items: TypeSlot }
  /** `additionalProperties` maps: Record<string, T> / [String: T]. */
  | { kind: "map"; values: TypeSlot };

/** Numeric/string/array constraints carried alongside a type, independent of nullability. */
export interface Constraints {
  minimum?: number;
  maximum?: number;
  exclusiveMinimum?: number;
  exclusiveMaximum?: number;
  minLength?: number;
  maxLength?: number;
  pattern?: string;
  minItems?: number;
  maxItems?: number;
  uniqueItems?: boolean;
}

/** A type plus whether that slot accepts `null`, usable for fields, array items and map values. */
export interface TypeSlot {
  type: FieldType;
  nullable: boolean;
  constraints: Constraints;
}

export interface IRField extends TypeSlot {
  name: string;
  description: string;
}

export interface StructType {
  kind: "struct";
  name: string;
  description: string;
  /** In schema-authoring order; this is what both emitters use for field order. */
  fields: IRField[];
  sourceFile: string;
}

export interface EnumType {
  kind: "enum";
  name: string;
  description: string;
  /** lower_snake_case values, in schema-authoring order. */
  values: string[];
  sourceFile: string;
}

export interface UnionMember {
  /** The member's own struct name, e.g. "HomeAdded". */
  typeName: string;
  /** The discriminator's const value for this member, e.g. "home.added". */
  discriminatorValue: string;
}

export interface UnionType {
  kind: "union";
  name: string;
  description: string;
  discriminatorProperty: string;
  members: UnionMember[];
  sourceFile: string;
}

export type NamedType = StructType | EnumType | UnionType;

/** One emitted file, with its path relative to the emitter's output root. */
export interface GeneratedFile {
  path: string;
  contents: string;
}

/** The full result of parsing schemas/: every named type, keyed by title, plus any map types. */
export interface IR {
  /** Keyed by type name (title), insertion order is not meaningful; sort before emitting. */
  types: Map<string, NamedType>;
  /**
   * The original parsed JSON Schema document for every type on disk, keyed by title. Inline
   * enums have no entry here (they have no schema file of their own). This is what the TS
   * emitter embeds verbatim as `schemaByTitle`, so Ajv and model providers see exactly the
   * schema that was authored, not a reconstruction.
   */
  rawSchemas: Map<string, unknown>;
}
