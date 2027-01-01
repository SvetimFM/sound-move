import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { emitTypeScript } from "../src/emit-ts";
import { emitTypeScriptValidators } from "../src/emit-ts-validators";
import { parseSchemas } from "../src/parser";

const fixturesRoot = join(dirname(fileURLToPath(import.meta.url)), "fixtures");
const ir = parseSchemas(fixturesRoot);
const files = new Map(emitTypeScript(ir).map((f) => [f.path, f.contents]));

describe("emitTypeScript", () => {
  it("emits a struct with scalars, formats, refs, arrays and maps", () => {
    expect(files.get("types/Widget.ts")).toMatchSnapshot();
  });

  it("emits a standalone, reused enum", () => {
    expect(files.get("types/Color.ts")).toMatchSnapshot();
  });

  it("emits an inline enum under its synthesized name", () => {
    expect(files.get("types/WidgetMood.ts")).toMatchSnapshot();
  });

  it("emits a dotted-discriminator union", () => {
    expect(files.get("types/Signal.ts")).toMatchSnapshot();
  });

  it("emits a plain-discriminator union", () => {
    expect(files.get("types/Shape.ts")).toMatchSnapshot();
  });

  it("emits a sorted barrel covering every type", () => {
    expect(files.get("types/index.ts")).toMatchSnapshot();
  });

  it("emits a schema registry keyed by title, excluding inline enums", () => {
    const registry = files.get("schemas.ts");
    expect(registry).toContain('"Widget"');
    expect(registry).not.toContain('"WidgetMood"');
    expect(registry).toMatchSnapshot();
  });
});

describe("emitTypeScriptValidators", () => {
  it("emits one guard and one parser per file-based type, but not for inline enums", () => {
    const file = emitTypeScriptValidators(ir);
    expect(file.path).toBe("validators.ts");
    expect(file.contents).toContain("export function isWidget(");
    expect(file.contents).toContain("export function parseWidget(");
    expect(file.contents).not.toContain("WidgetMood");
    expect(file.contents).toMatchSnapshot();
  });
});
