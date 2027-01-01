import * as E from "./engine.mjs";
import * as M from "./measure.mjs";
import * as Wgt from "./weight.mjs";
import * as Wt from "./weightwords.mjs";

const { tickets, routes } = Wt;
const redraw = (field = "") => ({ redraw: true, field });
const fail = (reason, field = "") => ({ issue: { reason, field } });
const present = (s, k) => !!s.values[k];
export const changed = (s) => !!(s.pasted || s.candidates || Object.values(s.values).some(Boolean));
export const reweighed = (s) => s.second && tickets.second.some((k) => present(s, k));
function sources(book, id) {
  const row = book?.entries.find((r) => r.id === id && r.kind === "extra_requested");
  if (!row) return null;
  const terms = book.offers.find((o) => o.id === row.offerId && o.kind !== "proposed");
  const result = { noPounds: false, links: {} };
  for (const [k, item] of [
    ["offer", terms],
    ["bill", row],
  ]) {
    const v = item && M.measurement(book, item.id);
    if (!v) continue;
    const n = Wgt.pounds(String(v.weightLb));
    if (!n || n / 100 !== v.weightLb) result.noPounds = true;
    else result.links[k] = n;
  }
  return result;
}
// The guide replaces its book on writes. Also compare the specific references
// used here in case any of them were modified in place. Never copy a reason,
// address or the rest of the ledger into this session.
function stamp(book, id) {
  if (!book) return "";
  const row = book.entries.find((r) => r.id === id);
  const offer = row && book.offers.find((o) => o.id === row.offerId);
  return JSON.stringify([
    book.stage,
    book.selected,
    book.profile.method,
    book.profile.pickupOn,
    book.profile.deliveryOn,
    book.journal.map((r) => r.id),
    row?.id,
    row?.offerId,
    row?.kind,
    row?.amount,
    row?.occurredAt,
    offer?.id,
    offer?.kind,
    offer?.occurredAt,
    row && M.measurement(book, id),
    offer && M.measurement(book, offer.id),
  ]);
}
export function start(book, lang = "en", id = "", standalone = false) {
  const detached = standalone && !book && !id;
  const initial = stamp(book, id),
    selected = id ? sources(book, id) : null;
  const s = {
    lang: lang === "es" ? "es" : "en",
    stage: "guide",
    detached,
    same: (b) => detached || (b === book && stamp(b, id) === initial),
    privateMove: !!book,
    example: book?.demo === true,
    request: id,
    noPounds: selected?.noPounds ?? false,
    links: selected?.links ?? {},
    trip: "unsure",
    method: "unknown",
    moment: "unknown",
    values: {},
    second: false,
    confirmed: false,
    result: null,
    include: false,
    permission: null,
    pasted: false,
    target: null,
    candidates: null,
    chosen: new Set(),
    attempt: null,
    issue: null,
  };
  if (id && !selected) clear(s);
  return s;
}
export function clear(s) {
  Object.assign(s, {
    stage: "stale",
    links: {},
    same: () => false,
    request: "",
    privateMove: false,
    noPounds: false,
    trip: "unsure",
    method: "unknown",
    moment: "unknown",
    second: false,
    values: {},
    result: null,
    confirmed: false,
  });
  return go(s, "stale");
}
function lock(s) {
  s.permission = null;
  s.attempt = null;
}
function go(s, stage, field = "") {
  s.stage = stage;
  lock(s);
  s.include = false;
  s.issue = null;
  s.pasted = false;
  s.chosen.clear();
  if (stage !== "lines") s.candidates = null;
  if (stage !== "lines" && stage !== "paste") s.target = null;
  if (["guide", "readings"].includes(stage)) {
    s.confirmed = false;
    s.result = null;
  }
  return redraw(field);
}
export function suspend(s) {
  lock(s);
  if (s.stage === "paste" || s.stage === "lines") return go(s, "readings");
  if (s.stage === "question" || s.stage === "note") return redraw();
  return {};
}
export function choose(s, k, value) {
  if (s.stage !== "guide" || !["trip", "method", "moment"].includes(k) || s[k] === value)
    return false;
  if (k === "trip") {
    if (!Object.hasOwn(routes, value)) return false;
    s.method = "unknown";
    s.moment = "unknown";
  } else if (!routes[s.trip][`${k}s`].includes(value)) return false;
  s[k] = value;
  return true;
}
export function write(s, k, value) {
  if (
    s.stage !== "readings" ||
    typeof value !== "string" ||
    !Object.hasOwn(Wt.fields, k) ||
    (!s.second && tickets.second.includes(k)) ||
    value === (s.values[k] ?? "")
  )
    return false;
  s.values[k] = value.length > 32 ? "…" : value;
  s.confirmed = false;
  return true;
}
function computed(s) {
  if (!s.result) return null;
  const check = Wgt.compare(s.values, s.second, s.confirmed);
  if (!check.result || JSON.stringify(check.result) !== JSON.stringify(s.result)) return null;
  return check.result;
}
export function preview(s) {
  const result = computed(s);
  if (s.result && !result) return null;
  if (s.stage === "question")
    return Wgt.question({ ...s, second: reweighed(s) }, result, s.include);
  if (s.stage === "note" && s.privateMove && result) return Wgt.note(result, s.lang);
  return null;
}
function receipt(s, book) {
  if (!s.same(book)) return null;
  const text = preview(s);
  if (!text) return null;
  const data = [
    s.lang,
    s.stage,
    s.trip,
    s.method,
    s.moment,
    s.include,
    s.second,
    s.values,
    s.confirmed,
    text,
  ];
  return JSON.stringify(data);
}
export function mark(s, book, key, on) {
  if (typeof on !== "boolean" || !s.same(book)) return;
  if (s.stage === "readings" && key === "samePair") s.confirmed = on;
  if (s.stage === "lines" && s.candidates && Object.hasOwn(s.candidates, key) && !present(s, key)) {
    if (on) s.chosen.add(key);
    else s.chosen.delete(key);
  }
  if (s.stage === "question" && key === "include" && s.result && s.include !== on) {
    s.include = on;
    lock(s);
  }
  if (["question", "note"].includes(s.stage) && key === "approve") {
    lock(s);
    s.permission = on ? receipt(s, book) : null;
  }
}
export function approved(s, book) {
  if (!s.permission || s.permission !== receipt(s, book)) return null;
  try {
    return E.shareText(preview(s));
  } catch {
    return null;
  }
}
export function save(s, book) {
  const detail = approved(s, book);
  if (!detail || s.stage !== "note" || !book) return fail("reviewFirst");
  try {
    const row = E.make({ kind: "paperwork", detail });
    const next = E.update(book, (b) => {
      b.journal.push(row);
    });
    if (JSON.stringify({ ...next, journal: book.journal }) !== JSON.stringify(book))
      return fail("failed");
    const w = Wt.language(s.lang);
    const result = {
      next,
      page: "truck",
      anchor: `truck-note-${row.id}`,
      message: `${w("saved")}. ${w("inTab")}`,
    };
    clear(s);
    return result;
  } catch {
    return fail("failed");
  }
}

export function change(s, book, id, extra = "", confirm = () => false, raw = "") {
  if (!s.same(book)) return clear(s);
  const w = Wt.language(s.lang);
  const hasText = s.stage === "paste" && s.pasted;
  if (id === "language") {
    if (hasText && !confirm(w("discardRead"))) return {};
    s.lang = s.lang === "es" ? "en" : "es";
    s.pasted = false;
    lock(s);
    s.chosen.clear();
    return { redraw: true, restore: true, issue: s.issue };
  }
  if (id === "fresh") {
    if (changed(s) && !confirm(w("dismiss"))) return {};
    Object.assign(s, start(s.detached ? null : book, s.lang, s.request, s.detached));
    return redraw();
  }
  if (id === "back") {
    if (["question", "note"].includes(s.stage)) return go(s, s.result ? "result" : "guide");
    if (s.stage === "readings") return go(s, "guide");
    if (hasText && !confirm(w("discardRead"))) return {};
    if (["result", "paste", "lines"].includes(s.stage)) return go(s, "readings");
    return {};
  }
  if (id === "ask" && (s.stage === "guide" || s.stage === "result")) return go(s, "question");
  if (id === "note" && s.stage === "result" && s.result && s.privateMove) return go(s, "note");
  if (id === "enter" && s.stage === "guide") return go(s, "readings");
  if (s.stage === "readings") {
    if (id === "addSecond" && !s.second) {
      s.second = true;
      s.confirmed = false;
      return redraw("againGross");
    }
    if (id === "dropSecond" && s.second) {
      if (tickets.second.some((k) => present(s, k)) && !confirm(w("forgetSecond"))) return {};
      for (const k of tickets.second) delete s.values[k];
      s.confirmed = false;
      s.second = false;
      return redraw("offer");
    }
    if (id === "reuse" && Object.hasOwn(s.links, extra)) {
      if (present(s, extra)) return fail("clearFirst", extra);
      write(s, extra, Wgt.digits(s.links[extra]));
      return redraw(extra);
    }
    if (id === "scan" && (extra === "first" || (extra === "second" && s.second))) {
      s.confirmed = false;
      s.target = extra;
      return go(s, "paste", "pasteLabel");
    }
    if (id === "run") {
      const checked = Wgt.compare(s.values, s.second, s.confirmed);
      if (checked.issue) return checked;
      s.result = checked.result;
      return go(s, "result");
    }
  }
  if (id === "read" && s.stage === "paste") {
    s.pasted = false;
    const numbers = Wgt.readLines(raw);
    if (!numbers) return fail("unusable", "pasteLabel");
    s.candidates = {};
    for (const [i, k] of tickets.first.entries())
      if (numbers[k]) s.candidates[tickets[s.target][i]] = numbers[k];
    return go(s, "lines");
  }
  if (id === "take" && s.stage === "lines") {
    if (s.chosen.size === 0) return fail("chooseNumber");
    const keys = [...s.chosen];
    if (!keys.every((k) => tickets[s.target].includes(k) && s.candidates[k] && !present(s, k)))
      return fail("changedReadings");
    for (const k of keys) s.values[k] = Wgt.digits(s.candidates[k]);
    return go(s, "readings", keys[0]);
  }
  return {};
}
