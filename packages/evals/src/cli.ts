#!/usr/bin/env node
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { runEvalCommand } from "./run-command";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
// A live comparison takes minutes. Say how far it is, on the side.
runEvalCommand(process.argv.slice(2), root, process.env, (line) => console.error(line))
  .then((path) => console.log(`wrote ${path}`))
  .catch((error: unknown) => {
    console.error(error instanceof Error ? error.message : String(error));
    process.exitCode = 1;
  });
