import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { choices, cityLinks, phone, rules, sites, words } from "./src/services.mjs";

export const destination = new URL(
  "../ios/Packages/HomerDomain/Sources/HomerDomain/UtilityReview.swift",
  import.meta.url,
);
function literal(s) {
  if (!s || /[\\\p{Cc}\p{Cf}]/u.test(s)) throw new Error("Plain text only");
  return JSON.stringify(s);
}
const cap = (k) => k[0].toUpperCase() + k.slice(1);
const sectionNames = ["ask", "power", "water", "links"];
const condition = ([key, val]) => {
  const options = key === "home" ? ["old", "new"] : choices[key];
  if (!options.includes(val) || !Object.hasOwn(words, val)) throw new Error("Unknown option");
  return `${key} == .${val}`;
};

export function source() {
  for (const [k, s] of Object.entries(sites)) {
    const u = new URL(s);
    if (
      !words[k] ||
      u.protocol !== "https:" ||
      u.password ||
      u.username ||
      u.search ||
      u.hash ||
      !["seattle.gov", "www.seattle.gov", "myutilities.seattle.gov"].includes(u.host)
    )
      throw new Error("Public Seattle sources only");
  }
  for (const [, section, k] of rules) {
    if (!sectionNames.includes(section) || !words[k] || (section === "links" && !sites[k]))
      throw new Error("Missing text or link");
  }
  for (const id of cityLinks) if (!sites[id]) throw new Error(id);
  const entries = Object.entries(words);
  return `// Generated from kit/src/services.mjs by node kit/make-services.mjs.
// The answers live only in this sheet. Only a separately reviewed day can be kept.
import Foundation

public struct UtilityWords: Sendable {
    public enum Phrase: String, CaseIterable, Sendable {
${entries.map(([k]) => `        case ${k}`).join("\n")}
    }
    public let spanish: Bool
    public static let phone = ${literal(phone)}
    public init(spanish: Bool = false) { self.spanish = spanish }
    public subscript(_ key: Phrase) -> String {
        switch key {
${entries.map(([k, [en, es]]) => `        case .${k}: spanish ? ${literal(es)} : ${literal(en)}`).join("\n")}
        }
    }
    public static func link(_ key: Phrase) -> URL? {
        switch key {
${Object.entries(sites)
  .map(([k, v]) => `        case .${k}: URL(string: ${literal(v)})`)
  .join("\n")}
        default: nil
        }
    }
}

public struct UtilityReview: Sendable, Hashable {
    public typealias Word = UtilityWords.Phrase
${Object.entries(choices)
  .map(
    ([key, ls]) => `    public enum ${cap(key)}: String, CaseIterable, Sendable {
        case ${ls.join(", ")}
        public var phrase: Word { Word(rawValue: rawValue)! }
    }
    public var ${key}: ${cap(key)} = .unsure`,
  )
  .join("\n")}
    public let home: UtilityHome
    public init(_ home: UtilityHome = .old) { self.home = home }
    public struct Steps: Sendable, Equatable {
${sectionNames.map((k) => `        public fileprivate(set) var ${k}: [Word] = []`).join("\n")}
    }
    public var steps: Steps {
        var result = Steps()
${rules.map(([ifData, section, k]) => `        if ${Object.entries(ifData).map(condition).join(", ")} { result.${section}.append(.${k}) }`).join("\n")}
        if !result.links.isEmpty { result.links += [${cityLinks.map((k) => `.${k}`).join(", ")}] }
        return result
    }
}
`;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url))
  writeFileSync(destination, source());
