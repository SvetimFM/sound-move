import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { bilingual } from "./make-bilingual.mjs";
import { links, lists, words } from "./src/nightwords.mjs";

export const destination = new URL(
  "../ios/Packages/HomerDomain/Sources/HomerDomain/OvernightWords.swift",
  import.meta.url,
);
export function source() {
  return bilingual({
    name: "OvernightWords",
    script: "make-overnight",
    file: "nightwords",
    hosts: ["app.leg.wa.gov", "www.fmcsa.dot.gov"],
    links,
    lists,
    words,
  });
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url))
  writeFileSync(destination, source());
