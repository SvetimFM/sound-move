// One visit to one room. These categories describe the residence and are
// deliberately outside of mover custody, claims, payments and inventory.
import * as I from "./codes.mjs";

export const choices = {
  home: ["leaving", "entering"],
  region: ["unsure", "seattle", "washington", "elsewhere"],
  deposit: ["unsure", "yes", "no"],
  checklist: ["unsure", "signed", "incomplete", "missing", "lost"],
  keys: ["unsure", "waiting", "exchanged", "receipt"],
  room: [
    "entry",
    "living",
    "dining",
    "kitchen",
    "bedroom",
    "bathroom",
    "laundry",
    "hall",
    "storage",
    "outside",
    "other",
  ],
  part: [
    "walls",
    "floor",
    "ceiling",
    "doors",
    "windows",
    "counters",
    "water",
    "appliances",
    "fixtures",
    "furniture",
    "other",
  ],
  condition: ["clear", "concern", "blocked", "absent"],
  concerns: ["mark", "cleaning", "crack", "loose", "leak", "operation", "missing", "other"],
};
export const maximum = 100;
export const limit = 140;

const contact = new RegExp(I.walkContact, "iu");
function exact(obj, keys) {
  return (
    obj &&
    typeof obj === "object" &&
    !Array.isArray(obj) &&
    Object.keys(obj).length === keys.length &&
    keys.every((k) => Object.hasOwn(obj, k))
  );
}
export function safeDetail(s) {
  if (typeof s !== "string" || s.length > limit || !s.length || s.trim() !== s || !/\p{L}/u.test(s))
    return false;
  const normalized = s.normalize("NFKC");
  return (
    !/[\p{Cc}\p{Cs}\p{Cf}\p{Zl}\p{Zp}\p{Variation_Selector}\uFFFD]/u.test(normalized) &&
    (normalized.match(/\p{Nd}/gu)?.length ?? 0) <= 3 &&
    I.publicField(normalized) &&
    !contact.test(normalized) &&
    I.redact(normalized) === normalized
  );
}
export function areaIssue(line) {
  if (
    !exact(line, ["part", "condition", "concerns", "detail", "hasPhoto"]) ||
    !choices.part.includes(line.part) ||
    !choices.condition.includes(line.condition) ||
    typeof line.hasPhoto !== "boolean" ||
    !Array.isArray(line.concerns) ||
    line.concerns.length > choices.concerns.length ||
    !line.concerns.every((k) => choices.concerns.includes(k)) ||
    new Set(line.concerns).size !== line.concerns.length
  )
    return "badRecord";
  if (line.detail !== null && !safeDetail(line.detail)) return "privateText";
  if (line.condition === "concern" && !line.concerns.length) return "pickConcern";
  if (line.condition !== "concern" && line.concerns.length) return "badRecord";
  if (line.concerns.includes("other") && !line.detail) return "describe";
  if (line.detail !== null && !["concern", "blocked"].includes(line.condition)) return "badRecord";
  if (line.condition === "absent" && line.hasPhoto) return "badRecord";
  return null;
}
const top = ["home", "region", "deposit", "checklist", "keys", "room"];
export function issue(w, validDay) {
  if (
    !exact(w, [...top, "number", "observedOn", "areas"]) ||
    top.some((k) => !choices[k].includes(w[k])) ||
    !Number.isInteger(w.number) ||
    w.number < 1 ||
    w.number > 40 ||
    !Array.isArray(w.areas) ||
    w.areas.length > choices.part.length
  )
    return "badRecord";
  if (w.observedOn !== null && (typeof w.observedOn !== "string" || !validDay(w.observedOn)))
    return "badDate";
  if (!w.areas.length) return "pickArea";
  const parts = new Set();
  for (const line of w.areas) {
    const error = areaIssue(line);
    if (error) return error;
    if (parts.has(line.part)) return "badRecord";
    parts.add(line.part);
  }
  return null;
}

export function summary(w) {
  const count = (kind) => w.areas.filter((a) => a.condition === kind).length;
  const reported = new Set(w.areas.map((a) => a.part));
  return {
    observed: count("clear") + count("concern"),
    concerns: count("concern"),
    blocked: count("blocked"),
    absent: count("absent"),
    photos: w.areas.filter((a) => a.hasPhoto).length,
    open: choices.part.filter((part) => !reported.has(part)),
  };
}
