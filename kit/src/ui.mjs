import * as E from "./engine.mjs";
import * as FileWords from "./filewords.mjs";

import * as Markup from "./markup.mjs";

export const html = Markup.html;
export const content = Markup.content;
export const mount = Markup.mount;

// Publish the heading before showModal moves focus. The title belongs to
// the current sheet, including when a second dialog covers an open draft.
export function mountDialog(dialog, view, heading) {
  mount(dialog, view);
  dialog.setAttribute("aria-labelledby", heading);
}
export function clearDialog(dialog) {
  if (dialog.open) dialog.close();
  dialog.removeAttribute("aria-labelledby");
  dialog.replaceChildren();
  dialog.removeAttribute("lang");
}
export const TABS = {
  plan: "Plan",
  movers: "Movers",
  items: "Belongings",
  truck: "Truck",
  money: "Money",
  issues: "Issues",
};
const paths = {
  phone:
    "M7 3H4.5A1.5 1.5 0 0 0 3 4.5C3 14 10 21 19.5 21a1.5 1.5 0 0 0 1.5-1.5v-3L16 14l-2.5 2a14 14 0 0 1-5.5-5.5L10 8 7.5 3Z",
  brand: "M2 11 12 3l10 8v10H2ZM2 11h20M12 11v10M10.6 11v4l1.4-.8 1.4.8v-4",
  plan: "M3 5h18v16H3ZM3 10h18M8 3v4m8-4v4m-8 8 2 2 5-4",
  movers: "M4 3h12v7M4 3v18h7m-4-13h6m-6 4h3m10 3a4 4 0 1 1-8 0 4 4 0 0 1 8 0Zm-1 3 3 3",
  items: "m3 7 9-4 9 4v11l-9 4-9-4ZM3 7l9 4 9-4m-9 4v11M8 5l9 4v4",
  truck:
    "M2 17V5h12v12H8m-6 0h2m10-9h4l4 5v4h-2m-4 0h-2m-6 1a2 2 0 1 1-4 0 2 2 0 0 1 4 0Zm12 0a2 2 0 1 1-4 0 2 2 0 0 1 4 0Z",
  money: "M5 2h14v20l-4-2-3 2-3-2-4 2ZM9 8h6m-6 4h6m-6 4h3",
  issues: "M5 22V3m0 1h14l-3 5 3 5H5",
  lock: "M5 10h14v11H5Zm3 0V7a4 4 0 0 1 8 0v3m-4 5v2",
  open: "M3 18V5h7l3 3h7v3M3 19l3-8h16l-3 8Z",
  save: "M12 2v13m-5-5 5 5 5-5M4 15v5h16v-5",
  share: "M14 4h6v6m-9 3 9-9M9 5H4v15h15v-5",
  arrow: "M3 12h17m-7-7 7 7-7 7",
  plus: "M5 12h14M12 5v14",
  picture: "M4 4h16v16H4zM4 16l5-5 4 4 3-3 4 4M15 8a1.3 1.3 0 1 1-2.6 0A1.3 1.3 0 1 1 15 8Z",
  close: "M5 5l14 14M19 5 5 19",
  check: "M4 12l5 5L20 6",
  edit: "M4 16 17 3l4 4L8 20l-5 1ZM14 6l4 4",
  print: "M7 8V3h10v5M6 17H3V8h18v9h-3M7 14h10v7H7Zm10-3h1",
  help: "M22 12a10 10 0 1 1-20 0 10 10 0 0 1 20 0ZM9 9a3 3 0 1 1 4.5 2.6Q12 12 12 14m0 3v.2",
  file: "M5 3h9l5 5v13H5ZM14 3v6h5M9 13h6m-6 4h6",
  warn: "M12 3 2 21h20ZM12 9v5m0 3v.25",
  tick: "M22 12a10 10 0 1 1-20 0 10 10 0 0 1 20 0Zm-14 0 3 3 5-6",
  time: "M22 12a10 10 0 1 1-20 0 10 10 0 0 1 20 0ZM12 6v6l4 2",
  bin: "M3 6h18M8 6V3h8v3M5 7l1 14h12l1-14m-9 4v6m4-6v6",
  back: "M21 12H4m7-7-7 7 7 7",
  copy: "M8 8h12v13H8Zm-4 8V3h12",
  menu: "M3 6h18M3 12h18M3 18h18",
  search: "M18 10.5a7.5 7.5 0 1 1-15 0a7.5 7.5 0 0 1 15 0Zm-2 5.5 5 5",
  down: "M12 3v17m-7-7 7 7 7-7",
  up: "M12 21V4m-7 7 7-7 7 7",
};
export function icon(key) {
  if (!Object.hasOwn(paths, key)) return null;
  return html`<svg viewBox="0 0 24 24" class="icon" width="21" height="21" aria-hidden="true" focusable="false" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="${paths[key]}"></path></svg>`;
}
export function button(action, label, style = "link", symbol = null, id = "", extra = "") {
  return html`<button type="button" class="${style}" data-act="${action}" data-id="${id}" data-extra="${extra}">${icon(symbol)}${label}</button>`;
}
export const iconBtn = (action, label, symbol, id = "", extra = "") =>
  html`<button type="button" class="plain square" aria-label="${label}" title="${label}" data-act="${action}" data-id="${id}" data-extra="${extra}">${icon(symbol)}</button>`;
export const remove = (key, id, label) => iconBtn("remove", `Remove ${label}`, "bin", id, key);
export const go = (
  key,
  label = key === "transport" ? "Equipment & help" : TABS[key],
  style = "link",
) => button("nav", html`${label}${icon("arrow")}`, style, null, key);
export const submit = (label) =>
  html`<button type="submit" class="solid">${label}${icon("arrow")}</button>`;
export function link(key, label, lang = "en") {
  if (!Object.hasOwn(E.LINKS, key)) return null;
  return html`<a class="out" href="${E.LINKS[key]}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer">${label}${icon("share")}<span class="sr"> (${lang === "es" ? "se abre en otra pestaña" : "opens in another tab"})</span></a>`;
}
export const warning = (message) =>
  html`<div class="warning">${icon("warn")}<span>${message}</span></div>`;
export const empty = (title, detail, action = null) =>
  html`<div class="empty"><h3>${title}</h3><p>${detail}</p>${action}</div>`;
export const section = (title, action = null) =>
  html`<div class="section-head"><h2>${title}</h2>${action}</div>`;
export const head = (title, detail, actions) =>
  html`<div class="page-head"><div><h1 tabindex="-1">${title}</h1><p class="lede">${detail}</p></div><div class="actions">${actions}</div></div>`;
export const group = (title, content) =>
  html`<fieldset><legend>${title}</legend>${content}</fieldset>`;
export function input(name, label, value = "", options = {}) {
  const { type = "text", max = 160, required = false, placeholder = "", hint = "" } = options;
  const attributes = html`name="${name}" id="f-${name}" ${options.list ? html`list="${options.list}"` : null} ${required ? "required" : ""} ${hint ? html`aria-describedby="hint-${name}"` : null}`;
  return html`<label class="field"><span>${label}${required ? html` <span class="required" aria-hidden="true">*</span>` : null}</span>
    ${
      type === "area"
        ? html`<textarea ${attributes}${options.privateText ? html` autocomplete="off" autocorrect="off" autocapitalize="off" spellcheck="false"` : null} maxlength="${max}" rows="3" placeholder="${placeholder}">${value}</textarea>`
        : html`<input ${attributes} value="${value}" type="${type === "money" ? "text" : type}" placeholder="${placeholder}" maxlength="${max}"${options.privateText ? html` autocomplete="off" autocorrect="off" autocapitalize="off" spellcheck="false"` : null}
      ${type === "date" ? html`min="1900-01-01" max="2199-12-31"` : null} ${type === "money" ? html`inputmode="decimal"` : options.mode ? html`inputmode="${options.mode}"` : null}>`
    }
    ${hint ? html`<small id="hint-${name}">${hint}</small>` : null}</label>`;
}
// A cleared date must still contribute an explicit empty value to FormData
// (removing a previous day is different from leaving the field out). WebKit
// can keep an invalid partial date even after value = "". A hidden control
// cannot block validation. Restore the native control when choosing a day.
export function setOptionalDate(input, value, visible = !!value) {
  const field = input.closest(".field");
  field.querySelector(".date-row").hidden = !visible;
  field.querySelector(".date-pick").hidden = visible;
  input.type = visible ? "date" : "hidden";
  input.value = value ?? "";
}
// A single-day record stores the same day at both ends. Starting an edit
// with a duplicate end would leave a hidden second constraint when the first day changes.
export function separateEnd(window) {
  return window && window.latestOn !== window.earliestOn ? window.latestOn : null;
}
export function date(name, label, value, required = false, words = null) {
  if (required) return input(name, label, value, { type: "date", required });
  // Safari's empty native date often looks and sounds like today's date.
  return html`<div class="field">
    <span id="label-${name}">${label}</span>
    <button data-act="date" type="button" class="date-pick" aria-labelledby="label-${name} choose-${name}" ${value ? "hidden" : ""}>
      ${icon("plan")}<span id="choose-${name}">${words?.chooseDate ?? "Choose date"}</span>
    </button>
    <div class="date-row" ${value ? "" : "hidden"}>
      <input aria-labelledby="label-${name}" id="f-${name}" type="${value ? "date" : "hidden"}" name="${name}" value="${value}" min="1900-01-01" max="2199-12-31">
      <button data-act="clearDate" type="button" class="plain square" aria-labelledby="clear-${name} label-${name}"><span class="sr" id="clear-${name}">${words?.clearDate ?? "Clear"}</span>${icon("close")}</button>
    </div>
  </div>`;
}
export const money = (name, label, value, required = false) =>
  input(name, label, E.priceInput(value), { type: "money", max: 16, required, placeholder: "USD" });
export function select(name, label, value, options) {
  return html`<label class="field"><span>${label}</span><select name="${name}" id="f-${name}">${Object.entries(options).map(([k, v]) => html`<option value="${k}" ${k === value ? "selected" : ""}>${v}</option>`)}</select></label>`;
}
export const check = (name, label, on) =>
  html`<label class="check"><input name="${name}" type="checkbox" ${on ? "checked" : ""}><span>${label}</span></label>`;
export const pair = (first, second) => html`<div class="pair">${first}${second}</div>`;
export function locations(p, first = false) {
  const opts = { "": "Unsure", ...Object.fromEntries(E.STATES.map((s) => [s, s])) };
  function stop(key, label, hint) {
    return html`<div class="place">${input(`${key}City`, label, p[`${key}City`], { placeholder: hint, max: first && key === "from" ? 512 : 180 })}${select(`${key}State`, `${label} state`, p[`${key}State`], opts)}</div>`;
  }
  return html`<div class="stops">${stop("from", "From", "City")}${stop("to", "To", "Destination city")}</div>`;
}
export const offerSelect = (b, value) =>
  select("offerId", "Link to an offer", value ?? "", {
    "": "No linked offer",
    ...Object.fromEntries(
      b.offers.filter((o) => o.kind !== "proposed").map((o) => [o.id, E.offerReference(b, o)]),
    ),
  });
function helpLaunchers() {
  return html`<div class="help-entry">
 <button class="plain" type="button" data-act="findHelp" data-id="en" lang="en" aria-label="Find help" aria-haspopup="dialog">${icon("search")}<span><span class="help-long">Find </span>help</span></button>
 <button class="plain" type="button" data-act="findHelp" data-id="es" lang="es" aria-label="Buscar ayuda" aria-haspopup="dialog"><span><span class="help-long">Buscar </span>ayuda</span></button>
 </div>`;
}

const fileLabel = (key, label) => html`<span data-file-label="${key}">${label}</span>`;
export const mast = (b, active, dirty) => html`
  <header><div class="frame mast">
    <div class="identity">${b ? button("nav", html`${icon("brand")}Homer`, "wordmark", null, "plan") : html`<span class="wordmark">${icon("brand")}Homer</span>`}
      <span class="edition">Seattle edition</span></div>
    <div class="tools">
    ${!b ? button("open", fileLabel("open", "Open a copy"), "plain", "open") : button("files", fileLabel("files", "Files"), "plain", "open")}
    ${b ? button("save", html`${fileLabel("save", "Save copy")}${dirty ? html`<span class="sr">${fileLabel("unsaved", " · unsaved changes")}</span>` : null}`, "solid small", "save") : null}
    ${helpLaunchers()}</div>
  </div></header>
  ${b ? html`<nav aria-label="Your move"><div class="frame tabs">${Object.entries(TABS).map(([key, label]) => html`<button type="button" data-act="nav" data-id="${key}" ${active === key ? html`aria-current="page"` : null}>${icon(key)}${label}</button>`)}</div></nav>` : null}
  ${b ? html`<div class="demo" id="download-review" hidden></div>` : null}
  ${b?.demo ? html`<div class="demo"><div class="frame line"><span>Fictional example</span>${button("reset", "Exit example", "link", "close")}</div></div>` : null}`;
export const packets = (t = FileWords.text("en")) => html`
  ${button("packet", "English worksheets (PDF)", "link", "file", "EN")}
  ${button("packet", html`<span lang="es">Guía en español (PDF)</span>`, "link", "file", "ES")}
  ${button("packet", fileLabel("phoneGuide", t("phoneGuide")), "link", "file", "phone")}
  <p class="caption paper-test" data-file-label="paperTest">${t("paperTest")}</p>`;
export const footer = (
  b,
) => html`<footer class="frame line"><span>${icon("lock")}${b ? fileLabel("footerActive", "Kept in this tab. Save a copy before closing.") : fileLabel("footer", "Private to this tab. No sign-in or tracking.")}</span>
  ${b ? button("help", fileLabel("privacy", "Privacy & help")) : html`<div class="actions paper-tools">${button("help", fileLabel("help", "How Homer works"), "link", "help")}${packets()}${button("blank", "Print a blank checklist", "link", "print")}</div>`}</footer>`;
export const datalist = (rows) =>
  html`<dl class="facts">${rows.map(([label, value]) => html`<div><dt>${label}</dt><dd>${value}</dd></div>`)}</dl>`;
export function regulator(p, complaint = false) {
  const r = E.route(p);
  return html`<div class="regulator"><h3>${r.title}</h3><p>${r.help}</p>
    ${r.phone ? html`<p class="phone">${E.SOURCE[r.source]} · <a href="tel:${r.phone}">${r.phone}</a></p>` : null}
    <div class="actions">${link(r.key === "washington" ? "waDirectory" : r.search, "Check the registry")}${link(r.guide, "Moving guide")}${complaint ? link(r.complaint, "Complaint options") : null}</div>
    <p class="caption">Confirm the whole route and who takes custody. A record is only one check. Links open official sites online.</p>
  </div>`;
}
