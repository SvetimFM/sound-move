import * as TripWords from "./tripwords.mjs";
import * as U from "./ui.mjs";

const { html, group, input, check, pair, datalist } = U;

// A scratchpad. No book object, route, downloaded provider data or billing inputs.
const issues = {
  loads: "badLoads",
  distance: "badDistance",
  time: "badTime",
  available: "badAvailable",
  backwards: "badBackwards",
  returnMissing: "badReturnMissing",
  noOutward: "badNoOutward",
  tooFar: "badTooFar",
};
function reject(code, field, entry = field) {
  const error = new Error(code);
  error.code = code;
  error.field = field;
  error.entry = entry;
  throw error;
}
export function calculate(x, lang = "en") {
  try {
    return compute(x);
  } catch (error) {
    if (Object.hasOwn(issues, error.code)) {
      const label = error.field ? `${TripWords.say(error.field, lang)}. ` : "";
      error.message = label + TripWords.say(issues[error.code], lang);
    }
    throw error;
  }
}
function whole(text, low, high, code, field, entry) {
  if (typeof text !== "string") reject(code, field, entry);
  const value = text.trim();
  if (!value) return null;
  if (!/^[0-9]{1,6}$/.test(value)) reject(code, field, entry);
  const n = Number(value);
  if (n < low || n > high) reject(code, field, entry);
  return n;
}
function range([low = "", high = ""] = ["", ""], field, code = "time", min = 0) {
  const max = code === "time" ? 43200 : 10000;
  const a = whole(low, min, max, code, field);
  if (a === null) {
    if (high.trim()) reject("backwards", field);
    return null;
  }
  const b = whole(high, min, max, code, field, `${field}High`) ?? a;
  if (a > b) reject("backwards", field, `${field}High`);
  return [a, b];
}
function compute(x) {
  const count =
    whole(x.loads ?? "1", 1, 20, "loads", null, "loads") ?? reject("loads", null, "loads");
  const returns = count - 1 + Number(!!x.returnAfter);
  const separate = returns > 0 && x.differentReturn;
  const miles = range(x.miles, "miles", "distance");
  const minutes = range(x.minutes, "minutes", "time", 1);
  if (!miles && !minutes) reject("noOutward", null, "minutes");
  const back = separate ? range(x.backMiles, "backMiles", "distance") : miles;
  const ret = separate ? range(x.backMinutes, "backMinutes", "time", 1) : minutes;
  if (!!miles !== !!back) reject("returnMissing", null, miles ? "backMiles" : "miles");
  if (!!minutes !== !!ret) reject("returnMissing", null, minutes ? "backMinutes" : "minutes");
  const extra = range(x.extraMinutes, "extraMinutes");
  const more = range(x.extraMiles, "extraMiles", "distance");
  if (more && !miles) reject("noOutward", null, "miles");
  const work = range(x.handling, "handling");
  const limit = whole(x.available ?? "", 1, 43200, "available", null, "available");
  const mileage = miles?.map((n, i) => count * n + returns * back[i] + (more?.[i] ?? 0)) ?? null;
  if (mileage?.[1] > 100000) reject("tooFar", null, "miles");
  const driving = minutes?.map((n, i) => count * n + returns * ret[i]) ?? null;
  const handling = work?.map((n) => n * count) ?? null;
  const known = [0, 1].map((i) => (driving?.[i] ?? 0) + (handling?.[i] ?? 0) + (extra?.[i] ?? 0));
  const elapsed = driving || known[1] > 0 ? known : null;
  const missing = [
    !minutes && "openDriving",
    !work && "openHandling",
    !extra && "openExtras",
  ].filter(Boolean);
  let status;
  if (limit && elapsed && elapsed[0] > limit) status = "over";
  else if (missing.length) status = "incomplete";
  else if (!limit) status = "noLimit";
  else status = elapsed[1] > limit ? "tight" : "within";
  return {
    count,
    returns,
    sameReturn: returns > 0 && !separate,
    mileage,
    more,
    driving,
    handling,
    extra,
    elapsed,
    missing,
    limit,
    status,
  };
}
const fields = [
  "miles",
  "minutes",
  "backMiles",
  "backMinutes",
  "handling",
  "extraMiles",
  "extraMinutes",
];
function formInput(fd) {
  const args = {
    loads: fd.get("loads") ?? "",
    available: fd.get("available") ?? "",
    returnAfter: fd.has("returnAfter"),
    differentReturn: fd.has("differentReturn"),
  };
  for (const k of fields) args[k] = [fd.get(k) ?? "", fd.get(`${k}High`) ?? ""];
  return args;
}
export function visibility(fd) {
  const text = String(fd.get("loads") ?? "").trim();
  const back =
    fd.has("returnAfter") || (/^[0-9]{1,6}$/.test(text) && Number(text) > 1 && Number(text) <= 20);
  return { back, separate: back && fd.has("differentReturn") };
}
function duration(n, lang) {
  if (n < 60) return `${n} min`;
  const h = Math.floor(n / 60),
    m = n % 60,
    hours = lang === "es" ? "h" : "hr";
  return `${h} ${hours}${m ? ` ${m} min` : ""}`;
}
function band([a, b], f = String) {
  return a === b ? f(a) : `${f(a)}–${f(b)}`;
}

// A lower bound can rule a window out even when one or more times are
// missing. Only complete ranges can support a remaining-time claim.
export function margin(r, lang = "en") {
  if (!r.elapsed || !r.limit) return null;
  const text = (k) => TripWords.say(k, lang);
  const [a, b] = r.elapsed,
    lo = r.limit - b,
    hi = r.limit - a;
  if (r.missing.length) return hi < 0 ? `${text("shortAtLeast")} ${-hi} min.` : null;
  if (hi < 0) return `${text("short")} · ${band([-hi, -lo])} min.`;
  if (lo > 0) return `${text("spare")} · ${band([lo, hi])} min.`;
  if (lo === 0 && hi === 0) return text("exact");
  const edge = (n) =>
    n === 0 ? text("noMargin") : `${Math.abs(n)} ${text(n > 0 ? "minutesToSpare" : "minutesOver")}`;
  return `${text("fast")} · ${edge(hi)}. ${text("slow")} · ${edge(lo)}.`;
}
export function result(fd, lang = "en") {
  const r = calculate(formInput(fd), lang);
  const text = (k) => TripWords.say(k, lang);
  const span = (n) => duration(n, lang);
  const rows = [];
  if (r.elapsed) rows.push([text("counted"), band(r.elapsed)]);
  if (r.limit) rows.push([text("window"), span(r.limit)]);
  if (r.driving) rows.push([text("driving"), band(r.driving, span)]);
  if (r.handling) rows.push([text("allHandling"), band(r.handling, span)]);
  if (r.extra) rows.push([text("extra"), band(r.extra, span)]);
  if (r.mileage) rows.push([text("mileage"), band(r.mileage)]);
  const comparison = margin(r, lang);
  return html`<section class="rate-amount">
  <h3>${r.count} ${text(r.count === 1 ? "trip" : "trips")} · ${r.returns} ${text(r.returns === 1 ? "singleBack" : "manyBack")}</h3>
  <p class="caption">${text(r.missing.length ? "timeSoFar" : "time")}</p>
  <p class="price">${r.elapsed ? band(r.elapsed, span) : text("unknown")}</p>
  ${comparison ? html`<p><strong>${comparison}</strong></p>` : null}
  ${r.status === "over" || r.status === "tight" ? U.warning(text(r.status)) : html`<p>${text(r.status)}</p>`}
  ${r.missing.length ? html`<p>${text("openTime")} · ${r.missing.map(text).join(", ")}.</p>` : null}
  ${datalist(rows)}
  ${r.sameReturn ? html`<p>${text("sameReturn")}</p>` : null}
  ${!r.mileage ? html`<p>${text("openMileage")}</p>` : !r.more ? html`<p>${text("openExtraMiles")}</p>` : null}
  <p class="caption">${text("basis")}</p>
  <p class="caption">${text("decisions")} ${text("clearHint")}</p>
  </section>`;
}
const opts = { max: 18, mode: "numeric" };
export function form(language = "en", fd = null) {
  const lang = language === "es" ? "es" : "en";
  const text = (k) => TripWords.say(k, lang);
  const { back, separate } = fd ? visibility(fd) : { back: false, separate: false };
  const value = (key) => fd?.get(key) ?? "";
  const bounds = (key) =>
    pair(
      input(key, text(key), value(key), { ...opts, placeholder: text("low") }),
      input(`${key}High`, `${text(key)} · ${text("highLabel")}`, value(`${key}High`), {
        ...opts,
        placeholder: text("optional"),
      }),
    );
  return {
    title: text("title"),
    label: text("calculate"),
    drive: true,
    temporary: true,
    worksheet: lang,
    body: html`<p>${text("quick")}</p>
    ${input("loads", text("loads"), fd ? value("loads") : "1", { ...opts, required: true, hint: text("countLoads") })}
    ${check("returnAfter", text("returnAfter"), fd?.has("returnAfter"))}
    <p>${text("range")}</p>
    ${group(text("loaded"), html`${bounds("minutes")}${bounds("miles")}${bounds("handling")}`)}
    <div id="drive-back" ${back ? null : "hidden"}>
    <p>${text("returns")}</p>
    ${check("differentReturn", text("differentReturn"), fd?.has("differentReturn"))}
    <div id="drive-separate" ${separate ? null : "hidden"}>${group(text("oneReturn"), html`${bounds("backMinutes")}${bounds("backMiles")}`)}</div>
    </div>
    ${group(text("once"), html`<p>${text("extras")}</p>${bounds("extraMinutes")}${bounds("extraMiles")}`)}
    ${input("available", text("available"), value("available"), { ...opts, hint: text("limitHint") })}
    <div id="drive-result" tabindex="-1" aria-live="polite"></div>`,
  };
}
