import * as Aid from "./assistance.mjs";
import * as Disposal from "./cleanoutdata.mjs";
import * as CleanView from "./cleanview.mjs";
import * as Markup from "./markup.mjs";
import * as Pack from "./packcheck.mjs";
import * as PackWords from "./packingwords.mjs";

const { html } = Markup;
const from = (lang) => (lang === "es" ? "es" : "en");
const other = (lang) => (lang === "es" ? "en" : "es");
const label = (line, t) =>
  `${t(line.type === "box" ? "box" : "item")} ${String(line.number).padStart(2, "0")}`;

// Temporary index for the current render. Keep neither the matching
// text nor room names, notes, or contents of the wider move.
export function check(items) {
  const result = new Map();
  for (const item of items) {
    if (item.disposition !== "move") continue;
    const reasons = Pack.reasons(item.label);
    if (reasons.length) result.set(item.id, { number: item.number, type: item.type, reasons });
  }
  return result;
}
export function launch(lang = "en", privateList = false) {
  const { t } = Pack.text(lang);
  return html`<button type="button" class="link" data-act="packReview" data-id="${lang}"><span lang="${lang}">${t(privateList ? "title" : "early")}</span></button>`;
}
export function itemPrompt(id, line) {
  if (!line) return null;
  const { t } = Pack.text("en");
  return html`<button type="button" class="link pack-row" data-act="packReview" data-id="en" data-extra="${id}">${line.reasons.includes("urgent") ? "Possible danger" : t("flagged")}<span class="sr"> · ${label(line, t)}</span></button>`;
}
function notice(code) {
  const message =
    code === "es"
      ? "Si hay peligro inmediato, aléjate, avisa a los demás y llama al 911 desde un lugar seguro."
      : "In immediate danger, move away, warn others to stay away and call 911 from safety.";
  return html`<p class="pack-safety">${message}</p>`;
}
function emergency(w) {
  return html`<p class="co-alert"><strong>${w.title("urgent")}.</strong> ${w.advice("urgent")}</p>`;
}
export function summary(index) {
  const urgent = [...index.values()].some((x) => x.reasons.includes("urgent"));
  return html`<section class="pack-intro">
  ${urgent ? html`<div class="co">${emergency(Pack.text("en"))}</div>` : null}
  <h2>Before you pack${index.size ? html`<span class="pack-total"> · ${index.size} ${index.size === 1 ? "line needs" : "lines need"} review</span>` : null}</h2>
  <p class="pack-limit">A name can miss a risk. Check what the mover accepts before sealing a box.</p>
  <div class="actions">${launch("en", true)}${launch("es", true)}</div>
  <div class="actions">${CleanView.launch()}${CleanView.launch("es")}</div>
 </section>`;
}
function link(key, w) {
  return html`<a class="co-out" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer" href="${PackWords.links[key]}">${w.t(key)} <span aria-hidden="true">↗</span><span class="co-sr">${w.t("otherTab")}</span></a>`;
}

function prompt(t) {
  return html`<section class="co-together"><h3>${t("call")}</h3><p class="co-script">“${t("ask")}”</p></section>`;
}

function tags(lines, t, key) {
  const numbers = html`<p class="pack-tags">${lines.map((line) => label(line, t)).join(" · ")}</p>`;
  return lines.length <= 12
    ? numbers
    : html`<details data-pack="tags-${key}"><summary>${t("count")} · ${lines.length}</summary>${numbers}</details>`;
}
function section(w, key, lines, open) {
  const detail = html`<p>${w.advice(key)}</p>
   <div class="co-links">${PackWords.groups[key].links.map((k) => link(k, w))}</div>`;
  if (!open)
    return html`<details data-pack="group-${key}"><summary>${w.title(key)}</summary>${detail}</details>`;
  return html`<section class="pack-reason">
    <h3>${w.title(key)}</h3>
    ${tags(lines, w.t, key)}
    ${detail}
  </section>`;
}

export function sheet(book, lang, id = "") {
  const code = from(lang),
    w = Pack.text(code),
    { t } = w;
  const list = book
    ? check(id ? book.items.filter((item) => item.id === id) : book.items)
    : new Map();
  const active = [...list.values()];
  const selected = Boolean(id) && active.length === 1;
  const title = selected ? `${t("selected")} · ${label(active[0], t)}` : t("title");
  const fullAlert = active.some((row) =>
    row.reasons.some((key) => ["urgent", "power", "chemical", "restricted"].includes(key)),
  );
  const matches = [],
    rest = [];
  for (const group of Object.keys(PackWords.groups)) {
    const lines = active.filter((line) => line.reasons.includes(group));
    if (group === "urgent" && fullAlert) continue;
    if (lines.length) matches.push(section(w, group, lines, true));
    else rest.push(section(w, group, [], false));
  }
  const body = html`<div class="sheet-top co-top pack-top">
   <h2 id="sheet-title" tabindex="-1">${title}</h2>
   <button type="button" class="co-button co-move" data-act="packLanguage"><span lang="${other(code)}">${t("change")}</span></button>
   <button type="button" class="co-button co-move" data-act="close">${t("close")}</button>
  </div>
  <div id="modal" role="group" aria-labelledby="sheet-title">
    <div class="sheet-body co pack-check" tabindex="0">
      ${fullAlert ? emergency(w) : notice(code)}
      ${
        active.some((row) => row.reasons.includes("urgent"))
          ? tags(
              active.filter((row) => row.reasons.includes("urgent")),
              t,
              "urgent",
            )
          : null
      }
      <p>${t("general")}</p>
      ${book ? html`<p class="co-meta">${t("why")} ${t("limitations")}</p>` : null}
      ${book && !active.length ? html`<h3>${t("noMatches")}</h3>` : null}
      ${book && active.length && !selected ? html`<p><strong>${t("count")} · ${active.length}</strong> ${t("pins")}</p>` : null}
      ${matches}
      ${rest.length ? html`<h3>${t(matches.length ? "categories" : "choose")}</h3>${rest}` : null}
      ${prompt(t)}
      <section class="co-together">
       <h3>${t("contacts")}</h3>
       <p>${t("onlyLocal")}</p>
       ${CleanView.launch(code)}
       <p class="co-meta">${t("openInfo")}</p>
       <div class="co-links">${["state", "federal", "spills", "batterySigns"].map((key) => link(key, w))}</div>
      </section>
      <section class="co-together">
       <h3>${code === "es" ? "Copia para imprimir" : "Printable checklist"}</h3>
       <p class="co-meta" id="pack-privacy">${
         code === "es"
           ? "Es una guía general sin nombres ni etiquetas de tu lista. Desactiva los encabezados y pies de página del navegador para ocultar la ruta del archivo."
           : "Prints the same general advice for everyone. No private names or tag numbers. Turn off browser headers and footers to leave out the file path."
       }</p>
       <button type="button" class="co-button co-go" aria-describedby="pack-privacy" data-act="packPrint">${code === "es" ? "Imprimir la guía general" : "Print general checklist"}</button>
      </section>
    </div>
    <div class="sheet-actions co-actions">
     <button type="button" class="co-button co-go" data-act="close">${t("close")}</button>
    </div>
  </div>`;
  return {
    title,
    body,
    temporary: true,
    intake: true,
    packingCheck: { lang: code, id: selected ? id : "" },
  };
}

// Keep only the current position and expanded help topics. Discard these
// when leaving the tool. Rebuild the translated body from local copy.
export function position(dialog, state) {
  return {
    ...state,
    offset: dialog.querySelector(".pack-check").scrollTop,
    topics: [...dialog.querySelectorAll("details[data-pack][open]")].map((x) => x.dataset.pack),
  };
}
export function restore(dialog, state, returning) {
  for (const element of dialog.querySelectorAll("details[data-pack]")) {
    element.open = state.topics.includes(element.dataset.pack);
  }
  const scroller = dialog.querySelector(".pack-check");
  scroller.scrollTop = state.offset;
  if (returning) {
    const trigger = dialog.querySelector('button[data-act="cleanStart"]');
    trigger.focus({ preventScroll: true });
    trigger.scrollIntoView({ block: "nearest" });
  } else {
    dialog.querySelector('button[data-act="packLanguage"]').focus({ preventScroll: true });
  }
}

// A system print shortcut cannot reveal which reminders came from a
// private inventory. Always print the same general checklist.
export function paper(lang) {
  const w = Pack.text(from(lang)),
    { t } = w;
  const entry = (key) =>
    html`<article class="co-answer"><h3>${w.title(key)}</h3><p>${w.advice(key)}</p></article>`;
  return html`<section class="co co-paper pack-paper" lang="${from(lang)}">
  <p class="co-kicker">Homer · ${t("independent")}</p>
  <h2>${t("title")}</h2>
  ${emergency(w)}
  <p>${t("general")}</p>
  ${["chemical", "power", "restricted", "health", "essential"].map(entry)}
  <div class="pack-page">
    <p class="co-kicker">Homer · ${t("independent")}</p>
    <h2>${lang === "es" ? "Lo que requiere un plan aparte" : "What needs a separate plan"}</h2>
  </div>
  ${["valuable", "animal", "plant", "cold"].map(entry)}
  ${prompt(t)}
  <div class="co-together">
    <h3>${t("contacts")}</h3>
    <p>${t("state")} · <strong>${Aid.phones.washington}</strong></p>
    <p>${t("federal")} · <strong>${Aid.phones.interstate}</strong></p>
    <p>${t("returnWaste")} · <strong>${Disposal.phones.county}</strong></p>
    <p class="co-meta">${t("onlyLocal")}</p>
  </div>
 </section>`;
}
