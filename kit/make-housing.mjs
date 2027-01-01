// Generate the public on-device reference. Inputs are fixed, never user fields.
// The public phone page and Homer Seattle read the same rows directly.
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { bilingual } from "./make-bilingual.mjs";
import { inTheApp } from "./src/app-name.mjs";
import * as Housing from "./src/housing.mjs";

export const destination = new URL(
  "../ios/Packages/HomerDomain/Sources/HomerDomain/HousingLibrary.swift",
  import.meta.url,
);
const hosts = [
  "www.washingtonlawhelp.org",
  "kcrha.org",
  "www.marysplaceseattle.org",
  "youthcare.org",
  "www.seattle.gov",
  "seattle.gov",
  "kingcounty.gov",
  "www.uwkc.org",
  "app.leg.wa.gov",
  "consumer.ftc.gov",
  "consumidor.ftc.gov",
  "crisisconnections.org",
  "wa211.org",
];
const name = (key) => {
  if (!/^[a-z][a-zA-Z]+$/.test(key)) throw Error("Check identifier");
  return key[0].toUpperCase() + key.slice(1);
};
const cases = (keys) => keys.map((key) => `    case ${key}`).join("\n");
const list = (keys) => `[${keys.map((key) => `.${key}`).join(", ")}]`;
function guideWords(data = Housing) {
  const { topics, phones, resources } = data;
  const words = { ...data.words };
  const links = {};
  const phrase = (key, pair) => {
    if (Object.hasOwn(words, key) || !Array.isArray(pair) || pair.length !== 2)
      throw Error(`Check text for ${key}`);
    words[key] = pair;
    return key;
  };
  for (const entry of Object.values(phones)) {
    if (!Array.isArray(entry) || entry.length !== 3) throw Error("Check phone entry");
  }
  for (const entry of Object.values(resources)) {
    if (
      !Array.isArray(entry) ||
      ![3, 4].includes(entry.length) ||
      entry.some((value) => typeof value !== "string" || !value.trim())
    )
      throw Error("Check resource entry");
  }
  if (new Set(Object.values(phones).map((row) => row[0])).size !== Object.keys(phones).length)
    throw Error("Duplicate public phone number");
  const coveredPhones = new Set(),
    coveredWeb = new Set();
  const ids = topics.map((row) => row.key);
  if (!ids.length || new Set(ids).size !== ids.length) throw Error("Check topic identifiers");
  const rowCases = topics.map((row) => {
    const prefix = `help${name(row.key)}`;
    for (const field of ["title", "summary", "lead", "script", "paper"])
      phrase(prefix + name(field), row[field]);
    const notes = row.detail.map((word, i) => phrase(`${prefix}Detail${i + 1}`, word));
    if (
      !notes.length ||
      !Object.hasOwn(data.words, row.scope) ||
      !row.scope.startsWith("scope") ||
      !row.resources.length ||
      row.contacts.includes("referral") !== row.contacts.includes("backup")
    )
      throw Error("Check topic content");
    for (const [keys, values] of [
      [row.contacts, phones],
      [row.resources, resources],
    ]) {
      if (keys.some((key) => !Object.hasOwn(values, key)) || new Set(keys).size !== keys.length)
        throw Error("Check topic contact");
    }
    const web = row.contacts.includes("referral")
      ? [...row.resources, "hours", "statewide"]
      : row.resources;
    if (new Set(web).size !== web.length || web.some((id) => !Object.hasOwn(resources, id)))
      throw Error("Check topic resources");
    for (const key of web) coveredWeb.add(key);
    for (const key of row.contacts) coveredPhones.add(key);
    return `        case .${row.key}:
            HousingPage(
                scope: .${row.scope}, title: .${prefix}Title, summary: .${prefix}Summary,
                lead: .${prefix}Lead, contacts: ${list(row.contacts)}, detail: ${list(notes)},
                script: .${prefix}Script, resources: ${list(web)}, paper: .${prefix}Paper)`;
  });
  if (
    coveredPhones.size !== Object.keys(phones).length ||
    coveredWeb.size !== Object.keys(resources).length
  )
    throw Error("Unused public information");
  const phoneCases = Object.entries(phones).map(([key, [digits, en, es]]) => {
    if (
      typeof digits !== "string" ||
      !/^(?:211|(?:1-)?[2-9][0-9]{2}-[2-9][0-9]{2}-[0-9]{4})$/.test(digits)
    )
      throw Error("Check the public phone number");
    const prompt = phrase(`call${name(key)}`, [en, es]);
    const tel =
      digits === "211"
        ? digits
        : `+${digits.startsWith("1-") ? "" : "1"}${digits.replaceAll("-", "")}`;
    return `        case .${key}: HousingNumber(label: .${prompt}, digits: "${digits}", link: URL(string: "tel:${tel}"))`;
  });
  const sites = Object.entries(resources).map(([key, [en, es, url, spanish]]) => {
    const label = phrase(`site${name(key)}`, [en, es]);
    const add = (k, page) => {
      const link = new URL(page);
      if (
        link.hash ||
        link.href !== page ||
        (link.search &&
          ![
            "https://app.leg.wa.gov/RCW/default.aspx?cite=59.18.610",
            "https://app.leg.wa.gov/RCW/default.aspx?cite=59.18.312",
          ].includes(page))
      )
        throw Error("Check official reference");
      links[k] = page;
    };
    add(label, url);
    if (spanish) {
      const second = phrase(`${label}Spanish`, [en, es]);
      add(second, spanish);
      return `        case .${key}: spanish ? .${second} : .${label}`;
    }
    return `        case .${key}: .${label}`;
  });
  const header = bilingual({
    name: "HousingWords",
    script: "make-housing",
    file: "housing",
    hosts,
    links,
    lists: {},
    words,
  });
  return `${header}
public enum HousingTopic: String, CaseIterable, Identifiable, Sendable {
${cases(ids)}
    public var id: String { rawValue }
    public var page: HousingPage {
        switch self {
${rowCases.join("\n")}
        }
    }
}

public struct HousingPage: Sendable {
    public typealias Label = HousingWords.Phrase
    public let scope, title, summary, lead: Label
    public let contacts: [HousingPhone]
    public let detail: [Label]
    public let script: Label
    public let resources: [HousingReference]
    public let paper: Label
}

public struct HousingNumber: Sendable {
    public let label: HousingWords.Phrase
    public let digits: String
    public let link: URL?
}

public enum HousingPhone: String, CaseIterable, Identifiable, Sendable {
${cases(Object.keys(phones))}
    public var id: String { rawValue }
    public var number: HousingNumber {
        switch self {
${phoneCases.join("\n")}
        }
    }
}

public enum HousingReference: String, CaseIterable, Identifiable, Sendable {
${cases(Object.keys(resources))}
    public var id: String { rawValue }
    public var hasSpanishPage: Bool { self.label(false) != self.label(true) }
    public func label(_ spanish: Bool) -> HousingWords.Phrase {
        switch self {
${sites.join("\n")}
        }
    }
}
`;
}
// Both builds include only this reviewed two-sided public file.
export function housingPDF() {
  source();
  const url = new URL(
    "../ios/Homer/Paper/Rent help - Seattle and King County.pdf",
    import.meta.url,
  );
  const bytes = readFileSync(url);
  const data = bytes.toString("latin1");
  const reviewed = "7c0d6dd29bb3b1d97e7bc0512a115014a3756358f0b6888c463bf7a8040fb1ce";
  if (createHash("sha256").update(bytes).digest("hex") !== reviewed)
    throw Error("Review both sides and run kit/paper/check_housing.py before distributing");
  if (
    !data.startsWith("%PDF-") ||
    /\/(?:AcroForm|JavaScript|JS|OpenAction|SubmitForm|Launch|EmbeddedFiles)\b/.test(data)
  )
    throw Error("Check the public rental handout");
  return bytes.toString("base64");
}
/** What the app compiles. */
export const source = (...data) =>
  inTheApp(guideWords(...data), [
    "Homer · A local guide",
    "Homer · Guía local",
    "Web links open outside Homer and need a connection.",
    "Los enlaces se abren fuera de Homer y requieren conexión.",
  ]);

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url))
  writeFileSync(destination, source());
