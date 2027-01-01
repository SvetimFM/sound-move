import * as E from "./engine.mjs";
import * as NightWords from "./nightwords.mjs";

const { lists } = NightWords;
export const steps = ["bag", "leave", "night"];
export const pageSize = 8;

export function gap(b) {
  if (!b) return { key: "openDays" };
  // A shorter official window cannot settle a conflicting commitment.
  if (E.conflicts(b, false).length) return { key: "checkDays" };
  const { pickup } = E.dates(b);
  const last = b.profile.deliveryOn || E.chosen(b)?.terms.delivery?.latestOn;
  if (!pickup || !last) return { key: "openDays" };
  const nights = (Date.parse(last) - Date.parse(pickup)) / 86400000;
  if (!Number.isSafeInteger(nights) || nights < 0) return { key: "checkDays" };
  return {
    key: nights === 0 ? "same" : nights === 1 ? "single" : "many",
    nights,
    first: pickup,
    last,
  };
}
function originRooms(b) {
  const names = new Map();
  for (const item of b?.items ?? []) {
    const label = item.room?.trim();
    if (label) {
      const key = label.normalize("NFC").toLowerCase();
      if (!names.has(key)) names.set(key, label);
    }
  }
  return [...names.values()].sort((a, b) => a.localeCompare(b, "en"));
}
function amounts(b) {
  if (!b) return null;
  const c = E.cargo(b);
  if (!c.lines.length) return null;
  return {
    pending: c.total - c.loaded,
    waiting: c.unchecked,
    kept: c.held,
    reported: c.missing,
    conflict: c.separateConflicts,
  };
}
function version(b, rooms) {
  return b
    ? JSON.stringify([E.essentialsVersion(b), rooms, b.stage, b.done.includes("essentials")])
    : "";
}
function leave(s) {
  s.prompts.leave = [...lists[s.method], ...lists.leave, ...s.rooms.map((_, i) => `room-${i}`)];
}
export function start(b, lang = "en", preferred = "") {
  const rooms = originRooms(b);
  const method = b?.profile.method ?? "unknown";
  const first = b?.stage === "pickup" ? "leave" : !b || b.stage === "planning" ? "bag" : "night";
  const s = {
    token: b ? E.localJourney(b) : null,
    version: version(b, rooms),
    step: steps.includes(preferred) ? preferred : first,
    lang: lang === "es" ? "es" : "en",
    method,
    route: b ? E.route(b.profile).key : "unknown",
    reminder: !b || b.stage === "closed" ? "none" : b.done.includes("essentials") ? "done" : "open",
    gap: gap(b),
    counts: amounts(b),
    rooms,
    page: 0,
    checked: new Set(),
    answered: { bag: 0, leave: 0, night: 0 },
    prompts: { bag: lists.bag, night: lists.night },
  };
  leave(s);
  return s;
}
export function select(s, method) {
  if (s.token || !(Object.hasOwn(E.METHOD, method) || method === "unknown")) return false;
  if (method !== s.method) {
    for (const key of lists[s.method]) if (s.checked.delete(key)) s.answered.leave--;
    s.method = method;
    leave(s);
  }
  return true;
}
export function roomPage(s) {
  const at = s.page * pageSize;
  return s.rooms.slice(at, at + pageSize).map((room, i) => ({ key: `room-${at + i}`, room }));
}
export function counts(s, step = s.step) {
  return { total: s.prompts[step].length, done: s.answered[step] };
}
export function set(s, key, checked) {
  if (typeof key !== "string" || typeof checked !== "boolean") return false;
  const valid =
    s.step === "leave"
      ? [...lists[s.method], ...lists.leave, ...roomPage(s).map((x) => x.key)]
      : s.prompts[s.step];
  if (!valid.includes(key)) return false;
  if (s.checked.has(key) === checked) return true;
  s.answered[s.step] += checked ? 1 : -1;
  if (checked) s.checked.add(key);
  else s.checked.delete(key);
  return true;
}
export function hop(s, target) {
  if (steps.includes(target)) s.step = target;
  else if (target === "lang") s.lang = s.lang === "es" ? "en" : "es";
  else if (target === "jump") {
    const key = s.prompts[s.step].find((k) => !s.checked.has(k));
    if (!key) return null;
    if (key.startsWith("room-")) s.page = Math.floor(Number(key.slice(5)) / pageSize);
    return key;
  } else if (target === "prev" && s.step === "leave" && s.page > 0) s.page--;
  else if (target === "next" && s.step === "leave" && (s.page + 1) * pageSize < s.rooms.length)
    s.page++;
  return null;
}
export function ready(s) {
  return s.reminder === "open" && s.step === "bag" && lists.bag.every((k) => s.checked.has(k));
}
export function finish(next, b, s) {
  const words = NightWords.text(s.lang);
  if (
    !b ||
    !next ||
    !s.token ||
    [b, next].some(
      (n) =>
        E.localJourney(n) !== s.token ||
        n.stage === "closed" ||
        n.done.includes("essentials") ||
        version(n, originRooms(n)) !== s.version,
    )
  )
    throw new Error(words.stale);
  if (!ready(s)) throw new Error(words.needs);
  next.done.push("essentials");
  return { message: words.saved };
}
