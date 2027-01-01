import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import type { GeneratedFile } from "./ir";

/**
 * Copies every valid fixture (schemas/fixtures/<Type>/*.json) so the Swift test target can
 * decode them without Node (fixture sync, schemas/README.md Workflow step 2). `invalid/`
 * subdirectories are skipped on purpose: they exist to prove Ajv rejects them, which has no
 * Swift equivalent.
 */
export function collectFixtureCopies(fixturesRoot: string): GeneratedFile[] {
  const files: GeneratedFile[] = [];
  for (const typeDir of readdirSync(fixturesRoot, { withFileTypes: true })) {
    if (!typeDir.isDirectory()) continue;
    const typePath = join(fixturesRoot, typeDir.name);
    for (const entry of readdirSync(typePath, { withFileTypes: true })) {
      if (!entry.isFile() || !entry.name.endsWith(".json")) continue;
      const contents = readFileSync(join(typePath, entry.name), "utf8");
      files.push({ path: `${typeDir.name}/${entry.name}`, contents });
    }
  }
  return files.sort((a, b) => a.path.localeCompare(b.path));
}
