import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { bilingual } from "./make-bilingual.mjs";
import { contacts, links, lists, words } from "./src/depositwords.mjs";

export const destination = new URL(
  "../ios/Packages/HomerDomain/Sources/HomerDomain/DepositWords.swift",
  import.meta.url,
);

export function source() {
  const copy = bilingual({
    name: "DepositWords",
    script: "make-deposit-words",
    file: "depositwords",
    hosts: ["app.leg.wa.gov", "www.seattle.gov", "kcdrc.org", "www.solid-ground.org"],
    links,
    lists,
    words,
  });
  const lines = Object.entries(contacts).map(([key, [number, prompt]]) => {
    if (
      !Object.hasOwn(links, key) ||
      !Object.hasOwn(words, prompt) ||
      !/^\d{3}-\d{3}-\d{4}$/.test(number)
    )
      throw new Error("Check rental contact");
    return `        case .${key}: ("${number}", .${prompt})`;
  });
  return (
    copy +
    `
extension DepositWords.Phrase {
    public var contact: (phone: String, hint: Self)? {
        switch self {
${lines.join("\n")}
        default: nil
        }
    }
}
`
  );
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url))
  writeFileSync(destination, source());
