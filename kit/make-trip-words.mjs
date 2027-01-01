import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { bilingual } from "./make-bilingual.mjs";
import { words } from "./src/tripwords.mjs";

export const destination = new URL(
  "../ios/Packages/HomerDomain/Sources/HomerDomain/TripWords.swift",
  import.meta.url,
);
export function source() {
  return bilingual({
    name: "TripWords",
    script: "make-trip-words",
    file: "tripwords",
    hosts: [],
    links: {},
    lists: {},
    words,
  });
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url))
  writeFileSync(destination, source());
