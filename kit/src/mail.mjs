import * as E from "./engine.mjs";
import * as MailWords from "./mailwords.mjs";

// These choices exist for one visit. A sender or household answer must
// never be added to the general set of steps saved on the timeline.
export const choices = {
  household: {
    single: "onePerson",
    family: "allTogether",
    stay: "staysBehind",
    different: "differentNames",
    apart: "moreThanOne",
    agent: "onBehalf",
    other: "specialOrder",
  },
  duration: {
    permanent: "permanentPlan",
    temporary: "temporaryPlan",
    short: "askPost",
    abroad: "goingAbroad",
  },
  licensing: { current: "waExisting", arriving: "waArriving", other: "waOther" },
};
export const sections = E.addressGroups;
const same = (a, b) => a.length === b.length && a.every((v, i) => v === b[i]);
function status(book) {
  if (!book) return "temporaryOnly";
  if (book.stage === "closed") return "closed";
  if (!book.mail && book.done.includes("address")) return "manual";
  return "saving";
}
export function start(book, lang = "en") {
  const saved = book?.mail ?? [];
  return {
    lang: lang === "es" ? "es" : "en",
    mode: status(book),
    whole: Boolean(book && !book.mail && book.done.includes("address")),
    token: book ? E.mailSession(book) : null,
    stage: book?.stage,
    location: book ? E.addressContext(book) : null,
    saved: [...saved],
    marks: new Set(saved),
    step: sections.find((k) => !saved.includes(k)) ?? "post",
    help: "",
    answers: { household: "", duration: "", licensing: "" },
    ticked: new Set(),
  };
}
export function answer(s, key, value) {
  if (
    s.help ||
    !Object.hasOwn(choices, key) ||
    (key === "licensing" ? "records" : "post") !== s.step ||
    (value !== "" && !Object.hasOwn(choices[key], value))
  )
    return false;
  s.answers[key] = value;
  return true;
}
export function guidance(s, key) {
  if (!Object.hasOwn(choices, key)) return null;
  const value = s.answers[key];
  return value && Object.hasOwn(choices[key], value) ? choices[key][value] : null;
}
export function visit(s, key) {
  if (key === "language") s.lang = s.lang === "es" ? "en" : "es";
  else if (s.help) {
    if (key !== "back") return false;
    s.help = "";
  } else if (key === "concern" || key === "safety") s.help = key;
  else if (sections.includes(key)) s.step = key;
  else return false;
  return true;
}
export function tick(s, key, on) {
  if (
    s.help ||
    s.step !== "senders" ||
    !MailWords.lists.senders.includes(key) ||
    typeof on !== "boolean"
  )
    return false;
  if (on) s.ticked.add(key);
  else s.ticked.delete(key);
  return true;
}
export function mark(s, key, on) {
  if (
    s.help ||
    key !== s.step ||
    !sections.includes(key) ||
    typeof on !== "boolean" ||
    (s.mode !== "saving" && s.mode !== "temporaryOnly")
  )
    return false;
  if (on) s.marks.add(key);
  else s.marks.delete(key);
  return true;
}
function selected(s) {
  return sections.filter((k) => s.marks.has(k));
}
export function changed(s) {
  return s.mode === "saving" && !same(s.saved, selected(s));
}
export function canSave(s) {
  return !s.help && changed(s) && s.marks.size === selected(s).length;
}
export function label(s) {
  return !s.marks.size && s.saved.length
    ? "reset"
    : s.marks.size === sections.length
      ? "complete"
      : "save";
}
function current(book, s) {
  return (
    !!book &&
    !!s.token &&
    s.token === E.mailSession(book) &&
    status(book) === "saving" &&
    s.stage === book.stage &&
    E.addressContext(book) === s.location &&
    same(book.mail ?? [], s.saved)
  );
}
export function finish(next, book, s) {
  const t = MailWords.text(s.lang);
  if (!canSave(s) || !current(book, s) || !current(next, s)) throw new Error(t.stale);
  const groups = selected(s);
  E.setAddressTask(next, groups.length === sections.length);
  if (groups.length) next.mail = groups;
  const summary =
    groups.length === 3
      ? t.completed
      : groups.length
        ? `${t.saved} · ${groups.length}/3.`
        : t.cleared;
  return { message: `${summary} ${t.download}` };
}
