// Only a mode, language and known checklist keys can move to another page.
// The temporary excerpt stays in its own element until it is cleared.
import * as G from "./cautions.mjs";
import * as PayWords from "./paywords.mjs";
import * as U from "./ui.mjs";

const { html, icon } = U;
const other = (lang) => (lang === "es" ? "en" : "es");
const label = (row, lang) => (lang === "es" ? row.nameES : row.name);
const hint = (row, lang) => (lang === "es" ? row.actionES : row.action);

export function start(lang, recovery = false) {
  return { lang: lang === "es" ? "es" : "en", recovery: !!recovery, selected: [], expanded: [] };
}

export function clearText(root, publicHelp = false) {
  const field = root.querySelector(publicHelp ? "#aid-phrase" : "#phrase");
  if (field) field.value = "";
}

function picked(root) {
  return G.TOPICS.filter(
    ({ key }) => root.querySelector(`[name="topic-${key}"]`)?.checked === true,
  ).map(({ key }) => key);
}

function opened(root) {
  const keys = [...G.RECOVERY.map(({ key }) => key), ...PayWords.extra];
  return keys.filter((key) => root.querySelector(`details[data-pay-step="${key}"]`)?.open === true);
}

export function translate(root, page, publicHelp = false) {
  clearText(root, publicHelp);
  return {
    ...start(other(page.lang), page.recovery),
    expanded: page.recovery ? opened(root) : [],
    selected: page.recovery ? [] : picked(root),
    matches: page.matches,
  };
}

export function scan(root, page, publicHelp = false) {
  if (page.recovery) return null;
  const field = root.querySelector(publicHelp ? "#aid-phrase" : "#phrase");
  if (!field) return null;
  const excerpt = field.value;
  field.value = "";
  return { ...start(page.lang), selected: picked(root), matches: G.topicsIn(excerpt) };
}

export function choices(matches, checked = [], lang = "en") {
  const t = PayWords.language(lang);
  const first = new Set(matches ?? []);
  const order = G.TOPICS.slice().sort(
    (a, b) => Number(first.has(b.key)) - Number(first.has(a.key)),
  );
  const note =
    matches === undefined
      ? null
      : matches === null
        ? t("tooLong")
        : matches.length
          ? t("limits")
          : t("none");
  return html`${note ? U.warning(note) : null}
    ${order.map(
      (row) => html`<div class="pay-option">
    ${U.check(`topic-${row.key}`, html`${first.has(row.key) ? html`<small>${t("marked")}</small>` : null}${label(row, lang)}`, checked.includes(row.key))}
    <p>${hint(row, lang)}</p></div>`,
    )}`;
}

export function ask(lang, key) {
  const t = PayWords.language(lang);
  return html`<blockquote>${t(key)}</blockquote>
    ${lang === "es" ? html`<div class="aid-english"><strong>${t("show")}</strong><p lang="en">${PayWords.words[key][0]}</p></div>` : null}`;
}

function references(lang, recovery) {
  const t = PayWords.language(lang);
  const keys = recovery ? PayWords.afterLinks : PayWords.beforeLinks;
  return html`<p class="caption">${t("online")}</p>
    <div class="references">${keys.map((key) => U.link(PayWords.reference(key, lang), t(key), lang))}</div>`;
}

function methods(lang, expanded, live) {
  const t = PayWords.language(lang);
  const step = (key, title, action) =>
    live
      ? html`<details data-pay-step="${key}" ${expanded.includes(key) ? "open" : ""}><summary>${title}</summary><p>${action}</p></details>`
      : html`<p class="pay-step"><strong>${title}</strong> · ${action}</p>`;
  return html`<h3>${t("what")}</h3>
    ${G.RECOVERY.map((row) => step(row.key, label(row, lang), hint(row, lang)))}
    ${U.warning(t("preserve"))}
    <h3>${t("also")}</h3>
    ${PayWords.extra.map((key) => step(key, t(key), t(`${key}Step`)))}`;
}

function localButton(name, text) {
  return html`<button type="button" class="outline" data-aid="${name}">${text}</button>`;
}

function excerpt(lang, publicHelp) {
  const t = PayWords.language(lang);
  const field = publicHelp ? "aid-phrase" : "phrase";
  return html`<details class="phrase-check">
    <summary>${t("reviewWords")}</summary>
    <p class="caption" id="${field}-note">${t("read")} ${t("clears")}</p>
    <label class="field"><span>${t("excerpt")}</span>
      <textarea rows="2" id="${field}" spellcheck="false" autocapitalize="off" autocorrect="off" autocomplete="off" aria-describedby="${field}-note"></textarea>
    </label>
    ${publicHelp ? localButton("pay-read", t("check")) : U.button("readWords", t("check"), "outline")}
  </details>`;
}

// An urgent detour never accepts an offer, access to a form or a household.
// The private caller supplies already-rendered context and a task button.
export function content(page, { context = null, change = null, editing = false } = {}) {
  const { lang, recovery } = page;
  const t = PayWords.language(lang);
  const publicHelp = change === null;
  return html`<div class="payment-review" lang="${lang}">
    <p>${t(recovery ? "sent" : "first")}</p>
    <p><strong>${t(recovery ? "truth" : "codeWarning")}</strong></p>
    ${change ?? localButton("pay-task", t(recovery ? "switchRequest" : "switchSent"))}
    ${
      recovery
        ? html`<h3>${t("provider")}</h3>${ask(lang, "request")}${methods(lang, page.expanded, true)}`
        : html`${context ?? html`<h3>${t("office")}</h3>${ask(lang, "verify")}`}
      ${editing ? null : excerpt(lang, publicHelp)}
      <h3>${t("here")}</h3><p class="caption">${t("choose")}</p>
      <div id="${publicHelp ? "aid-word-review" : "word-review"}" class="word-review" tabindex="-1">
        ${choices(page.matches, page.selected, lang)}
      </div>`
    }
    ${references(lang, recovery)}
    <p class="caption">${t("privacy")}</p>
  </div>`;
}

export function invitation(lang, key) {
  const t = PayWords.language(lang);
  return localButton(`pay-${key}`, t(key === "sent" ? "sentEntry" : "pressureEntry"));
}

export function panel(page, guide, editing) {
  const { lang, recovery } = page;
  const t = PayWords.language(lang);
  return html`<div class="sheet-top aid-top">
    <h2 id="truck-title" tabindex="-1">${t(recovery ? "after" : "before")}</h2>
    <button type="button" class="link" lang="${other(lang)}" data-aid="switch">${t("language")}</button>
    <button type="button" class="plain square" data-aid="close" aria-label="${guide.close}">${icon("close")}</button>
  </div>
  <div class="sheet-body" tabindex="0" role="region" aria-labelledby="truck-title">
    <div class="actions payment-nav">
      <button type="button" class="link" data-aid="pay-back">${icon("back")}${t("returnHelp")}</button>
      <button type="button" class="link" data-aid="pay-held">${t("held")}${icon("arrow")}</button>
    </div>
    ${content(page, { editing })}
    <div class="actions">
      <button type="button" class="outline" data-aid="pay-print">${icon("print")}${t("print")}</button>
      <button type="button" class="plain" data-aid="close">${editing ? guide.returnToWork : t("finish")}</button>
    </div>
  </div>`;
}

export function fallback(lang) {
  // The unenhanced page already contains the phone numbers, call scripts
  // and FTC link. No inputs, print actions or active checklist controls.
  return methods(lang, [], false);
}

export function paper(lang) {
  // The printed content has no way to receive or discover the open move.
  const t = PayWords.language(lang);
  return html`<article lang="${lang}" class="aid-print payment-paper">
    <h1>Homer · ${t("helpTitle")}</h1>
    <p>${t("privatePrint")}</p>
    <h2>${t("after")}</h2>
    <p>${t("sent")}</p><p>${t("truth")}</p>
    ${ask(lang, "request")}
    ${fallback(lang)}
    <p>${
      lang === "es"
        ? "consumidor.ftc.gov · RobodeIdentidad.gov · ReporteFraude.ftc.gov"
        : "consumer.ftc.gov · IdentityTheft.gov · ReportFraud.ftc.gov"
    }</p>
    <h2 class="pay-before">${t("before")}</h2>
    <p>${t("first")}</p><p>${t("codeWarning")}</p>
    ${ask(lang, "verify")}
    ${G.TOPICS.map((row) => html`<p class="pay-step"><strong>${label(row, lang)}</strong> · ${hint(row, lang)}</p>`)}
    <p>utc.wa.gov · fmcsa.dot.gov/protect-your-move</p>
  </article>`;
}
