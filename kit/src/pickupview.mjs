import * as Pickup from "./pickup.mjs";
import * as PickupWords from "./pickupwords.mjs";
import * as U from "./ui.mjs";

const { html, icon } = U;

export function invitation(lang, live) {
  const t = PickupWords.language(lang);
  if (!live) return html`<p>${t("paperHelp")}</p>`;
  return html`<button type="button" class="outline change-start" data-aid="pickup">${t("entry")}${icon("arrow")}</button>`;
}
function script(lang, t, guide, key) {
  return html`<blockquote>“${t(key)}”</blockquote>
 ${lang === "es" ? html`<div class="aid-english"><strong>${guide.show}</strong><p lang="en">“${PickupWords.words[key][0]}”</p></div>` : null}`;
}
function options(t, page) {
  return html`<div class="change-choices">${page.options.map((key) => html`<button class="outline" type="button" data-aid="pickup-choose" data-pickup="${key}">${t(key)}${icon(key === "timing" ? "time" : "arrow")}</button>`)}</div>`;
}
function answer(lang, t, guide, page) {
  return html`<strong class="aid-say">${guide.askOffice}</strong>
    ${script(lang, t, guide, page.script)}
    ${
      page.access
        ? html`<p>${t("deposit")}</p>
        ${options(t, page)}<p class="caption">${t("timingHint")}</p>
        <h4>${t("access")}</h4>
        ${script(lang, t, guide, "accessAsk")}
        <p>${t("curb")}</p>`
        : null
    }
    <p>${t("keep")}</p>
    <h4>${t("toIssue")}</h4>
    <div class="change-choices">
      ${page.issues.map((key) => html`<button type="button" class="outline" data-aid="pickup-issue" data-pickup="${key}">${guide[key]}${icon("arrow")}</button>`)}
    </div>
    <p class="caption">${t("route")}</p>
    <details class="pickup-sources"><summary>${t("sources")}</summary>
        ${Object.entries(PickupWords.links).map(([key, url]) => html`<a class="out" href="${url}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer">${t(key)}${icon("share")}<span class="sr"> (${guide.external})</span></a>`)}
    </details>`;
}

function reading(lang, t, result) {
  return html`<div class="pickup-reading">
    <h4 id="pickup-result" tabindex="-1" aria-describedby="pickup-advice pickup-basis">${Pickup.summary(result, lang)}</h4>
    <p id="pickup-advice">${t(result.advice)}</p>
    <dl>${Pickup.details(result, lang).map(([label, time]) => html`<div><dt>${label}</dt><dd>${time}</dd></div>`)}</dl>
    <p class="caption" id="pickup-basis">${t("estimate")}</p></div>`;
}

function worksheet(lang, t, checked) {
  const errors = checked?.errors ?? [];
  return html`<fieldset class="pickup-fields"><legend>${t("minutes")}</legend>
    ${Pickup.fields.map((key) => {
      const id = `pickup-${key}`;
      const invalid = errors.find((reason) => Pickup.errorsFor[key].includes(reason));
      return html`<div>
        <label for="${id}">${t(key)}</label>
        <p class="caption" id="${id}-hint">${t(`${key}Hint`)}</p>
        <textarea rows="1" id="${id}" data-minutes="${key}" autocomplete="off" inputmode="numeric" autocapitalize="off" spellcheck="false"
          aria-describedby="${id}-hint ${id}-error" aria-invalid="${invalid ? "true" : "false"}"></textarea>
        <p class="pickup-error" id="${id}-error">${invalid ? t(invalid) : null}</p>
      </div>`;
    })}
    <button class="solid" type="button" data-aid="pickup-calculate">${t("compute")}${icon("time")}</button>
    </fieldset>
    <div id="pickup-output">${checked?.result ? reading(lang, t, checked.result) : null}</div>
    <p class="caption">${t("privateTime")}</p>`;
}

export function panel(lang, guide, page, checked, phones) {
  const t = PickupWords.language(lang);
  return html`<div class="sheet-top aid-top">
    <h2 id="truck-title">${t("short")}</h2>
    <button type="button" class="link" lang="${lang === "es" ? "en" : "es"}" data-aid="switch">${lang === "es" ? "English" : "Español"}</button>
    <button type="button" class="plain square" data-aid="close" aria-label="${guide.close}">${icon("close")}</button>
  </div>
  <div class="sheet-body aid-wrap">
    <div class="aid-content change-content change-evidence pickup-plan" lang="${lang}">
      <strong id="pickup-danger" class="aid-danger">${guide.danger}</strong>
      ${
        page.path.length
          ? html`<div class="change-nav">
        <button class="link" type="button" data-aid="pickup-back">${icon("back")}${t("back")}</button>
        <button class="link" type="button" data-aid="pickup-restart">${t("restart")}</button></div>`
          : null
      }
      <h3 id="pickup-question" tabindex="-1" aria-describedby="pickup-danger pickup-note">${t(page.title)}</h3>
      <p id="pickup-note">${t(page.note)}</p>
      ${page.sheet ? worksheet(lang, t, checked) : page.script ? answer(lang, t, guide, page) : options(t, page)}
      <button type="button" class="link pickup-return" data-aid="pickup-return">${icon("back")}${t("toHelp")}</button>
      <div class="aid-phones">${phones}</div>
      <p class="caption">${t("privacy")}</p>
    </div>
  </div>`;
}

// Keep all three entries in the current controls. The HTML never interpolates
// resident input, not even to re-create a pasted newline after translation.
export function bind(root, entries, checked) {
  const fields = Pickup.fields.map((key) => {
    const node = root.querySelector(`#pickup-${key}`);
    if (node) node.value = entries?.[key] ?? "";
    return { node, key, parent: node?.parentElement };
  });
  let showing = !!checked;
  function clearReading() {
    showing = false;
    root.querySelector("#pickup-output")?.replaceChildren();
    for (const { node, key } of fields) {
      node?.setAttribute("aria-invalid", "false");
      root.querySelector(`#pickup-${key}-error`)?.replaceChildren();
    }
  }
  return {
    read(available) {
      const next = {};
      for (const { node, parent, key } of fields) {
        if (
          !node ||
          root.querySelector(`#pickup-${key}`) !== node ||
          node.dataset.minutes !== key ||
          node.parentElement !== parent ||
          node.readOnly ||
          !available(node) ||
          typeof node.value !== "string"
        ) {
          clearReading();
          return null;
        }
        next[key] = node.value;
      }
      return next;
    },
    reviewed() {
      return showing && fields.every(({ key, node }) => node?.value === entries?.[key]);
    },
    changed(target) {
      if (!fields.some(({ node }) => node && target === node)) return false;
      clearReading();
      return true;
    },
    clear() {
      clearReading();
      for (const { node } of fields) if (node) node.value = "";
    },
  };
}
export function focus(checked) {
  if (checked?.result) return "#pickup-result";
  const problem = checked?.errors[0];
  if (problem) return `#pickup-${Pickup.fields.find((k) => Pickup.errorsFor[k].includes(problem))}`;
  return "#pickup-question";
}
