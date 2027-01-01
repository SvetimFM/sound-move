// A short local topic lookup. Never search resident-provided text,
// saved objects or the contents of a page. A match contains only keys.
import * as Topics from "./helptopics.mjs";

export const limit = 160;
export const count = 4;

function normalize(text) {
  return text
    .normalize("NFKD")
    .replace(/\p{M}/gu, "")
    .replace(/['’]/g, "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, " ")
    .trim();
}

function fields(entry) {
  return {
    key: entry.key,
    phrases: entry.pairs.split("|").map((value) => ` ${value} `),
    terms: new Set(entry.terms.split(" ")),
    unless: entry.unless ? entry.unless.split("|").map((value) => ` ${value} `) : [],
    paired: (entry.paired ?? []).map((pair) =>
      pair.map((phrases) => phrases.split("|").map((text) => ` ${text} `)),
    ),
    groups: (entry.groups ?? []).map((sets) => sets.map((words) => words.split(" "))),
    weak: new Set(entry.near ? entry.near.split(" ") : []),
  };
}
const tools = Topics.topics.map(fields);
const urgent = Topics.concerns.map(fields);
const truckRisks = Topics.truckRisks.map(fields);
const paymentReturn = fields(Topics.paymentReturn);
const rentals = Topics.housing.map(fields);
// "move", "number" and other complete supporting words are not unfinished
// keywords. An exact term can still earn its ordinary points.
const supporting = new Set(tools.flatMap((row) => [...row.weak]));

function score(entry, query) {
  let strong = 0,
    weak = 0;
  for (const word of query.words) {
    if (entry.terms.has(word)) strong += 5;
    else if (entry.weak.has(word)) weak++;
  }
  // Let an unfinished final word help. Exact short terms such as lb,
  // PSE and UTC must be listed explicitly to count as matches.
  if (query.last.length >= 4 && !supporting.has(query.last) && !entry.terms.has(query.last)) {
    for (const term of entry.terms) {
      if (term.startsWith(query.last)) {
        strong += 3;
        break;
      }
    }
  }
  for (const phrase of entry.phrases) {
    if (query.line.includes(phrase)) strong += 16;
  }
  if (!entry.unless.some((phrase) => query.line.includes(phrase)))
    for (const group of entry.groups) {
      if (group.every((options) => options.some((word) => query.words.has(word)))) strong += 19;
    }
  // Two independent phrases together outweigh two ordinary trip clues.
  const hit = (phrases) => phrases.some((phrase) => query.line.includes(phrase));
  if (entry.paired.some(([a, b, omit]) => hit(a) && hit(b) && !(omit && hit(omit)))) {
    strong += 40;
  }
  return strong ? strong + Math.min(3, weak) : 0;
}
function ranked(index, query) {
  return index
    .map((row, i) => ({ key: row.key, grade: score(row, query), i }))
    .filter((row) => row.grade > 0)
    .sort((l, r) => r.grade - l.grade || l.i - r.i);
}
const danger = Topics.danger.split("|").map((s) => ` ${s} `);
const exits = Topics.exitRisk.split("|").map((s) => ` ${s} `);
const exitContext = Topics.exitContext.split("|").map((s) => `${s} `);
function blockedExit(line) {
  return exits.some((words) => {
    for (let i = line.indexOf(words); i >= 0; i = line.indexOf(words, i + 1)) {
      const start = i + words.length;
      if (start === line.length || exitContext.some((s) => line.startsWith(s, start))) return true;
    }
    return false;
  });
}
const entry = (key, concern = null) => ({ key, concern });
export function find(raw) {
  if (typeof raw !== "string" || raw.length > limit) return { mode: "limit", choices: [] };
  if (!raw.trim()) return { mode: "browse", choices: tools.map((row) => entry(row.key)) };
  const text = normalize(raw);
  if (!text) return { mode: "empty", choices: [] };
  const words = text.split(" ");
  const query = { line: ` ${text} `, words: new Set(words), last: words.at(-1) };
  const matches = ranked(tools, query);
  // A missing crew can sound like a missing box. A full pickup clue
  // brings up the directory even without a general truck keyword.
  // Delivery, recycling and rental wording can exclude that reading.
  const concerns = ranked(
    urgent.filter((row) => row.key !== "pickup" || !row.unless.some((s) => query.line.includes(s))),
    query,
  );
  const pickup = concerns.some((r) => r.key === "pickup" && r.grade >= 5);
  let section = concerns[0]?.key;
  // A truck or an unverifiable office can be the second problem.
  // Keep a more immediate code, delivery or payment question in front.
  const direct = truckRisks.find((r) => score(r, query) >= 5)?.key;
  const first = matches[0]?.key;
  const priority =
    (first === "company" || (first === "urgent" && ["crew", "pressure"].includes(section))) &&
    ["sent", "held", "pressure"].includes(direct) &&
    matches.some((row) => row.key === "urgent");
  if (pickup || score(paymentReturn, query) >= 5) {
    section = direct ?? (pickup ? "pickup" : "sent");
  } else if (priority && !(section === "sent" && direct === "pressure")) {
    section = direct;
  }
  if (pickup || priority) {
    const i = matches.findIndex((r) => r.key === "urgent");
    if (i >= 0) matches.splice(i, 1);
    matches.unshift({ key: "urgent" });
  }
  // An explicit request about money back can overlap with a move-in
  // payment or a walkthrough. Danger and urgent housing routes stay first.
  const refund = matches.findIndex((row) => row.key === "refund" && row.grade >= 16);
  if (refund > 0) matches.unshift(...matches.splice(refund, 1));
  // An explicit request for emergency help moves the existing resource
  // to the first slot. A number alone in an address is not a request.
  const safety =
    text === "911" ||
    text === "9 1 1" ||
    danger.some((s) => query.line.includes(s)) ||
    blockedExit(query.line);
  // Exact renter clues can name a section. A prefix alone never does.
  // Preserve the danger instruction if both apply.
  const rent = rentals.find(
    (row) => !(refund >= 0 && row.key === "deposit") && score(row, query) >= 5,
  );
  const choices = matches
    .filter(({ key }) => (!safety || key !== "urgent") && (!rent || key !== "housing"))
    .slice(0, count - Number(safety) - Number(!!rent))
    .map(({ key }) => entry(key, key === "urgent" ? section : null));
  if (rent) choices.unshift({ ...entry("housing"), housing: rent.key });
  if (safety) choices.unshift({ ...entry("urgent"), safety: true });
  return { mode: choices.length ? "results" : "empty", choices };
}
