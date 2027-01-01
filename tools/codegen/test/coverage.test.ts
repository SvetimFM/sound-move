import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterEach, describe, expect, it } from "vitest";
import { runCodegenCoverage } from "../src/cli";

const testFixturesDir = join(dirname(fileURLToPath(import.meta.url)), "fixtures");

const tempDirs: string[] = [];
afterEach(() => {
  for (const dir of tempDirs.splice(0)) rmSync(dir, { recursive: true, force: true });
});

function setupRoot(): string {
  const root = mkdtempSync(join(tmpdir(), "homer-codegen-coverage-"));
  tempDirs.push(root);
  cpSync(testFixturesDir, join(root, "tools/codegen/test/fixtures"), { recursive: true });
  return root;
}

const widgetSwiftPath =
  "ios/Packages/HomerContracts/Sources/CodegenCoverage/Generated/Widget.swift";
const widgetFixturePath =
  "ios/Packages/HomerContracts/Tests/CodegenCoverageTests/Fixtures/Widget/widget.json";

describe("runCodegenCoverage", () => {
  it("writes the test-only schema set's Swift into the non-product CodegenCoverage target, importing HomerContracts for CalendarDate/JSONValue", () => {
    const root = setupRoot();
    const result = runCodegenCoverage(root);
    expect(result.typeCount).toBe(11);

    const widgetSwift = readFileSync(join(root, widgetSwiftPath), "utf8");
    expect(widgetSwift).toContain("public struct Widget");
    expect(widgetSwift).toContain("import HomerContracts");

    const widgetFixture = JSON.parse(readFileSync(join(root, widgetFixturePath), "utf8"));
    expect(widgetFixture.id).toBe("11111111-1111-4111-8111-111111111111");
  });

  it("is deterministic: running twice produces byte-identical output", () => {
    const root = setupRoot();
    runCodegenCoverage(root);
    const signalPath = join(
      root,
      "ios/Packages/HomerContracts/Sources/CodegenCoverage/Generated/Signal.swift",
    );
    const first = readFileSync(signalPath, "utf8");

    runCodegenCoverage(root);
    const second = readFileSync(signalPath, "utf8");

    expect(second).toBe(first);
  });

  it("removes a stale generated file left over from a previous run", () => {
    const root = setupRoot();
    const stalePath = join(
      root,
      "ios/Packages/HomerContracts/Sources/CodegenCoverage/Generated/Stale.swift",
    );
    mkdirSync(dirname(stalePath), { recursive: true });
    writeFileSync(stalePath, "// should be removed by the next coverage run\n");

    runCodegenCoverage(root);

    expect(() => readFileSync(stalePath, "utf8")).toThrow();
  });
});
