import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { bilingual } from "./make-bilingual.mjs";
import { links, words } from "./src/pickupwords.mjs";

export const destination = new URL(
  "../ios/Packages/HomerDomain/Sources/HomerDomain/PickupWords.swift",
  import.meta.url,
);
export function source() {
  for (const pair of Object.values(words)) {
    const count = pair.map((prompt) => prompt.split("{n}").length - 1);
    if (count[0] !== count[1] || count[0] > 1) throw Error("Check the minute placeholders");
  }
  return bilingual({
    name: "PickupWords",
    file: "pickupwords",
    script: "make-pickup",
    words,
    links,
    hosts: ["www.utc.wa.gov", "www.fmcsa.dot.gov", "www.seattle.gov"],
    lists: { references: Object.keys(links) },
  });
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url))
  writeFileSync(destination, source());
