// The guide and the standalone phone page share their public text and
// contact controls. Neither entry point accepts a move or any form data.
import * as Aid from "./assistance.mjs";
import * as Housing from "./housing.mjs";
import * as U from "./ui.mjs";

export const sheetName = "Rent help - Seattle and King County.pdf";
const { html, icon, button } = U;
const byKey = new Map(Housing.topics.map((row) => [row.key, row]));
const locale = (l) => (l === "es" ? "es" : "en");
const other = (l) => (l === "es" ? "en" : "es");
const text = (items, l) => items[l === "es" ? 1 : 0];
const t = (key, l) => text(Housing.words[key], l);

export function title(id, l) {
  const row = byKey.get(id);
  return row ? text(row.title, l) : t("title", l);
}

export function launch(l) {
  return button("rentHelp", html`<span lang="${l}">${t("title", l)}</span>`, "link", null, l);
}

function number(key, l) {
  const [digits, en, es] = Housing.phones[key];
  const dial =
    digits === "211"
      ? "211"
      : `+${digits.startsWith("1-") ? "" : "1"}${digits.replaceAll("-", "")}`;
  return html`<a class="rent-call" href="tel:${dial}"><span>${l === "es" ? es : en}</span><strong>${digits}</strong></a>`;
}

function link(key, l) {
  const item = Housing.resources[key];
  const untranslated = l === "es" && !item[3];
  const destination = l === "es" && item[3] ? item[3] : item[2];
  return html`<a class="rent-source" href="${destination}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer">
    <span>${text(item, l)}${untranslated ? html` <small>(${t("english", l)})</small>` : null}</span>
    <span class="sr"> (${t("external", l)})</span><span aria-hidden="true">↗</span>
  </a>`;
}

function interpreter(l) {
  return html`<p class="rent-voice">${t("interpreter", l)} <q lang="en">${t("interpreterLine", l)}</q></p>`;
}
function hours(l) {
  return html`<p>${t("phoneHours", l)}</p>${interpreter(l)}`;
}

function publicDetails(row, l) {
  const show211 = row.contacts.includes("referral");
  const links = show211 ? [...row.resources, "hours", "statewide"] : row.resources;
  return html`<div class="rent-details">
    <p class="rent-lead">${text(row.lead, l)}</p>
    ${row.contacts.length ? html`<div class="rent-contacts">${row.contacts.map((c) => number(c, l))}</div>` : null}
    ${show211 ? hours(l) : row.contacts.length ? interpreter(l) : null}
    <div class="rent-script"><h4>${t("script", l)}</h4><q>${text(row.script, l)}</q></div>
    ${row.detail.map((item) => html`<p>${text(item, l)}</p>`)}
    <h4>${t("links", l)}</h4>
    <p class="rent-minor">${t("online", l)}</p>
    <div class="rent-links">${links.map((key) => link(key, l))}</div>
  </div>`;
}

function quickCalls(l, standalone = false) {
  const heading = (key) =>
    standalone ? html`<h2>${title(key, l)}</h2>` : html`<h3>${title(key, l)}</h3>`;
  return html`<div class="rent-now">
    <section>${heading("court")}
      ${number("screening", l)}<p>${t("quick", l)}</p></section>
    <section>${heading("shelter")}
      ${number("family", l)}${number("referral", l)}<p>${t("daily", l)}</p></section>
  </div>`;
}
function alert(l) {
  return html`<p class="rent-danger">${text(Aid.words.danger, l)}</p>`;
}
function foot(l) {
  return html`<div class="rent-foot"><p>${t("note", l)}</p><p>${t("reminder", l)}</p><p>${t("check", l)}</p></div>`;
}
function label(row, l) {
  return html`<span><strong>${text(row.title, l)}</strong><span>${text(row.summary, l)}</span></span>`;
}

export function sheet(lang, topic = "") {
  const l = locale(lang);
  const row = byKey.get(topic);
  const housing = { lang: l, topic: row?.key ?? "" };
  // Large type and short landscape windows can scroll past the header.
  const back = () => button("rentPage", t("all", l), "link", "back", "all");
  const menu = html`
    ${quickCalls(l)}
    <h3>${t("action", l)}</h3><p>${t("purpose", l)} ${t("noData", l)}</p>
    <div class="rent-menu">${Housing.topics.map((item) => button("rentPage", html`${label(item, l)}${icon("arrow")}`, "rent-topic", null, "open", item.key))}</div>
    ${number("backup", l)}${hours(l)}`;
  const detail = row
    ? html`${back()}
    <h3 class="rent-scope">${t(row.scope, l)}</h3>
    ${["notice", "arrears"].includes(topic) ? button("rentPage", t("showCourt", l), "link", "arrow", "open", "court") : null}
    ${publicDetails(row, l)}
    <div>${back()}</div>`
    : null;
  return {
    housing,
    body: html`
  <div class="sheet-top rent-top">
    <h2 id="sheet-title" tabindex="-1">${title(topic, l)}</h2>
    ${button("rentPage", html`<span lang="${other(l)}">${t("language", l)}</span>`, "link", null, "switch")}
    ${U.iconBtn("close", t("close", l), "close")}
  </div>
  <div class="sheet-body rent-hub">
    ${alert(l)}${detail ?? menu}
    <div class="rent-actions">
      ${button("rentPage", t("print", l), "plain", "print", "paper")}
      ${button("rentPage", t("download", l), "link", "file", "download")}
      <p class="rent-minor">${t("sheetHint", l)}</p>
      <p id="rent-saved" role="status"></p>
    </div>
    ${foot(l)}
  </div>`,
  };
}

// "all" and "switch" do not take arguments. Never apply arbitrary
// commands or expose another tool from a navigation parameter.
export function next(state, action, key = "") {
  if (action === "switch" && !key) return sheet(other(state.lang), state.topic);
  if (action === "all" && !key && state.topic) return sheet(state.lang);
  if (
    action === "open" &&
    byKey.has(key) &&
    (!state.topic || (key === "court" && ["notice", "arrears"].includes(state.topic)))
  )
    return sheet(state.lang, key);
  return null;
}

export function downloadNotice(l, ok) {
  return t(ok ? "downloaded" : "sheetMissing", l);
}
export function phone(l, pdf) {
  return html`<article class="rent-hub phone-view" lang="${l}" id="${l}" tabindex="-1">
  <div class="rent-mast"><span>${t("by", l)}</span>
    <a href="#${other(l)}" lang="${other(l)}" hreflang="${other(l)}">${t("language", l)}</a></div>
  <header><div class="rent-scope">${t("area", l)}</div><h1>${t("title", l)}</h1>${alert(l)}</header>
  ${quickCalls(l, true)}
  <section class="rent-index"><h2>${t("action", l)}</h2>
    <p>${t("purpose", l)} ${t("noData", l)}</p>
    ${Housing.topics.map(
      (row) => html`<details>
      <summary>${label(row, l)}</summary>
      <h3 class="rent-scope">${t(row.scope, l)}</h3>${publicDetails(row, l)}
    </details>`,
    )}
  </section>
  <section class="rent-extra"><h2>${t("referral", l)}</h2>
    ${number("referral", l)}${number("backup", l)}${hours(l)}
    ${link("hours", l)}${link("statewide", l)}
  </section>
  <div class="rent-extra rent-download">
    <a href="data:application/pdf;base64,${pdf}" download="${sheetName}">${t("download", l)}</a>
    <p>${t("sheetHint", l)}</p>
  </div>${foot(l)}
  <a class="rent-bottom" lang="${other(l)}" href="#${other(l)}">${t("language", l)}</a>
  </article>`;
}

// Same public handout regardless of language, current question or active
// move. No contact metadata is read back from the live document.
export function paper() {
  return html`<div class="rent-paper">${["en", "es"].map(
    (l) => html`<article class="rent-leaf" lang="${l}">
  <header><span>${t("area", l)}</span><h1>${t("title", l)}</h1>${alert(l)}</header>
  <div class="rent-lines">${Object.entries(Housing.phones).map(([, [phone, en, es]]) => html`<div>${l === "es" ? es : en}<strong>${phone}</strong></div>`)}</div>
  <p>${t("phoneHours", l)} ${t("interpreter", l)} <q lang="en">${t("interpreterLine", l)}</q></p>
  <div class="rent-brief">${Housing.topics.map((row) => html`<section><h2>${text(row.title, l)}</h2><p>${text(row.paper, l)}</p></section>`)}</div>
  <footer><p>${t("note", l)} ${t("check", l)}.</p>
    <strong>Homer</strong> · WashingtonLawHelp.org · WA211.org · KCRHA.org · Seattle.gov · Renting in Seattle
  </footer>
 </article>`,
  )}</div>`;
}
