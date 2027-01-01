import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterEach, describe, expect, it } from "vitest";
import { CodegenValidationError } from "../src/errors";
import { parseSchemas } from "../src/parser";

const fixturesRoot = join(dirname(fileURLToPath(import.meta.url)), "fixtures");

const tempDirs: string[] = [];
afterEach(() => {
  for (const dir of tempDirs.splice(0)) rmSync(dir, { recursive: true, force: true });
});

function makeSchemaDir(files: Record<string, string>): string {
  const dir = mkdtempSync(join(tmpdir(), "homer-codegen-"));
  tempDirs.push(dir);
  for (const [relPath, content] of Object.entries(files)) {
    const fullPath = join(dir, relPath);
    mkdirSync(dirname(fullPath), { recursive: true });
    writeFileSync(fullPath, content, "utf8");
  }
  return dir;
}

function expectViolation(files: Record<string, string>, expectedSubstring: string): void {
  const dir = makeSchemaDir(files);
  try {
    parseSchemas(dir);
    expect.fail("expected parseSchemas to throw CodegenValidationError");
  } catch (error) {
    expect(error).toBeInstanceOf(CodegenValidationError);
    expect((error as CodegenValidationError).message).toContain(expectedSubstring);
  }
}

describe("parseSchemas: happy path", () => {
  const ir = parseSchemas(fixturesRoot);

  it("parses every type in the test-only schema set", () => {
    const names = [...ir.types.keys()].sort();
    expect(names).toEqual([
      "Circle",
      "Color",
      "Constrained",
      "Label",
      "Ping",
      "Pong",
      "Shape",
      "Signal",
      "Square",
      "Widget",
      "WidgetMood",
    ]);
  });

  it("builds a map field type for labelsByKey and labelsByKeyMaybe, with nested nullability", () => {
    const widget = ir.types.get("Widget");
    if (widget?.kind !== "struct") throw new Error("expected Widget to be a struct");
    const byKey = widget.fields.find((f) => f.name === "labelsByKey");
    const byKeyMaybe = widget.fields.find((f) => f.name === "labelsByKeyMaybe");
    expect(byKey?.type).toEqual({
      kind: "map",
      values: { type: { kind: "ref", name: "Label" }, nullable: false, constraints: {} },
    });
    expect(byKeyMaybe?.type).toMatchObject({
      kind: "map",
      values: { nullable: true, type: { kind: "ref", name: "Label" } },
    });
  });

  it("builds an array field type with a nested nullable ref for maybeLabels", () => {
    const widget = ir.types.get("Widget");
    if (widget?.kind !== "struct") throw new Error("expected Widget to be a struct");
    const maybeLabels = widget.fields.find((f) => f.name === "maybeLabels");
    expect(maybeLabels?.nullable).toBe(false);
    expect(maybeLabels?.type).toMatchObject({
      kind: "array",
      items: { nullable: true, type: { kind: "ref", name: "Label" } },
    });
  });

  it("names an inline enum from its parent title and property name", () => {
    const mood = ir.types.get("WidgetMood");
    if (mood?.kind !== "enum") throw new Error("expected WidgetMood to be an enum");
    expect(mood.values).toEqual(["happy", "sad", "unknown"]);
  });

  it("resolves a dotted-discriminator union under events/", () => {
    const signal = ir.types.get("Signal");
    if (signal?.kind !== "union") throw new Error("expected Signal to be a union");
    expect(signal.discriminatorProperty).toBe("type");
    expect(signal.members).toEqual([
      { typeName: "Ping", discriminatorValue: "signal.ping" },
      { typeName: "Pong", discriminatorValue: "signal.pong" },
    ]);
  });

  it("resolves a plain-discriminator union outside events/", () => {
    const shape = ir.types.get("Shape");
    if (shape?.kind !== "union") throw new Error("expected Shape to be a union");
    expect(shape.discriminatorProperty).toBe("kind");
    expect(shape.members).toEqual([
      { typeName: "Circle", discriminatorValue: "circle" },
      { typeName: "Square", discriminatorValue: "square" },
    ]);
  });

  it("captures the raw schema document for every file-based type, but not inline enums", () => {
    expect(ir.rawSchemas.has("Widget")).toBe(true);
    expect(ir.rawSchemas.has("Color")).toBe(true);
    expect(ir.rawSchemas.has("Signal")).toBe(true);
    expect(ir.rawSchemas.has("WidgetMood")).toBe(false);
  });
});

describe("parseSchemas: subset violations", () => {
  it("rejects a missing additionalProperties: false", () => {
    expectViolation(
      {
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          description: "d",
          type: "object",
          properties: { a: { type: "string", description: "d" } },
          required: ["a"],
        }),
      },
      "additionalProperties",
    );
  });

  it("rejects a required list that does not exactly match the properties", () => {
    expectViolation(
      {
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: { a: { type: "string", description: "d" } },
          required: [],
        }),
      },
      "required",
    );
  });

  it("rejects a type with no description", () => {
    expectViolation(
      {
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          type: "object",
          additionalProperties: false,
          properties: { a: { type: "string", description: "d" } },
          required: ["a"],
        }),
      },
      "description",
    );
  });

  it("rejects a property with no description", () => {
    expectViolation(
      {
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: { a: { type: "string" } },
          required: ["a"],
        }),
      },
      "description",
    );
  });

  it("rejects a title that is not PascalCase", () => {
    expectViolation(
      {
        "thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/thing.schema.json",
          title: "thing",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: {},
          required: [],
        }),
      },
      "title",
    );
  });

  it("rejects a title that does not match its filename", () => {
    expectViolation(
      {
        "Other.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Other.schema.json",
          title: "Thing",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: {},
          required: [],
        }),
      },
      "filename",
    );
  });

  it("rejects an $id that does not mirror the file path", () => {
    expectViolation(
      {
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/wrong/Thing.schema.json",
          title: "Thing",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: {},
          required: [],
        }),
      },
      "$id",
    );
  });

  it("rejects a disallowed keyword such as allOf", () => {
    expectViolation(
      {
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: {},
          required: [],
          allOf: [],
        }),
      },
      "allOf",
    );
  });

  it("rejects anyOf that is not the two-member nullable form", () => {
    expectViolation(
      {
        "Other.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Other.schema.json",
          title: "Other",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: {},
          required: [],
        }),
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: {
            a: { description: "d", anyOf: [{ $ref: "./Other.schema.json" }, { type: "string" }] },
          },
          required: ["a"],
        }),
      },
      "anyOf",
    );
  });

  it("rejects oneOf used outside the top level of a union file", () => {
    expectViolation(
      {
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: {
            a: { description: "d", oneOf: [{ type: "string" }] },
          },
          required: ["a"],
        }),
      },
      "oneOf",
    );
  });

  it("rejects a union member that does not declare the discriminator as a const", () => {
    expectViolation(
      {
        "Member.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Member.schema.json",
          title: "Member",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: { kind: { description: "d", type: "string" } },
          required: ["kind"],
        }),
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          description: "d",
          oneOf: [{ $ref: "./Member.schema.json" }],
          discriminator: { propertyName: "kind" },
        }),
      },
      "const",
    );
  });

  it("rejects an unresolvable $ref", () => {
    expectViolation(
      {
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: { a: { description: "d", $ref: "./Missing.schema.json" } },
          required: ["a"],
        }),
      },
      "$ref target not found",
    );
  });

  it("rejects an enum value that is not lower_snake_case", () => {
    expectViolation(
      {
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          description: "d",
          type: "string",
          enum: ["Red", "green"],
        }),
      },
      "lower_snake_case",
    );
  });

  it("rejects a property name that is not camelCase", () => {
    expectViolation(
      {
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: { Foo_bar: { description: "d", type: "string" } },
          required: ["Foo_bar"],
        }),
      },
      "camelCase",
    );
  });

  it('rejects an enum value of the reserved word "unrecognized"', () => {
    expectViolation(
      {
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          description: "d",
          type: "string",
          enum: ["ok", "unrecognized"],
        }),
      },
      "reserved",
    );
  });

  it("rejects two enum values that normalize to the same Swift case name", () => {
    expectViolation(
      {
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          description: "d",
          type: "string",
          enum: ["foo_bar", "foo__bar"],
        }),
      },
      "normalize to the Swift case name",
    );
  });

  it('rejects a date-time property whose name does not end in "At"', () => {
    expectViolation(
      {
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: {
            occurred: { description: "d", type: "string", format: "date-time" },
          },
          required: ["occurred"],
        }),
      },
      'must end in "At"',
    );
  });

  it('rejects a date property whose name does not end in "On"', () => {
    expectViolation(
      {
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: {
            born: { description: "d", type: "string", format: "date" },
          },
          required: ["born"],
        }),
      },
      'must end in "On"',
    );
  });

  it("rejects two inline enums whose synthesized names collide (Foo.barKind and FooBar.kind both become FooBarKind)", () => {
    expectViolation(
      {
        "Foo.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Foo.schema.json",
          title: "Foo",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: {
            barKind: { description: "d", type: "string", enum: ["a", "b"] },
          },
          required: ["barKind"],
        }),
        "FooBar.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/FooBar.schema.json",
          title: "FooBar",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: {
            kind: { description: "d", type: "string", enum: ["c", "d"] },
          },
          required: ["kind"],
        }),
      },
      'generated type name "FooBarKind"',
    );
  });

  it("rejects a top-level title that collides with an already-registered inline-enum name", () => {
    expectViolation(
      {
        "Zeta.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Zeta.schema.json",
          title: "Zeta",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: {
            kind: { description: "d", type: "string", enum: ["a", "b"] },
          },
          required: ["kind"],
        }),
        "ZetaKind.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/ZetaKind.schema.json",
          title: "ZetaKind",
          description: "d",
          type: "string",
          enum: ["x", "y"],
        }),
      },
      'generated type name "ZetaKind"',
    );
  });

  it("rejects a pattern using the \\d shorthand escape", () => {
    expectViolation(
      {
        "Thing.schema.json": JSON.stringify({
          $id: "https://homer.invalid/schemas/Thing.schema.json",
          title: "Thing",
          description: "d",
          type: "object",
          additionalProperties: false,
          properties: { a: { description: "d", type: "string", pattern: "^\\d+$" } },
          required: ["a"],
        }),
      },
      "Swift (ICU) and Ajv (ECMAScript) interpret",
    );
  });

  it("rejects a pattern using the \\w, \\s or \\b shorthand escapes", () => {
    for (const pattern of ["^[\\w]+$", "^a\\sb$", "^\\bword\\b$"]) {
      expectViolation(
        {
          "Thing.schema.json": JSON.stringify({
            $id: "https://homer.invalid/schemas/Thing.schema.json",
            title: "Thing",
            description: "d",
            type: "object",
            additionalProperties: false,
            properties: { a: { description: "d", type: "string", pattern } },
            required: ["a"],
          }),
        },
        "Swift (ICU) and Ajv (ECMAScript) interpret",
      );
    }
  });

  it("accepts a pattern using only explicit ASCII character classes", () => {
    const dir = makeSchemaDir({
      "Thing.schema.json": JSON.stringify({
        $id: "https://homer.invalid/schemas/Thing.schema.json",
        title: "Thing",
        description: "d",
        type: "object",
        additionalProperties: false,
        properties: { a: { description: "d", type: "string", pattern: "^[0-9A-Za-z_]+$" } },
        required: ["a"],
      }),
    });
    const ir = parseSchemas(dir);
    const thing = ir.types.get("Thing");
    if (thing?.kind !== "struct") throw new Error("expected Thing to be a struct");
    const field = thing.fields.find((f) => f.name === "a");
    expect(field?.constraints.pattern).toBe("^[0-9A-Za-z_]+$");
  });

  it("rejects two schema files that declare the same title", () => {
    const body = (id: string) =>
      JSON.stringify({
        $id: id,
        title: "Thing",
        description: "d",
        type: "object",
        additionalProperties: false,
        properties: {},
        required: [],
      });
    expectViolation(
      {
        "Thing.schema.json": body("https://homer.invalid/schemas/Thing.schema.json"),
        "other/Thing.schema.json": body("https://homer.invalid/schemas/other/Thing.schema.json"),
      },
      "duplicate title",
    );
  });
});
