import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { bilingual } from "./make-bilingual.mjs";
import { links, moments, outcome, start, timing, topics, words } from "./src/repricing.mjs";

export const destination = new URL(
  "../ios/Packages/HomerDomain/Sources/HomerDomain/PriceChangeWords.swift",
  import.meta.url,
);

function tag(key) {
  if (!Object.hasOwn(words, key) || !/^[a-z][a-zA-Z]+$/.test(key))
    throw new Error(`Unknown price prompt ${key}`);
  return `.${key}`;
}
function tags(keys) {
  if (new Set(keys).size !== keys.length) throw new Error("Duplicate price prompt");
  return `[${keys.map(tag).join(", ")}]`;
}
function question({ title, note, options }) {
  return `Question(title: ${tag(title)}, note: ${tag(note)}, options: ${tags(options)})`;
}

export function source() {
  const base = bilingual({
    name: "PriceChangeWords",
    script: "make-repricing",
    file: "repricing",
    lists: {},
    hosts: ["app.leg.wa.gov", "www.fmcsa.dot.gov", "www.ecfr.gov"],
    links,
    words,
  });
  const expected = start.options.flatMap((v) => timing[v]?.options ?? [v]);
  if (
    expected.length !== Object.keys(moments).length ||
    new Set(expected).size !== expected.length ||
    expected.some((k) => !moments[k])
  )
    throw new Error("Missing price check moment");
  const triples = start.options
    .map(
      (trip) =>
        `        ${tag(trip)}: [
${topics
  .map((topic) => {
    const result = outcome(trip, topic);
    if (result.sites.some((k) => !Object.hasOwn(links, k)))
      throw new Error("Missing price reference");
    return `            ${tag(topic)}: Guidance(ask: ${tag(result.ask)}, notes: ${tags(result.notes)}, sites: ${tags(result.sites)}),`;
  })
  .join("\n")}
        ],`,
    )
    .join("\n");
  return `${base}
extension PriceChangeWords {
    struct Question: Sendable {
        let title, note: Phrase
        let options: [Phrase]
    }
    struct Moment: Sendable {
        let note, ask: Phrase
    }
    struct Guidance: Sendable {
        let ask: Phrase
        let notes, sites: [Phrase]
    }

    static let start = ${question(start)}
    static let timing: [Phrase: Question] = [
${Object.entries(timing)
  .map(([k, v]) => `        ${tag(k)}: ${question(v)},`)
  .join("\n")}
    ]
    static let moments: [Phrase: Moment] = [
${Object.entries(moments)
  .map(([k, m]) => `        ${tag(k)}: Moment(note: ${tag(m.note)}, ask: ${tag(m.ask)}),`)
  .join("\n")}
    ]
    static let topics: [Phrase] = ${tags(topics)}
    static let results: [Phrase: [Phrase: Guidance]] = [
${triples}
    ]
}
`;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  writeFileSync(destination, source());
}
