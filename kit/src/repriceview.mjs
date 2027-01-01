import * as Reprice from "./repricing.mjs";
import * as U from "./ui.mjs";

const { html, icon } = U;

export function invitation(lang, live) {
  const t = Reprice.language(lang);
  return live
    ? html`<button type="button" class="outline change-start" data-aid="price">${t("entry")}${icon("arrow")}</button>`
    : html`<p class="caption">${t("waStandard")}</p><p class="caption">${t("usStandard")}</p>`;
}

function script(t, page) {
  return page.script.map(t).join(" ");
}
function answer(t, guide, lang, page) {
  return html`<blockquote>“${script(t, page)}”</blockquote>
    ${lang === "es" ? html`<div class="aid-english"><strong>${guide.show}</strong><p lang="en">“${script(Reprice.language("en"), page)}”</p></div>` : null}
    <p>${t(page.note)}</p>
    <p class="caption">${t("safety")} ${t("hold")}</p>`;
}
function question(t, page) {
  return html`<p>${t(page.note)}</p>
    <div class="change-choices">${page.options.map((pick) => html`<button class="outline" type="button" data-aid="option" data-price="${pick}">${t(pick)}${icon("arrow")}</button>`)}</div>
    ${page.title === "first" ? html`<p class="caption">${t("unsure")}</p>` : null}`;
}

function reference(t, page, guide) {
  return html`<section class="change-evidence">
    <h4>${t("why")}</h4>
    <p class="caption"><span class="sr">${t("heading")}. </span>${page.path.map(t).join(" · ")}</p>
    ${page.notes.map((key) => html`<p>${t(key)}</p>`)}
    <p>${t("record")}</p>
    <p class="caption">${t("scopeNote")}</p>
    ${page.sites.length ? html`<h4>${t("links")}</h4>${page.sites.map((key) => html`<a class="out" href="${Reprice.links[key]}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer">${t(key)}${icon("share")}<span class="sr"> (${guide.external})</span></a>`)}` : null}
    <p class="caption">${t("date")}</p>
  </section>`;
}

// Use the same opaque dialog above an editor. No new tab, location or URL
// state is needed for a question or answer. Regulator links are explicit.
export function panel(lang, guide, page, phones) {
  const t = Reprice.language(lang);
  return html`<div class="sheet-top aid-top">
    <h2 id="truck-title">${t("short")}</h2>
    <button type="button" class="link" lang="${lang === "es" ? "en" : "es"}" data-aid="switch">${lang === "es" ? "English" : "Español"}</button>
    <button type="button" class="plain square" data-aid="close" aria-label="${guide.close}">${icon("close")}</button>
  </div>
  <div class="sheet-body aid-wrap">
    <div class="aid-content change-content" lang="${lang}">
      <strong id="price-danger" class="aid-danger">${guide.danger}</strong>
      ${page.path.length ? html`<div class="change-nav"><button class="link" type="button" data-aid="back">${icon("back")}${t("back")}</button><button type="button" class="link" data-aid="restart">${t("restart")}</button></div>` : null}
      <h3 id="price-question" aria-describedby="price-danger" tabindex="-1">${t(page.title)}</h3>
      ${page.script ? answer(t, guide, lang, page) : question(t, page)}
      <div class="change-nav">
        <button class="link" type="button" data-aid="higher">${icon("back")}${t("returnHelp")}</button>
        <button class="link" type="button" data-aid="held">${t("held")}${icon("arrow")}</button>
      </div>
      ${page.script ? reference(t, page, guide) : null}
      <div class="aid-phones">${phones}</div>
      <p class="caption">${t("personal")}</p>
    </div>
  </div>`;
}
