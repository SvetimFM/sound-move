import * as Disposal from "./cleanoutdata.mjs";

// A check is short-lived. No book, inventory IDs, move dates or profile
// are accepted by this module. Only closed choices can enter an answer.
const keys = new Set(Disposal.products.map((p) => p.id));

export const text = (key, lang) => Disposal.words[key][lang === "es" ? 1 : 0];
export const words = (lang) => (key) => text(key, lang);

export function validDay(key) {
  if (typeof key !== "string" || !/^[1-9]\d{3}-\d\d-\d\d$/.test(key)) return false;
  const parsed = new Date(`${key}T12:00:00Z`);
  return Number.isFinite(+parsed) && parsed.toISOString().slice(0, 10) === key;
}

// A traveler's phone may still be on home time. Build the Seattle civil
// date from named components. Never guess a GMT offset when Intl is absent.
export function seattleDay(now = new Date()) {
  try {
    const parts = new Intl.DateTimeFormat("en-US", {
      timeZone: "America/Los_Angeles",
      calendar: "gregory",
      numberingSystem: "latn",
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
    }).formatToParts(now);
    const get = (key) => parts.find((p) => p.type === key)?.value;
    const day = `${get("year")}-${get("month")}-${get("day")}`;
    if (validDay(day)) return day;
  } catch {
    // An invalid clock or missing timezone data leaves the phone and links usable.
  }
  return "";
}

export function displayDay(day, lang) {
  if (!validDay(day)) return "";
  try {
    return new Intl.DateTimeFormat(lang === "es" ? "es-MX" : "en-US", {
      timeZone: "UTC",
      calendar: "gregory",
      weekday: "long",
      month: "short",
      day: "numeric",
      year: "numeric",
    }).format(new Date(`${day}T12:00:00Z`));
  } catch {
    return day;
  }
}

export function shift(key, n) {
  if (!validDay(key) || !Number.isInteger(n) || Math.abs(n) > 7) return "";
  const date = new Date(`${key}T12:00:00Z`);
  date.setUTCDate(date.getUTCDate() + n);
  const result = date.toISOString().slice(0, 10);
  return validDay(result) ? result : "";
}

// Keep posted closures separate from missing hours in the weekly table.
// No claim about an unlisted holiday, weather, staffing or capacity.
export function posted(site, day) {
  if (!validDay(day)) return "invalid";
  const weekday = new Date(`${day}T12:00:00Z`).getUTCDay();
  const md = day.slice(5);
  if (
    md === "01-01" ||
    md === "12-25" ||
    (site.seattle && md === "07-04") ||
    (weekday === 4 && md >= "11-22" && md <= "11-28")
  )
    return "holiday";
  return site.days[weekday] ? `normal${site.days[weekday]}` : "closed";
}

export const current = (day) =>
  validDay(day) && day >= Disposal.checked && day <= Disposal.reviewBy;

export function dates(day, today = seattleDay()) {
  if (!current(today)) return { reason: "expired", sites: [] };
  if (!validDay(day)) return { reason: "invalid", sites: [] };
  if (day < today) return { reason: "past", sites: [] };
  if (!current(day)) return { reason: "expired", sites: [] };
  const sites = Disposal.sites.map((site) => {
    const hours = posted(site, day);
    let next = null;
    if (hours === "holiday" || hours === "closed") {
      for (let i = 1; i <= 7; i++) {
        const later = shift(day, i);
        if (!current(later)) break;
        const slot = posted(site, later);
        if (slot === "normal8" || slot === "normal9") {
          next = { day: later, hours: slot };
          break;
        }
      }
    }
    return { id: site.id, hours, next };
  });
  return { reason: null, sites };
}

export function answers(ids) {
  const include = new Set(Array.isArray(ids) ? ids : []);
  const all = Disposal.products.filter((p) => include.has(p.id));
  return {
    ask: all.filter((p) => p.path === "ask"),
    other: all.filter((p) => p.path !== "ask" && p.path !== "county"),
    county: all.filter((p) => p.path === "county"),
  };
}
export function start(lang, today = seattleDay()) {
  return { lang: lang === "es" ? "es" : "en", selected: [], day: today, show: false };
}

export function change(source, action, key = "", today = seattleDay()) {
  const currentSet = new Set(source.selected.filter((id) => keys.has(id)));
  const draft = { ...source, selected: [...currentSet] };
  switch (action) {
    case "clear":
      return start(source.lang, today);
    case "language":
      draft.lang = source.lang === "es" ? "en" : "es";
      break;
    case "edit":
      draft.show = false;
      break;
    case "review":
      draft.show = currentSet.size > 0;
      break;
    case "toggle":
      if (!keys.has(key) || draft.show) return draft;
      if (currentSet.has(key)) currentSet.delete(key);
      else currentSet.add(key);
      draft.selected = [...currentSet];
      break;
    case "date":
      draft.day = validDay(key) ? key : "";
      break;
    case "today":
      draft.day = today;
      break;
    case "later":
    case "earlier": {
      const day = shift(draft.day, action === "later" ? 1 : -1);
      if (current(day) && current(today) && day >= today) draft.day = day;
      break;
    }
  }
  return draft;
}
