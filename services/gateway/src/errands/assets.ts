/**
 * Finds the files the mover check ships with: the Swytchcode projects, the practice papers and
 * the program itself. They sit beside index.mjs in the bundle (tsdown.config.ts, Dockerfile), and
 * two folders up from here in the sources.
 */
import { existsSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
/** The folder that holds `.swytchcode`, `mail` and `practice`. */
export const ASSETS_DIR = existsSync(join(here, ".swytchcode")) ? here : join(here, "..", "..");

/** The program that npm installed for this machine, without its wrapper, which adds up to a second
 * to every call. Null when there is none. */
export function findProgram(): string | null {
  const shipped = join(ASSETS_DIR, "bin", "swytchcode");
  if (existsSync(shipped)) return shipped;
  const name = `swytchcode-cli-${process.platform}-${process.arch}`;
  try {
    const wrapper = createRequire(import.meta.url).resolve("swytchcode/package.json");
    const program = createRequire(wrapper).resolve(`${name}/package.json`);
    const found = join(dirname(program), "bin", "swytchcode");
    return existsSync(found) ? found : null;
  } catch {
    return null;
  }
}
