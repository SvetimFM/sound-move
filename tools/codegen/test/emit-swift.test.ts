import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { emitSwift } from "../src/emit-swift";
import { parseSchemas } from "../src/parser";

const fixturesRoot = join(dirname(fileURLToPath(import.meta.url)), "fixtures");
const ir = parseSchemas(fixturesRoot);
const files = new Map(emitSwift(ir).map((f) => [f.path, f.contents]));

describe("emitSwift", () => {
  it("emits a struct with uuid handling, refs, arrays and maps", () => {
    expect(files.get("Widget.swift")).toMatchSnapshot();
  });

  it("emits a standalone enum with an unknown fallback", () => {
    expect(files.get("Color.swift")).toMatchSnapshot();
  });

  it('disambiguates a domain value literally named "unknown" from the fallback case', () => {
    expect(files.get("WidgetMood.swift")).toMatchSnapshot();
  });

  it("emits a dotted-discriminator union that decodes the discriminator first", () => {
    expect(files.get("Signal.swift")).toMatchSnapshot();
  });

  it("emits a plain-discriminator union", () => {
    expect(files.get("Shape.swift")).toMatchSnapshot();
  });
});

it("uses one wire spelling for UUIDs inside nullable collections", () => {
  const files = emitSwift({
    types: new Map([
      [
        "Links",
        {
          name: "Links",
          kind: "struct",
          sourceFile: "common/Links.schema.json",
          description: "Collection test.",
          fields: [
            {
              name: "links",
              description: "Optional links per business.",
              nullable: true,
              constraints: {},
              type: {
                kind: "map",
                values: {
                  nullable: true,
                  constraints: {},
                  type: {
                    kind: "array",
                    items: { nullable: true, constraints: {}, type: { kind: "uuid" } },
                  },
                },
              },
            },
          ],
        },
      ],
    ]),
    rawSchemas: new Map(),
  });
  expect(files[0]?.contents).toContain(
    "links?.mapValues { value0 in value0?.map { value1 in value1?.uuidString.lowercased() } }",
  );
});
