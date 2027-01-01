import * as Deposit from "./deposit.mjs";
import * as Rental from "./rentaldata.mjs";
import * as RW from "./rentalwords.mjs";
import * as Visit from "./roomvisit.mjs";
import * as U from "./ui.mjs";
import * as Urgent from "./urgent.mjs";
import * as Walk from "./walkthrough.mjs";

const { html, button, icon } = U;
const action = (id, label, style = "link", key = "", symbol = null) =>
  button("visit", label, style, symbol, id, key);
const move = (d, id, text, style = "link") => action(id, d.t(text), style);
const locale = (lang) => (lang === "es" ? "es-US" : "en-US");
const when = (row, lang) =>
  new Intl.DateTimeFormat(locale(lang), { dateStyle: "medium", timeStyle: "medium" }).format(
    new Date(row.occurredAt),
  );
function title(row, lang) {
  const w = row.walk;
  return `${Walk.roomTitle(w, lang)} · ${w.observedOn ?? Walk.text("noDay", lang)}`;
}

export const launch = (b = null, spanish = false) => {
  const count = b?.walks?.length ?? 0;
  const lang = spanish ? "es" : "en";
  return button(
    "walkHome",
    html`<span lang="${lang}">${Walk.text(b ? "walkTitle" : "walkShort", lang)}${count ? ` (${count})` : ""}</span>`,
    "link",
    spanish ? null : "items",
    lang,
  );
};

export const hasDeposit = (d) =>
  d.step === "choose" ||
  (["guide", "review", "saved"].includes(d.step) && d.walk.home === "leaving");
function deposit(d) {
  if (!hasDeposit(d)) return null;
  return html`<div class="deposit-entry"><button id="deposit-open" class="link" type="button" data-act="visit" data-id="deposit">${icon("money")}${Deposit.text("launch", d.lang)}${icon("arrow")}</button>
 <p class="caption">${Deposit.text("summary", d.lang)}</p></div>`;
}
function list(d) {
  const t = (key) => d.t(key);
  return html`<p class="lede">${t("lead")}</p>
 <h3>${t("chooseHome")}</h3><div class="visit-pair">
 ${Rental.choices.home.map((k) => action("home", html`${Walk.label("home", k, d.lang)}${icon("arrow")}`, "outline", k))}
 </div>
 ${deposit(d)}
 <p class="caption">${t("limits")}</p>
 ${!d.privateMove ? html`<p>${t("oneTime")}</p>` : null}
 ${
   d.rows.length
     ? html`<h3>${t("past")}</h3>
 <div class="visit-list">${d.rows.map((row) => action("open", html`<span><strong>${title(row, d.lang)}</strong><small>${Walk.overview(row.walk, d.lang)}</small><small>${t("whenWritten")} ${when(row, d.lang)}</small></span>${icon("arrow")}`, "visit-line", row.id)).reverse()}</div>`
     : null
 }
 <p class="caption">${t("scope")}</p>`;
}

function advice(d) {
  const t = (k) => d.t(k);
  const r = Walk.guidance(d.walk);
  const other = d.lang === "en" ? "es" : "en";
  return html`<h3>${t("steps")}</h3>
 <ol class="arrival-actions">${r.steps.map((k) => html`<li>${t(k)}</li>`)}</ol>
 <div class="verify-guide">
 <strong>${t("say")}</strong><p class="visit-question">${t(r.script)}</p>
 <details><summary>${t("sayOther")}</summary><p class="visit-question" lang="${other}">${Walk.text(r.script, other)}</p></details>
 </div>
 <details><summary>${t("rules")}</summary>
 ${r.context.map((k) => html`<p>${t(k)}</p>`)}
 ${
   r.sources.length
     ? html`<p class="caption">${t("sourceHint")}</p>
 ${r.sources.map((k) => html`<a class="out" href="${RW.links[k]}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer">${t(k)}${icon("share")}<span class="sr">${t("newTab")}</span></a>`)}`
     : null
 }
 </details>`;
}
function choose(d, key, name) {
  const labels = Object.fromEntries(
    Rental.choices[key].map((k) => [k, Walk.label(key, k, d.lang)]),
  );
  return U.select(key, d.t(name), d.walk[key], labels);
}
function guide(d) {
  return html`${d.reusing ? html`<p>${d.t("checkEarlier")}</p>` : null}${choose(d, "region", "locationQuestion")}
 <p class="caption">${d.t("regionHint")}</p>
 ${U.pair(choose(d, "deposit", "holding"), choose(d, "checklist", "sheetStatus"))}
 ${choose(d, "keys", "keyStatus")}
 <section id="visit-advice">${advice(d)}</section>`;
}

function room(d) {
  const t = (k) => d.t(k);
  const w = d.walk;
  const n = Object.fromEntries(Array.from({ length: 40 }, (_, i) => [String(i + 1), i + 1]));
  return html`${U.pair(choose(d, "room", "chooseSpace"), U.select("number", t("whichOne"), String(w.number), n))}
 <p class="caption">${t("roomHint")}</p>
 ${U.date("observedOn", t("dayLabel"), w.observedOn, false, { chooseDate: t("pickDay"), clearDate: t("noDayButton") })}
 <h3>${t("bodyParts")}</h3>
 <p>${t("partHint")}</p>
 <div class="visit-list">
 ${Rental.choices.part.map((part) => {
   const a = w.areas.find((row) => row.part === part);
   return html`<button type="button" data-act="visit" data-id="area" data-extra="${part}" id="part-${part}" class="visit-line">
 <span>${Walk.label("part", part, d.lang)}</span><span class="visit-status ${a?.condition === "concern" ? "flagged" : ""}">${a ? Walk.label("condition", a.condition, d.lang) : t("leftOpen")}</span>${icon("arrow")}</button>`;
 })}</div>`;
}

const detailPrompt = (d) =>
  d.t(
    d.area.condition === "blocked"
      ? "blockLabel"
      : d.area.concerns.includes("other")
        ? "otherLabel"
        : "freeLabel",
  );

function controls(d) {
  const t = (k) => d.t(k);
  const a = d.area;
  const concern = a.condition === "concern";
  return html`${
    concern
      ? U.group(
          t("concernTitle"),
          html`<p class="caption">${t("multiSelect")}</p>
 <div class="arrival-choices">${Rental.choices.concerns.map(
   (k) => html`<label class="check">
 <input type="checkbox" value="${k}" name="concerns" ${a.concerns.includes(k) ? "checked" : ""}>
 <span>${Walk.label("concerns", k, d.lang)}</span></label>`,
 )}</div>`,
        )
      : null
  }
 ${
   concern || a.condition === "blocked"
     ? html`<label class="field"><span id="visit-prompt" aria-live="polite">${detailPrompt(d)}</span>
 <textarea name="detail" id="visit-detail" rows="2" maxlength="300" autocomplete="off" spellcheck="false" autocorrect="off" aria-describedby="visit-private" placeholder="${t("sample")}">
${a.detail}</textarea></label>
 <p class="caption" id="visit-private">${t("privacy")}</p>`
     : null
 }
 ${
   a.condition && a.condition !== "absent"
     ? html`${U.check("hasPhoto", t("photoAsk"), a.hasPhoto)}
 <p class="caption">${t("photoHint")}</p>`
     : null
 }`;
}
function area(d) {
  const a = d.area;
  return html`<p>${Walk.roomTitle(d.walk, d.lang)}</p>
 ${U.group(
   d.t("bodyParts"),
   html`<div class="visit-pair">
 ${Rental.choices.condition.map((k) => html`<button type="button" class="outline" aria-pressed="${String(a.condition === k)}" data-act="visit" data-id="condition" data-extra="${k}" id="saw-${k}">${Walk.label("condition", k, d.lang)}</button>`)}</div>`,
 )}
 <div id="visit-finding">${controls(d)}</div>
 ${d.existing ? move(d, "clear", "areaUndo", "plain") : null}`;
}
function privateFields(w, lang) {
  const t = (k) => Walk.text(k, lang);
  const extra = Walk.answers(w, lang);
  return html`<p class="prose visit-copy" dir="auto">${Walk.report(w, lang, { include: true })}</p>
 <details open><summary>${t("privateAnswers")}</summary>
 <p class="caption">${t("privateCaption")}</p>${U.datalist(extra)}</details>`;
}
export function preview(book) {
  if (!book.walks) return null;
  return html`<h3>Rental walkthroughs (${book.walks.length})</h3>
 <p>${Walk.text("importLimits")} ${Walk.text("limits")}</p>
 ${book.walks.map(
   (row) => html`<details><summary>${title(row, "en")} · ${Walk.overview(row.walk, "en")}</summary>
 <p class="caption">${Walk.text("whenCopied")} · ${when(row, "en")}</p>
 ${privateFields(row.walk, "en")}</details>`,
 )}`;
}
function review(d) {
  const t = (k) => d.t(k);
  const saved = d.step === "saved";
  return html`${saved ? html`<p>${t("whenWritten")} · ${when(d.selected, d.lang)}</p>` : null}
 ${privateFields(d.walk, d.lang)}
 ${saved || d.privateMove ? move(d, "report", "viewReport", "outline") : null}
 ${
   saved
     ? html`<div class="actions">${move(d, "again", "repeatRoom")}${move(d, "remove", "removeVisit", "plain")}</div>
 <p class="caption">${t("removeHint")}</p>`
     : html`<p>${t(!d.privateMove ? "oneTime" : d.rows.length >= Rental.maximum ? "limitReached" : "reviewKit")}</p>`
 }`;
}
function report(d) {
  return html`<p>${d.t("onlyThis")}</p>
 ${d.walk.areas.some((a) => a.detail) ? U.check("includeText", d.t("includeText"), d.include) : null}
 <p class="prose visit-copy" id="visit-copy">${d.report}</p>`;
}
export function paper(d, book) {
  return html`<p class="prose visit-copy" lang="${d.lang}">${d.printed(book)}</p>`;
}
function footer(d) {
  const next = (id, k) => move(d, id, k, "solid");
  const secondary = move(d, "back", d.step === "saved" ? "returnToList" : "backButton", "plain");
  if (d.step === "choose") return button("close", d.t("doneButton"), "plain");
  const primary = {
    guide: next("room", "begin"),
    room: next("review", "previewRoom"),
    area: next("keep", "areaKeep"),
    review: d.privateMove
      ? d.rows.length >= Rental.maximum
        ? null
        : next("save", "saveRoom")
      : next("report", "viewReport"),
    report: next("print", "printRoom"),
    saved: next("another", "anotherRoom"),
  };
  return html`${secondary}${primary[d.step]}`;
}
export function page(d) {
  const t = (k) => d.t(k);
  const title =
    d.step === "area"
      ? Walk.label("part", d.area.part, d.lang)
      : d.step === "guide"
        ? Walk.label("home", d.walk.home, d.lang)
        : t(
            {
              choose: "walkTitle",
              room: "roomScreen",
              review: "reviewTitle",
              saved: "storedTitle",
              report: "reportTitle",
            }[d.step],
          );
  const render = { choose: list, room, guide, area, review, saved: review, report };
  const other = d.lang === "es" ? "en" : "es";
  const body = html`<div class="sheet-top"><h2 id="sheet-title" tabindex="-1">${title}</h2>
 ${Urgent.detour(d.lang)}${U.iconBtn("close", t("closeButton"), "close")}</div>
 <form id="modal" autocomplete="off" class="verify visit">
 <div class="sheet-body" tabindex="0">
 <div class="line visit-switch">
 <span class="caption">${d.demo ? t("demoWarning") : d.step === "room" ? Walk.label("home", d.walk.home, d.lang) : d.step === "choose" || d.selected ? "" : t("notSaved")}</span>
 ${action("language", html`<span lang="${other}">${t("changeLanguage")}</span>`, "link")}
 </div>
 ${d.notice ? html`<p role="status"><strong>${t(d.notice)}</strong></p>` : null}
 ${render[d.step](d)}
 ${d.step === "choose" ? null : deposit(d)}
 <p class="error" tabindex="-1" role="alert" hidden></p>
 </div>
 <div class="sheet-actions">${footer(d)}</div>
 </form>`;
  return { title, temporary: true, intake: true, visit: d, body };
}
export const start = (book, lang) => page(new Visit.RoomVisit(book, lang));
export function input(d, field, dialog) {
  const result = d.input(field.name, field.value, field.checked);
  const error = dialog.querySelector(".error");
  if (error) error.hidden = true;
  if (field.name === "concerns" && d.area?.condition === "concern") {
    dialog.querySelector("#visit-prompt").textContent = detailPrompt(d);
  }
  if (result === "advice") U.mount(dialog.querySelector("#visit-advice"), advice(d));
  else if (result === "copy") dialog.querySelector("#visit-copy").textContent = d.report;
}
