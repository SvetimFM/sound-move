import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { bilingual } from "./make-bilingual.mjs";
import { links, words } from "./src/callwords.mjs";

export const destination = new URL(
  "../ios/Packages/HomerDomain/Sources/HomerDomain/CallWords.swift",
  import.meta.url,
);
export function source() {
  return bilingual({
    name: "CallWords",
    script: "make-call-words",
    file: "callwords",
    hosts: ["www.fmcsa.dot.gov"],
    links,
    lists: {},
    words,
  });
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url))
  writeFileSync(destination, source());
