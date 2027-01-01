import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { bilingual } from "./make-bilingual.mjs";
import { links, lists, words } from "./src/mailwords.mjs";

export const destination = new URL(
  "../ios/Packages/HomerDomain/Sources/HomerDomain/MailWords.swift",
  import.meta.url,
);
export function source() {
  return bilingual({
    name: "MailWords",
    script: "make-mail",
    file: "mailwords",
    hosts: [
      "www.usps.com",
      "faq.usps.com",
      "managemymove.usps.com",
      "www.uspis.gov",
      "www.usa.gov",
      "consumer.ftc.gov",
      "www.sos.wa.gov",
      "dol.wa.gov",
      "kingcounty.gov",
    ],
    links,
    lists,
    words,
  });
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url))
  writeFileSync(destination, source());
