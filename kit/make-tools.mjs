import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { bilingual } from "./make-bilingual.mjs";
import { inTheApp } from "./src/app-name.mjs";
import { topics as urgent } from "./src/assistance.mjs";
import {
  concerns,
  danger,
  exitContext,
  exitRisk,
  housing,
  paymentReturn,
  topics,
  truckRisks,
  words,
} from "./src/helptopics.mjs";
import { topics as renters } from "./src/housing.mjs";

export const destination = new URL(
  "../ios/Packages/HomerDomain/Sources/HomerDomain/HelpLibrary.swift",
  import.meta.url,
);
const literal = (s) => {
  if (!/^[a-z0-9 ]+(?:\|[a-z0-9 ]+)*$/.test(s)) throw Error("Use normalized topic words");
  return JSON.stringify(s);
};
function pairedPhrases(rows) {
  if (!rows?.length) return "";
  const text = rows.map((parts) => {
    if (parts.length < 2 || parts.length > 3) throw Error("Use two clues and optional exceptions");
    const [a, b, exceptions] = parts;
    for (const left of a.split("|")) {
      for (const right of b.split("|")) {
        if (` ${left} `.includes(` ${right} `) || ` ${right} `.includes(` ${left} `))
          throw Error(`One phrase can match both clues (${left}, ${right})`);
      }
    }
    return `                (${literal(a)}, ${literal(b)}, ${exceptions ? literal(exceptions) : '""'})`;
  });
  return `\n            paired: [\n${text.join(",\n")}\n            ],`;
}
function fields(entry) {
  const sets = (entry.groups ?? []).map((parts) => {
    if (parts.length !== 2) throw Error("Give each group two independent clues");
    const [a, b] = parts;
    if (a.split(" ").some((word) => b.split(" ").includes(word)))
      throw Error("A word can't match both clues");
    return `                (${literal(a)}, ${literal(b)})`;
  });
  return `HelpTerms(
            terms: ${literal(entry.terms)},
            nearby: ${entry.near ? literal(entry.near) : '""'},
            phrases: ${literal(entry.pairs)},${entry.unless ? `\n            unless: ${literal(entry.unless)},` : ""}${pairedPhrases(entry.paired)}
            groups: ${sets.length ? `[\n${sets.join(",\n")}\n            ]` : "[]"})`;
}
function guideWords() {
  const copy = { ...words };
  const checked = new Set();
  for (const x of topics) {
    if (
      checked.has(x.key) ||
      !/^[a-z]+$/.test(x.key) ||
      !Object.hasOwn(words, x.group) ||
      !["both", "web", "phone", "standalone"].includes(x.scope)
    )
      throw Error("Check the tool and group");
    checked.add(x.key);
    for (const [i, kind] of ["Title", "Hint"].entries()) {
      const key = x.key + kind;
      if (Object.hasOwn(copy, key)) throw Error("Choose a distinct label");
      copy[key] = [x.en[i], x.es[i]];
    }
  }
  if (
    new Set(concerns.map((row) => row.key)).size !== urgent.length ||
    concerns.length !== urgent.length ||
    truckRisks.some((row) => !urgent.includes(row.key) || row.key === "pickup") ||
    concerns.some((row) => !urgent.includes(row.key) || !Object.hasOwn(words, row.key))
  )
    throw Error("Check urgent help links");
  if (
    housing.length !== renters.length ||
    renters.some((row) => !housing.some((item) => item.key === row.key))
  )
    throw Error("Check renter topics");
  const text = bilingual({
    name: "HelpWords",
    script: "make-tools",
    file: "helptopics",
    hosts: [],
    links: {},
    lists: {},
    words: copy,
  });
  return `${text}
public enum HelpTool: String, CaseIterable, Sendable {
${topics.map((row) => `    case ${row.key}`).join("\n")}
}

enum HelpLibrary {
    static let danger: [String] = ${literal(danger)}.split(separator: "|").map { " " + $0 + " " }
    static let exitRisk: [String] = ${literal(exitRisk)}.split(separator: "|").map { " " + $0 + " " }
    static let exitContext: [String] = ${literal(exitContext)}.split(separator: "|").map { $0 + " " }
    static let topics: [HelpTopic] = [
${topics
  .map(
    (
      x,
    ) => `        HelpTopic(tool: .${x.key}, group: .${x.group}, title: .${x.key}Title, hint: .${x.key}Hint,
            englishOnly: ${!!x.english}, usesMove: ${["both", "phone"].includes(x.scope)}, vocabulary: ${fields(x)}),`,
  )
  .join("\n")}
    ]

    static let housing: [(HousingTopic, HelpTerms)] = [
${housing.map((row) => `        (.${row.key}, ${fields(row)}),`).join("\n")}
    ]

    static let paymentReturn = ${fields(paymentReturn)}
    static let truckRisks: [(TruckGuide.Phrase, HelpTerms)] = [
${truckRisks.map((row) => `        (.${row.key}, ${fields(row)}),`).join("\n")}
    ]

    static let concerns: [(TruckGuide.Phrase, HelpTerms)] = [
${concerns.map((row) => `        (.${row.key}, ${fields(row)}),`).join("\n")}
    ]
}
`;
}

/** What the app compiles. */
export const source = () => inTheApp(guideWords(), ["How Homer works", "Cómo funciona Homer"]);

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url))
  writeFileSync(destination, source());
