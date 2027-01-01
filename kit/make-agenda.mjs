import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { headings, preparations } from "./src/agenda.mjs";

export const destination = new URL(
  "../ios/Packages/HomerDomain/Sources/HomerDomain/AgendaRules.swift",
  import.meta.url,
);

export function source() {
  const literal = (s) => {
    if (!s || /[\\\p{Cc}\p{Cf}]/u.test(s)) throw new Error("Single line of plain text required");
    return JSON.stringify(s);
  };
  const topics = preparations.map(
    ([key, topic, tip], i) =>
      `        ${literal(key)}: .init(name: ${literal(key)}, topic: ${literal(topic)}, rank: ${i * 2},\n            tip: ${literal(tip)}),`,
  );
  const labels = Object.entries(headings).map(
    ([name, title]) => `    case ${name} = ${literal(title)}`,
  );
  return `// Generated from kit/src/agenda.mjs by node kit/make-agenda.mjs.
// Topic names and order are presentation rules. Never store a rank in a move.
struct AgendaRule: Sendable {
    let name: String
    let topic: String
    let rank: Int
    let tip: String

    static let rules: [String: Self] = [
${topics.join("\n")}
    ]
}

public enum AgendaSection: String, CaseIterable, Sendable, Hashable {
${labels.join("\n")}
    case completed = "Completed"
}
`;
}
if (fileURLToPath(import.meta.url) === resolve(process.argv[1] ?? "")) {
  writeFileSync(destination, source());
}
