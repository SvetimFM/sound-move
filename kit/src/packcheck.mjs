import * as PackWords from "./packingwords.mjs";

// English and Spanish only. Use the same compatibility folding as the
// phone. Work in words, never substring fragments or user-supplied regex.
export function tokens(text) {
  if (typeof text !== "string" || !text) return [];
  return (
    text
      .normalize("NFKD")
      .toLowerCase()
      .replace(/[\p{M}\p{Cf}]/gu, "")
      .match(/[a-z0-9]+/g) ?? []
  );
}

const order = Object.freeze(Object.keys(PackWords.groups));
const heads = new Map();
const ignored = new Map();
function add(index, key, body) {
  const [head, ...rest] = tokens(body);
  if (!head) throw new Error("Missing packing reminder");
  const list = index.get(head) ?? [];
  list.push({ key, rest });
  index.set(head, list);
}
for (const [category, list] of Object.entries(PackWords.phrases)) {
  if (category !== "ignore" && !order.includes(category)) throw new Error("Unknown reminder");
  for (const phrase of list) add(category === "ignore" ? ignored : heads, category, phrase);
}
const matches = (phrase, items, at) => phrase.rest.every((part, i) => items[at + i + 1] === part);
function scan(raw, out) {
  const parts = tokens(raw);
  for (let i = 0; i < parts.length; i++) {
    const word = parts[i];
    // Skip only the accessory phrase. Continue looking in the rest of
    // the line, including after a punctuation or language change.
    const ignore = ignored.get(word);
    let extra = 0;
    if (ignore)
      for (const p of ignore) if (matches(p, parts, i)) extra = Math.max(extra, p.rest.length);
    if (extra) {
      i += extra;
      continue;
    }
    const rules = heads.get(word);
    if (rules) for (const rule of rules) if (matches(rule, parts, i)) out.add(rule.key);
  }
}
export function reasons(label, notes) {
  const found = new Set();
  scan(label, found);
  scan(notes, found);
  return order.filter((k) => found.has(k));
}
export function text(lang) {
  const i = lang === "es" ? 1 : 0;
  return {
    t: (key) => PackWords.copy[key][i],
    title: (key) => PackWords.groups[key].title[i],
    advice: (key) => PackWords.groups[key].advice[i],
  };
}
