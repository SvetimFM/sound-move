import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { bilingual } from "./make-bilingual.mjs";
import { words } from "./src/ratewords.mjs";

export const destination = new URL(
  "../ios/Packages/HomerDomain/Sources/HomerDomain/RateWords.swift",
  import.meta.url,
);
export function source() {
  return bilingual({
    name: "RateWords",
    script: "make-rate-words",
    file: "ratewords",
    hosts: [],
    links: {},
    lists: {},
    words,
  });
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url))
  writeFileSync(destination, source());
