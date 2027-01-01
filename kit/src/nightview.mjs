import * as NightWords from "./nightwords.mjs";
import * as Overnight from "./overnight.mjs";
import * as U from "./ui.mjs";
import * as Urgent from "./urgent.mjs";

const { html, button, iconBtn, icon } = U;
const { lists } = NightWords;
const methodNames = {
  unknown: "pickUnknown",
  professional: "pickMover",
  self_move: "pickSelf",
  rental: "pickRent",
  container: "pickBox",
};
const langCode = (s) => (s.lang === "es" ? "en" : "es");
export function launch(lang = "en", step = "", primary = false) {
  const t = NightWords.text(lang);
  return button(
    "essentials",
    lang === "es" ? html`<span lang="es">${t.entry}</span>` : t.entry,
    primary ? "solid" : "link",
    lang === "es" ? null : "items",
    step,
    lang,
  );
}
function summary(s, t, step) {
  const { done, total } = Overnight.counts(s, step);
  return `${done} ${t.count} ${total}`;
}
function row(s, t, key, room) {
  return html`<label class="check night-row"><input id="night-${key}" type="checkbox" data-night="${key}" autocomplete="off" ${s.checked.has(key) ? "checked" : ""}><span>${room ? html`<bdi>${room}</bdi>` : t[key]}</span></label>`;
}
function rooms(s, t) {
  if (!s.rooms.length) return null;
  const chunk = Overnight.roomPage(s);
  const start = s.page * Overnight.pageSize + 1;
  const end = start + chunk.length - 1;
  return html`<section class="night-rooms" aria-labelledby="night-rooms">
  <h3 tabindex="-1" id="night-rooms">${t.rooms}</h3>
  <p>${t.roomsHint}</p>
  ${s.rooms.length > Overnight.pageSize ? html`<p class="caption">${t.pages} · ${start}–${end} ${t.count} ${s.rooms.length}</p>` : null}
  ${chunk.map(({ key, room }) => row(s, t, key, room))}
  <div class="actions">${s.page ? button("nightStep", t.previous, "outline", null, "prev") : null}
  ${end < s.rooms.length ? button("nightStep", t.next, "outline", null, "next") : null}</div>
 </section>`;
}
function transport(s, t) {
  if (s.token) return null;
  return html`<label for="night-method">${t.methodLabel}</label>
 <select id="night-method" autocomplete="off">${Object.entries(methodNames).map(([key, word]) => html`<option value="${key}" ${key === s.method ? "selected" : ""}>${t[word]}</option>`)}</select>`;
}
function link(t, key) {
  return html`<a class="out" href="${NightWords.links[key]}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer">${t[key]}${icon("share")}<span class="sr"> (${t.opens})</span></a>`;
}
function papers(s, t) {
  if (s.method !== "professional") return null;
  const wa = s.route === "washington",
    us = s.route === "interstate";
  return html`<div class="night-law">
 <p>${wa ? t.washington : us ? t.interstate : t.unsure} ${wa || us ? t.route : null}</p>
 ${wa || us ? html`<details><summary>${t.about}</summary>${(wa ? ["stateEstimate", "stateGuide"] : ["federal"]).map((k) => link(t, k))}</details>` : null}</div>`;
}
function gap(s, t) {
  const g = s.gap;
  const details =
    g.key === "openDays" ? t.openNote : g.key === "checkDays" ? t.conflictNote : t.basis;
  const date = (day) =>
    new Intl.DateTimeFormat(s.lang === "es" ? "es-US" : "en-US", {
      dateStyle: "medium",
      timeZone: "UTC",
    }).format(new Date(day));
  return html`<div class="night-basis ${g.key === "checkDays" ? "caution" : ""}">
 <strong>${t[g.key].replace("#", String(g.nights))}</strong>
 ${g.first ? html`<span>${date(g.first)}${g.first !== g.last ? ` – ${date(g.last)}` : ""}</span>` : null}
 <p>${details}</p></div>`;
}
function load(s, t) {
  if (!s.counts || s.step === "bag") return null;
  const fields =
    s.step === "leave"
      ? ["pending", "kept", "conflict"]
      : ["waiting", "reported", "kept", "conflict"];
  return html`<section class="night-truck"><h3>${t.truck}</h3>
 <dl>${fields.filter((key) => key !== "conflict" || s.counts.conflict).map((key) => html`<div><dt>${t[key]}</dt><dd>${s.counts[key]}</dd></div>`)}</dl>
 <p>${t.truckNote}</p></section>`;
}
function privacy(s, t) {
  if (s.reminder === "none") return t.temporary;
  return s.reminder === "done" ? t.already : t.clear;
}
export function sheet(s) {
  const { step, lang } = s,
    t = NightWords.text(lang);
  const { done, total } = Overnight.counts(s);
  const body = html`<div class="sheet-top night-head">
 <h2 id="sheet-title" tabindex="-1">${t.title}<span class="sr"> · ${t[step]}</span></h2>
 ${Urgent.detour(lang)}${iconBtn("close", t.close, "close")}</div>
 <div id="modal" class="night" role="group" aria-labelledby="sheet-title">
  <div class="sheet-body" tabindex="0">
   <div class="night-tools">${button("nightStep", html`<span lang="${langCode(s)}">${t.lang}</span>`, "link", null, "lang")}
   ${button("nightPrint", t.print, "link", "print")}</div>
   <div role="group" aria-label="${t.entry}" class="night-tabs">
   ${Overnight.steps.map(
     (
       k,
     ) => html`<button type="button" data-act="nightStep" data-id="${k}" aria-pressed="${step === k}">
    <span>${t[k]}</span><small id="night-tally-${k}">${summary(s, t, k)}</small></button>`,
   )}
   </div>
   <p class="night-private">${privacy(s, t)}</p>
   ${step !== "leave" ? gap(s, t) : null}
   <p>${t[`${step}Lead`]}</p>
   <div class="night-count"><span aria-live="polite" aria-atomic="true" id="night-count">${done === total ? t.done : `${t.checks} · ${summary(s, t, step)}`}</span>
   <button class="link" data-act="nightStep" data-id="jump" id="night-jump" type="button" ${done === total ? "hidden" : ""}>${t.jump}</button></div>
   ${step === "leave" ? [transport(s, t), lists[s.method].map((k) => row(s, t, k)), papers(s, t)] : null}
   ${lists[step].map((k) => row(s, t, k))}
   ${step === "leave" ? rooms(s, t) : null}
   ${load(s, t)}
   ${
     step === "bag" && s.reminder === "open"
       ? html`<div class="night-save">
    <p id="night-purpose">${t.separate}</p>
    <button type="button" class="solid" id="night-finish" data-act="nightFinish" aria-describedby="night-purpose" ${Overnight.ready(s) ? "" : "disabled"}>${t.save}</button></div>`
       : null
   }
   <p class="error" tabindex="-1" role="alert" hidden></p>
   ${button("contacts", t.urgent, "link", "phone", lang)}
  </div>
  <div class="sheet-actions">${step === "bag" ? button("nightStep", t.leave, "outline", null, "leave") : button("nightStep", t.bag, "plain", null, "bag")}
   ${step === "night" ? button("close", t.close, "solid") : button("nightStep", t.night, "solid", null, "night")}</div>
 </div>`;
  return { night: s, title: t.title, body };
}
export function start(b, lang, step) {
  return sheet(Overnight.start(b, lang, step));
}
export function focus(dialog, id) {
  const node = dialog.querySelector(id);
  if (node) {
    node.focus({ preventScroll: true });
    node.scrollIntoView?.({ block: "nearest" });
  }
}
export function input(s, el, dialog, show) {
  if (el.id === "night-method") {
    if (s.step === "leave" && Overnight.select(s, el.value)) {
      show(sheet(s));
      focus(dialog, "#night-method");
    }
    return;
  }
  const key = el.dataset?.night;
  if (
    !dialog.contains(el) ||
    el.type !== "checkbox" ||
    el.id !== `night-${key}` ||
    !Overnight.set(s, key, el.checked)
  )
    return;
  const t = NightWords.text(s.lang),
    { done, total } = Overnight.counts(s);
  const label = summary(s, t, s.step);
  dialog.querySelector(`#night-tally-${s.step}`).textContent = label;
  dialog.querySelector("#night-count").textContent =
    done === total ? t.done : `${t.checks} · ${label}`;
  dialog.querySelector("#night-jump").hidden = done === total;
  const save = dialog.querySelector("#night-finish");
  if (save) save.disabled = !Overnight.ready(s);
  dialog.querySelector(".error").hidden = true;
}
export function move(s, target, dialog, show) {
  const key = Overnight.hop(s, target);
  show(sheet(s));
  if (key) focus(dialog, `#night-${key}`);
  else if (target === "prev" || target === "next") focus(dialog, "#night-rooms");
}
export function paper(lang) {
  const t = NightWords.text(lang);
  const checks = (keys) => html`<ul>${keys.map((k) => html`<li>${t[k]}</li>`)}</ul>`;
  return html`<section class="night-paper" lang="${lang === "es" ? "es" : "en"}">
  <h1>Homer · ${t.entry}</h1>
  <p>${t.paperIntro}</p>
  <h2>${t.bag}</h2>${checks(lists.bag)}
  <h2>${t.night}</h2>${checks(lists.night)}
  <p>${t.paperBackup}</p><div class="night-lines"></div>
  <div class="night-paper-next"><h1>Homer · ${t.leave}</h1>
  <h2>${t.paperTransport}</h2>
  ${checks([...lists.professional, ...lists.rental, ...lists.self_move, ...lists.container])}
  <h2>${t.paperLast}</h2>${checks(lists.leave)}
  <p>${t.paperRooms}</p><div class="night-lines"></div></div>
 </section>`;
}
