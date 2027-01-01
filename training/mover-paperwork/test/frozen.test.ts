import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { FILES, testProblem } from "../src/files";

describe("the frozen test", () => {
  it("is the file that was frozen", () => {
    expect(testProblem()).toBeNull();
  });
  it("is refused when a single letter changed, or when it's gone", () => {
    const changed = join(mkdtempSync(join(tmpdir(), "frozen-")), "test.jsonl");
    writeFileSync(changed, readFileSync(FILES.test, "utf8").replace("e", "a"));
    expect(testProblem(changed)).toMatch(/isn't the file that was frozen/);
    expect(testProblem(`${changed}.gone`)).toMatch(/no frozen test/);
  });
});
