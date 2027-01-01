import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { evidence, phones, sites, topics, words } from "./src/assistance.mjs";

export const destination = new URL(
  "../ios/Packages/HomerDomain/Sources/HomerDomain/TruckGuide.swift",
  import.meta.url,
);
function literal(value) {
  if (typeof value !== "string" || !value || /[\\\p{Cc}\p{Cf}]/u.test(value))
    throw new Error("Use public plain text");
  return JSON.stringify(value);
}
function phrase(id) {
  if (!Object.hasOwn(words, id)) throw new Error(`Unknown phrase ${id}`);
  return `.${id}`;
}
export function source() {
  for (const [id, v] of Object.entries(sites)) {
    const u = new URL(v);
    if (
      u.protocol !== "https:" ||
      u.search ||
      u.hash ||
      u.username ||
      u.password ||
      u.port ||
      ![
        "www.utc.wa.gov",
        "www.fmcsa.dot.gov",
        "complaint.fmcsa.dot.gov",
        "consumer.ftc.gov",
        "consumidor.ftc.gov",
        "www.seattle.gov",
      ].includes(u.host)
    )
      throw new Error("Only fixed official pages");
    if (id !== "recoverES") phrase(id);
  }
  for (const number of Object.values(phones))
    if (!/^1-888-\d{3}-\d{4}$/.test(number)) throw new Error("Check the helpline");
  const entries = Object.entries(words);
  return `// Generated from kit/src/assistance.mjs by node kit/make-assistance.mjs.
// Public text and official numbers only. No household is required.
import Foundation

public struct TruckGuide: Sendable {
    public enum Phrase: String, CaseIterable, Sendable {
${entries.map(([id]) => `        case ${id}`).join("\n")}
    }
    public let spanish: Bool
    public init(spanish: Bool = false) { self.spanish = spanish }
    public subscript(_ phrase: Phrase) -> String {
        switch phrase {
${entries.map(([id, [en, es]]) => `        case .${id}: spanish ? ${literal(es)} : ${literal(en)}`).join("\n")}
        }
    }

    public static let washington = ${literal(phones.washington)}
    public static let interstate = ${literal(phones.interstate)}
    public static let evidence: [Phrase] = [${evidence.map(phrase).join(", ")}]
    public static let topics: [Phrase] = [${topics.map(phrase).join(", ")}]

    public func response(_ topic: Phrase) -> (action: Phrase, request: Phrase, recipient: Phrase)? {
        switch topic {
${topics.map((id) => `        case .${id}: (${phrase(`${id}Action`)}, ${phrase(`${id}Request`)}, ${id === "sent" ? ".askProvider" : ["crew", "pressure", "pickup"].includes(id) ? ".askOffice" : ".ask"})`).join("\n")}
        default: nil
        }
    }

    public func site(_ key: Phrase) -> URL? {
        switch key {
${Object.entries(sites)
  .filter(([id]) => id !== "recoverES")
  .map(
    ([id, url]) =>
      `        case .${id}: URL(string: ${id === "recover" ? `spanish ? ${literal(sites.recoverES)} : ` : ""}${literal(url)})`,
  )
  .join("\n")}
        default: nil
        }
    }
}
`;
}

if (fileURLToPath(import.meta.url) === resolve(process.argv[1] ?? ""))
  writeFileSync(destination, source());
