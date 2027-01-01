import { existsSync, mkdirSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join, relative, sep } from "node:path";
import type { GeneratedFile } from "./ir";

/**
 * Writes every generated file under `outDir`, then removes anything left over in `outDir` from
 * a previous run that no longer gets generated (for example a type that was renamed or
 * removed). Never touches a file outside `outDir`.
 */
export function writeGeneratedFiles(outDir: string, files: GeneratedFile[]): void {
  const expected = new Set(files.map((f) => f.path));
  for (const file of files) {
    const fullPath = join(outDir, file.path);
    mkdirSync(dirname(fullPath), { recursive: true });
    writeFileSync(fullPath, file.contents, "utf8");
  }
  removeStaleFiles(outDir, outDir, expected);
}

function removeStaleFiles(root: string, dir: string, expected: Set<string>): void {
  if (!existsSync(dir)) return;
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const fullPath = join(dir, entry.name);
    if (entry.isDirectory()) {
      removeStaleFiles(root, fullPath, expected);
      continue;
    }
    const relPath = relative(root, fullPath).split(sep).join("/");
    if (!expected.has(relPath)) {
      rmSync(fullPath);
    }
  }
}
