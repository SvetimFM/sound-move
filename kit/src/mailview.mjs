import * as Mail from "./mail.mjs";
import * as MailWords from "./mailwords.mjs";
import * as U from "./ui.mjs";
import * as Urgent from "./urgent.mjs";

const { html, button, iconBtn, icon } = U;
export function launch(lang = "en", primary = false) {
  const t = MailWords.text(lang);
  return button(
    "mailOpen",
    lang === "es" ? html`<span lang="es">${t.title}</span>` : primary ? t.shortTitle : t.title,
    primary ? "solid" : "link",
    lang === "es" ? null : "plan",
    "",
    lang,
  );
}
function links(t, ...keys) {
  return html`<div class="mail-links">${keys.map((k) => {
    const site = MailWords.links[k];
    const host = site.split("/")[2];
    return html`<a class="out" href="${site}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer">
    <span>${t[k]}<small>${host}</small></span>${icon("share")}<span class="sr">${t.openSite}</span></a>`;
  })}</div>`;
}
function protection(t) {
  return html`<h3>${t.safeHeading}</h3>
 <p>${t.safeIntro}</p>
 <p class="mail-note">${t.safePhone}</p>
 ${links(t, "acpSite")}
 <h3>${t.usingAcp}</h3>
 <p>${t.protect}</p>
 <p>${t.safeForward}</p>
 ${links(t, "acpMove", "acpGuide")}`;
}
function concern(t) {
  return html`<h3>${t.suspect}</h3>
 <p>${t.independent}</p>
 <p class="mail-note">${t.dispute}</p>
 ${links(t, "manageSite")}
 <p>${t.uncertain}</p>
 ${links(t, "postContact")}
 <h3>${t.suspectBill}</h3>
 <p>${t.issuer}</p>
 ${links(t, "chargeHelp")}
 <p>${t.report}</p>
 ${links(t, "inspectors", "postalWarning")}`;
}
function prompt(s, t, key) {
  const selected = s.answers[key];
  const advice = Mail.guidance(s, key);
  return html`<fieldset class="mail-choices">
 <legend>${t[key]}</legend>
 ${Object.keys(Mail.choices[key]).map((k) => html`<label class="mail-choice"><input type="radio" autocomplete="off" data-choice="${key}" name="mail-${key}" id="mail-${key}-${k}" value="${k}" aria-describedby="mail-answer-${key}-${k}" ${selected === k ? "checked" : ""}><span>${t[k]}</span></label><p class="mail-advice" id="mail-answer-${key}-${k}" ${selected === k ? "" : "hidden"}>${t[Mail.choices[key][k]]}</p>`)}
 <div class="sr" id="mail-response-${key}" role="status" aria-live="polite" aria-atomic="true">${advice ? t[advice] : null}</div>
 </fieldset>`;
}
function post(s, t) {
  return html`<h3>${t.postHeading}</h3>
 <p>${t.notice}</p>
 <p class="mail-note">${t.cost}</p>
 <p>${t.online}</p>
 <p>${t.timing}</p>
 ${links(t, "forwardSite")}
 <h3>${t.already}</h3><p>${t.changed}</p>
 ${links(t, "manageSite")}
 <h3>${t.choiceLead}</h3>
 ${prompt(s, t, "household")}
 ${prompt(s, t, "duration")}
 ${links(t, "guideRules")}`;
}
function senders(s, t) {
  return html`<h3>${t.direct}</h3>
 <p>${t.delivery}</p>
 <p class="caption">${t.temporaryTicks}</p>
 <div class="mail-senders">${MailWords.lists.senders.map(
   (k) => html`<label class="check night-row">
  <input type="checkbox" autocomplete="off" id="mail-sender-${k}" data-sender="${k}" ${s.ticked.has(k) ? "checked" : ""}>
  <span>${t[k]}</span></label>`,
 )}</div>
 <h3>${t.ask}</h3>
 <p class="mail-note">${t.script}</p>`;
}
function agencies(s, t) {
  const selected = s.answers.licensing;
  return html`<h3>${t.localHeading}</h3>
 <p>${t.agencyHint}</p>
 ${prompt(s, t, "licensing")}
 <div id="mail-agencies">${stateLinks(t, selected)}</div>
 <h3>${t.local}</h3>
 <p>${t.voteInfo}</p>
 ${links(t, "countyVote")}
 <p>${t.taxInfo}</p>
 ${links(t, "countyTax")}`;
}
function stateLinks(t, selected) {
  if (!selected || selected === "other") return null;
  return html`<p>${t.vehicles}</p>${links(t, selected === "arriving" ? "arrivingSite" : "licenseSite", "carSite")}`;
}

function tally(s, t, k) {
  return s.marks.has(k) ? t.reviewed : t.openStep;
}
function pending(s, t) {
  if (s.mode !== "saving") return "";
  return `${Mail.changed(s) ? t.change : t.saved} · ${s.marks.size}/3`;
}
function shortcuts(s) {
  const questions =
    s.step === "post" ? ["household", "duration"] : s.step === "records" ? ["licensing"] : [];
  return s.mode === "saving" || s.mode === "temporaryOnly"
    ? [...questions, "reviewMark"]
    : questions;
}
function jumps(s, t) {
  const keys = shortcuts(s);
  if (!keys.length) return null;
  return html`<details class="mail-skip"><summary>${t.jump}</summary>
    ${keys.map((k) => button("mailGo", t[k], "link", null, `to-${k}`))}
  </details>`;
}
function focusStep(s, key, dialog) {
  if (s.help || !shortcuts(s).includes(key)) return;
  const id =
    key === "reviewMark"
      ? `mark-${s.step}`
      : `${key}-${s.answers[key] || Object.keys(Mail.choices[key])[0]}`;
  const control = dialog.querySelector(`#mail-${id}`);
  if (!control) return;
  const menu = dialog.querySelector(".mail-skip");
  if (menu) menu.open = false;
  control.focus({ preventScroll: true });
  control.scrollIntoView?.({ block: "center" });
}
function review(s, t) {
  const editable = s.mode === "saving";
  const showMark = editable || s.mode === "temporaryOnly";
  const { step } = s;
  const next = step === "post" ? "senders" : step === "senders" ? "records" : "";
  return html`<div class="sheet-body" tabindex="0">
 <div class="night-tools">
 ${language(s, t)}
 ${button("mailPrint", t.paper, "link", "print")}
 </div>
 <div class="mail-urgent">${["concern", "safety"].map((k) => html`<button type="button" class="link" data-act="mailGo" id="mail-${k}" data-id="${k}">${t[k]}${icon("arrow")}</button>`)}</div>
 <div class="night-tabs" role="group" aria-label="${t.statusHeading}">
 ${Mail.sections.map(
   (
     k,
   ) => html`<button type="button" data-act="mailGo" id="mail-tab-${k}" data-id="${k}" aria-pressed="${k === step}">
 <span>${t[k]}</span>${!s.whole ? html`<small id="mail-status-${k}">${tally(s, t, k)}</small>` : null}</button>`,
 )}
 </div>
 <p class="night-private">${t.privacy} ${t[s.mode]}</p>
 ${jumps(s, t)}
 ${step === "post" ? post(s, t) : step === "senders" ? senders(s, t) : agencies(s, t)}
 ${
   showMark
     ? html`<div class="mail-mark">
 <label class="check night-row">
 <input type="checkbox" id="mail-mark-${step}" data-review="${step}" autocomplete="off" aria-describedby="mail-unsent" ${s.marks.has(step) ? "checked" : ""}>
 <span>${t[`${step}Check`]}</span>
 </label>
 <p id="mail-unsent" class="caption">${t.unsent} ${t[s.mode]}</p></div>`
     : null
 }
 <p class="caption">${t.outside} ${t.leaving}</p>
 <p class="error" role="alert" tabindex="-1" hidden></p>
 </div>
 <div class="sheet-actions">
 ${
   next
     ? button(
         "mailGo",
         step === "post" ? t.nextSenders : t.nextRecords,
         editable ? "outline" : "solid",
         null,
         next,
       )
     : button("close", t.close, editable ? "plain" : "solid")
 }
 ${
   editable
     ? html`<div class="mail-progress">
 <button type="button" class="solid" id="mail-save" data-act="mailSave" aria-describedby="mail-count" ${Mail.canSave(s) ? "" : "disabled"}>${t[Mail.label(s)]}</button>
 <small id="mail-count" role="status">${pending(s, t)}</small>
 </div>`
     : null
 }
 </div>`;
}
function language(s, t) {
  return button(
    "mailGo",
    html`<span lang="${s.lang === "es" ? "en" : "es"}">${t.switchLanguage}</span>`,
    "link",
    null,
    "language",
  );
}
export function sheet(s) {
  const t = MailWords.text(s.lang);
  const body = html`<div class="sheet-top night-head"><h2 id="sheet-title" tabindex="-1">${s.help ? t[s.help] : t.title}${s.help ? null : html`<span class="sr"> · ${t[s.step]}</span>`}</h2>
 ${Urgent.detour(s.lang)}${iconBtn("close", t.close, "close")}</div>
 <div id="modal" class="night mail-review" role="group" aria-labelledby="sheet-title">
 ${
   s.help
     ? html`<div class="sheet-body" tabindex="0">
 <div class="night-tools">${language(s, t)}</div>
 <p class="caption">${t.leaving} ${t.outside}</p>
 ${s.help === "safety" ? protection(t) : concern(t)}
 <p class="error" role="alert" tabindex="-1" hidden></p>
 </div><div class="sheet-actions">${button("mailGo", t.back, "solid", null, "back")}</div>`
     : review(s, t)
 }
 </div>`;
  return { title: t.title, body, mail: s };
}
export function start(book, lang) {
  return sheet(Mail.start(book, lang));
}
export function permitClose(s, confirm) {
  return !Mail.changed(s) || confirm(MailWords.text(s.lang).confirmExit);
}
export function move(s, key, dialog, show) {
  if (typeof key === "string" && key.startsWith("to-")) return focusStep(s, key.slice(3), dialog);
  const restore = key === "back" ? s.help : "";
  if (!Mail.visit(s, key)) return;
  show(sheet(s));
  if (restore) {
    const target = dialog.querySelector(`#mail-${restore}`);
    target?.focus({ preventScroll: true });
    target?.scrollIntoView?.({ block: "nearest" });
  }
}
export function input(s, el, dialog) {
  if (!dialog.contains(el) || el.disabled) return;
  const { choice, sender, review } = el.dataset ?? {};
  const t = MailWords.text(s.lang);
  if (
    el.type === "radio" &&
    el.checked &&
    el.id === `mail-${choice}-${el.value}` &&
    Mail.answer(s, choice, el.value)
  ) {
    for (const k of Object.keys(Mail.choices[choice])) {
      const reply = dialog.querySelector(`#mail-answer-${choice}-${k}`);
      if (reply) reply.hidden = k !== el.value;
    }
    dialog.querySelector(`#mail-response-${choice}`).textContent = t[Mail.guidance(s, choice)];
    if (choice === "licensing") {
      const region = dialog.querySelector("#mail-agencies");
      if (el.value === "other") region.replaceChildren();
      else U.mount(region, stateLinks(t, el.value));
    }
  } else if (el.type === "checkbox") {
    if (sender && el.id === `mail-sender-${sender}`) Mail.tick(s, sender, el.checked);
    else if (review && el.id === `mail-mark-${review}` && Mail.mark(s, review, el.checked)) {
      dialog.querySelector(`#mail-status-${review}`).textContent = tally(s, t, review);
      const save = dialog.querySelector("#mail-save");
      if (save) {
        save.disabled = !Mail.canSave(s);
        save.textContent = t[Mail.label(s)];
        dialog.querySelector("#mail-count").textContent = pending(s, t);
      }
    }
  }
}
export function paper(lang) {
  const t = MailWords.text(lang),
    list = (keys) => html`<ul>${keys.map((k) => html`<li>${t[k]}</li>`)}</ul>`;
  return html`<section lang="${lang === "es" ? "es" : "en"}" class="night-paper mail-paper">
 <h1>Homer · ${t.paperHeading}</h1><p>${t.paperIntro}</p>
 <h2>${t.post}</h2>${list(MailWords.lists.paperMail)}<p>${t.paperHelp}</p>
 <h2>${t.records}</h2>${list(MailWords.lists.paperRecords)}
 <div class="mail-notes"><h2>${t.paperNotes}</h2><div class="night-lines"></div></div>
 <div class="night-paper-next"><h1>Homer · ${t.direct}</h1>
 <p>${t.paperSenderIntro}</p>${list(MailWords.lists.senders)}
 <p>${t.script}</p><div class="mail-notes"><h2>${t.paperNotes}</h2>
 <div class="night-lines"></div><div class="night-lines"></div></div></div>
 </section>`;
}
