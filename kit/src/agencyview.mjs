import * as Agency from "./agency.mjs";
import * as Aid from "./assistance.mjs";
import * as CallWords from "./callwords.mjs";
import * as E from "./engine.mjs";
import * as U from "./ui.mjs";
import * as Urgent from "./urgent.mjs";

const { html } = U;

class Session {
  #id;
  #key;
  constructor(book, id, call) {
    this.#id = id;
    this.#key = Agency.sourceKey(book, id);
    this.call = call;
  }
  current(book) {
    return this.#key !== null && this.#key === Agency.sourceKey(book, this.#id);
  }
}
export function open(book, id, lang = "en") {
  const call = Agency.fromReport(book, id);
  return call ? sheet(new Session(book, id, call), lang === "es" ? "es" : "en") : null;
}

function money(call, t) {
  if (!call.hasAmounts) return null;
  return html`<button type="button" id="agency-toggle" class="outline" data-act="agencyFigures"
     aria-expanded="${String(call.disclosed)}" aria-controls="agency-numbers">${t(call.disclosed ? "hideMoney" : "showMoney")}</button>
    <div id="agency-numbers" ${call.disclosed ? "" : "hidden"}>
      ${call.disclosed ? html`<p class="caption">${t("amounts")}</p>${U.datalist(call.figures.map(({ label, cents }) => [t(label), E.dollars(cents)]))}` : null}
    </div>`;
}

function sheet(session, lang, target = "#sheet-title") {
  const { call } = session;
  const es = lang === "es";
  const t = (key) => (CallWords.words[key] ?? Aid.words[key])[es ? 1 : 0];
  const { line, question, links } = Agency.contact(call);
  const swap = es ? html`<span lang="en">English</span>` : html`<span lang="es">Español</span>`;
  const agency = { session, lang, target };
  const body = html`<div class="sheet-top"><h2 id="sheet-title" tabindex="-1">${t("title")}</h2>
    ${U.iconBtn("close", t("hide"), "close")}</div>
    <div id="modal" class="agency-call">
    <div class="sheet-body aid-content" lang="${lang}">
      <div class="agency-head"><strong class="aid-danger">${t("danger")}</strong>${U.button("agencyLanguage", swap, "outline small")}</div>
      <h3>${t("first")}</h3>
      <p>${t(call.route)}</p>
      ${Urgent.phoneFor(lang, line)}
      <p lang="en">${t("interpret")}</p>
      <blockquote>“${t("speaker")}”</blockquote>
      <p class="caption">${t("onlyHere")}</p>
      <section class="agency-note">
        <h3>${t("recorded")}</h3>
        ${call.notes.map((key) => html`<p><strong>${t(key)}</strong></p>`)}
        <p>${t("checkNow")}</p><p>${t("incidentDay")}</p>
        <p>${t(call.parties)}</p>
        ${money(call, t)}
      </section>
      <fieldset>
        <legend>${t("originals")}</legend>
        <p>${t("papers")}</p><p>${t(question)}</p>
        ${call.refusalQuestions ? html`<p>${t("conditional")}</p>` : null}
        ${call.papers.map((key) => html`<label class="check"><input type="checkbox" data-paper="${key}" id="agency-${key}" autocomplete="off" ${call.checked(key) ? "checked" : ""}><span>${t(key)}</span></label>`)}
        <button type="button" class="link" data-act="agencyClear" id="agency-clear" ${call.papers.some((k) => call.checked(k)) ? "" : "disabled"}>${t("reset")}</button>
      </fieldset>
      <h3>${t("end")}</h3>
      <blockquote>“${t("finalQuestion")}”</blockquote>
      <p>${t("nextContact")}</p><p>${t("noPromise")}</p>
      ${
        links.length
          ? html`<h3>${t("online")}</h3><p class="caption">${t("posted")}</p>
        ${links.map((k) => U.link(k, t(k), lang))}
        ${line === "interstate" ? html`<a class="out" href="${CallWords.links.federalQuestions}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer">${t("federalQuestions")}${U.icon("share")}<span class="sr"> (${t("external")})</span></a>` : null}`
          : null
      }
    </div>
    <div class="sheet-actions">${U.button("close", t("hide"), "solid")}</div></div>`;
  return { title: t("title"), temporary: true, body, agency };
}

export function advance({ session, lang }, action) {
  const { call } = session;
  if (action === "agencyLanguage") return sheet(session, lang === "es" ? "en" : "es");
  if (action === "agencyClear") {
    call.clearPapers();
    return sheet(session, lang, `#agency-${call.papers[0]}`);
  }
  if (action === "agencyFigures" && call.hasAmounts) {
    call.showAmounts(!call.disclosed);
    return sheet(session, lang, "#agency-toggle");
  }
  return null;
}
export function conceal({ session, lang }, book) {
  session.call.conceal();
  return session.current(book) ? sheet(session, lang) : null;
}
export function focus(dialog, view) {
  const { target } = view.agency;
  const el = dialog.querySelector(target);
  el?.focus({ preventScroll: true });
  if (target !== "#sheet-title") el?.scrollIntoView({ block: "center" });
}

// Bind each direct action to the screen on which it was issued, including
// a paper that appears in the same position on a second report.
export class Controls {
  #hosts = new WeakMap();
  #issued = new WeakMap();
  release(host) {
    this.#hosts.delete(host);
  }
  attach(host, book, view) {
    this.release(host);
    if (!book?.deliveryReports || (view && !view.agency)) return;
    const stamp = {};
    this.#hosts.set(host, { book, view, stamp });
    const selector = view ? "button[data-act],input[data-paper]" : 'button[data-act="agencyOpen"]';
    for (const el of host.querySelectorAll(selector)) {
      const { act, id, extra, paper } = el.dataset;
      this.#issued.set(el, { stamp, act, id, extra, paper, type: el.type });
    }
  }
  guards(el, view) {
    return !!view?.agency || this.#issued.has(el) || el.dataset?.act?.startsWith("agency");
  }
  current(host, book, view, el) {
    const owner = this.#hosts.get(host),
      saved = this.#issued.get(el);
    return (
      !!owner &&
      !!saved &&
      owner.stamp === saved.stamp &&
      owner.book === book &&
      owner.view === view &&
      (!view || view.agency.session.current(book)) &&
      host.contains(el) &&
      saved.act === el.dataset.act &&
      saved.id === el.dataset.id &&
      saved.extra === el.dataset.extra &&
      saved.paper === el.dataset.paper &&
      saved.type === el.type
    );
  }
  input(host, book, view, el) {
    if (!view?.agency || !this.current(host, book, view, el) || el.type !== "checkbox") return;
    const call = view.agency.session.call;
    call.mark(el.dataset.paper, el.checked);
    host.querySelector("#agency-clear").disabled = !call.papers.some((k) => call.checked(k));
  }
}
