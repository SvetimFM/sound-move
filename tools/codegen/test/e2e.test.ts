import {
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterEach, describe, expect, it } from "vitest";
import { runCodegen } from "../src/cli";

const testFixturesDir = join(dirname(fileURLToPath(import.meta.url)), "fixtures");

const validWidget = {
  id: "11111111-1111-4111-8111-111111111111",
  nickname: null,
  count: 3,
  weight: null,
  isActive: true,
  createdAt: "2026-01-01T00:00:00Z",
  bornOn: null,
  homepage: "https://example.com",
  contactEmail: null,
  color: "red",
  mood: "happy",
  primaryLabel: { text: "hi" },
  secondaryLabel: null,
  labels: [{ text: "a" }],
  maybeLabels: [null, { text: "b" }],
  labelsByKey: { x: { text: "y" } },
  labelsByKeyMaybe: { x: null },
};

const tempDirs: string[] = [];
afterEach(() => {
  for (const dir of tempDirs.splice(0)) rmSync(dir, { recursive: true, force: true });
});

function setupRoot(): string {
  const root = mkdtempSync(join(tmpdir(), "homer-codegen-e2e-"));
  tempDirs.push(root);
  cpSync(testFixturesDir, join(root, "schemas"), { recursive: true });
  mkdirSync(join(root, "schemas/fixtures/Widget"), { recursive: true });
  writeFileSync(
    join(root, "schemas/fixtures/Widget/valid.json"),
    JSON.stringify(validWidget, null, 2),
  );
  return root;
}

const tsWidgetPath = "packages/contracts/src/generated/types/Widget.ts";
const tsSchemasPath = "packages/contracts/src/generated/schemas.ts";
const swiftWidgetPath = "ios/Packages/HomerContracts/Sources/HomerContracts/Generated/Widget.swift";
const fixtureCopyPath =
  "ios/Packages/HomerContracts/Tests/HomerContractsTests/Fixtures/Widget/valid.json";

describe("runCodegen end-to-end", () => {
  it("writes TypeScript, Swift and synced fixtures into a fresh directory tree", () => {
    const root = setupRoot();
    const result = runCodegen(root);
    expect(result.typeCount).toBe(11);

    expect(readFileSync(join(root, tsWidgetPath), "utf8")).toContain("export interface Widget");
    expect(readFileSync(join(root, swiftWidgetPath), "utf8")).toContain("public struct Widget");
    expect(JSON.parse(readFileSync(join(root, fixtureCopyPath), "utf8"))).toEqual(validWidget);
  });

  it("is deterministic: running twice produces byte-identical output", () => {
    const root = setupRoot();
    runCodegen(root);
    const first = {
      ts: readFileSync(join(root, tsWidgetPath), "utf8"),
      schemas: readFileSync(join(root, tsSchemasPath), "utf8"),
      swift: readFileSync(join(root, swiftWidgetPath), "utf8"),
    };

    runCodegen(root);
    const second = {
      ts: readFileSync(join(root, tsWidgetPath), "utf8"),
      schemas: readFileSync(join(root, tsSchemasPath), "utf8"),
      swift: readFileSync(join(root, swiftWidgetPath), "utf8"),
    };

    expect(second).toEqual(first);
  });

  it("removes a stale generated file left over from a previous run", () => {
    const root = setupRoot();
    const stalePath = join(root, "packages/contracts/src/generated/types/Stale.ts");
    mkdirSync(dirname(stalePath), { recursive: true });
    writeFileSync(stalePath, "// should be removed by the next codegen run\n");

    runCodegen(root);

    expect(existsSync(stalePath)).toBe(false);
  });
});
