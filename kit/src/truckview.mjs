// The public entry takes no move, including when reached from a private plan.
// Only the in-move entry can prepare a note. The script and note never echo
// what someone typed or include a number to dial.
import * as Arrival from "./truckcheck.mjs";
import * as TT from "./truckwords.mjs";
import * as U from "./ui.mjs";
import * as Urgent from "./urgent.mjs";

const { button, html, group, pair, select, check, warning } = U;
const choices = TT.choices;
const translator = (lang) => (k) => Arrival.text(k, lang === "es");
const options = (key, t, own = false) =>
  Object.fromEntries(
    choices[key].map((k) => [k, t(own && k === "confirmed" ? "verifiedHelpers" : k)]),
  );

function radios(key, t, value, own = false) {
  return group(
    t(key),
    html`<div class="arrival-choices">${Object.entries(options(key, t, own)).map(
      ([k, label]) =>
        html`<label class="check"><input type="radio" name="${key}" value="${k}" ${k === value ? "checked" : ""}><span>${label}</span></label>`,
    )}</div>`,
  );
}
function companies(d, t) {
  if (!d.role) return null;
  const ref = d.reference;
  const names = d.companies;
  const seller =
    d.role === "broker"
      ? "arranging"
      : d.role === "carrier" && ref.hint !== "twoNames"
        ? "carrierSeller"
        : "seller";
  return html`<div class="verify-guide">
 <strong>${t("selected")}</strong>
 ${names.seller ? html`<p>${t(seller)}<br><bdi>${names.seller}</bdi></p>` : null}
 ${names.carrier && (d.role !== "carrier" || ref.hint) ? html`<p>${t("carrier")}<br><bdi>${names.carrier}</bdi></p>` : null}
 ${ref.hint ? html`<p>${t(ref.hint)}</p>` : null}
 <p class="caption">${t(ref.paperName || ref.paperRegistration ? "reviewPrefill" : "noSuggestion")}</p>
 </div>`;
}
function advice(route, t) {
  return t(route === "washington" ? "waAdvice" : route === "interstate" ? "usAdvice" : "askRoute");
}

function details(d, t, f) {
  const field = (k) => html`<label class="field"><span>${t(k)}</span>
 <textarea rows="1" id="f-${k}" name="${k}" autocomplete="off" autocapitalize="off" autocorrect="off" spellcheck="false" maxlength="256">
${f[k]}</textarea></label>`;
  const own = f.vehicle === "ownRental";
  return html`<p>${t("intro")}</p>
 ${d.result.concerns ? warning(t("older")) : null}
 <p class="caption">${t("optional")}</p>
 ${radios("vehicle", t, f.vehicle)}
 <p id="arrival-own" ${own ? "" : "hidden"}>${t("helpers")}</p>
 <div id="arrival-truck" ${own ? "hidden" : ""}>
 ${select("route", t("route"), f.route, options("route", t))}
 <p class="caption" id="arrival-route">${advice(f.route, t)}</p>
 ${d.privateMove ? html`<p class="caption">${t("routeNote")}</p>` : null}
 ${companies(d, t)}
 ${group(
   t("compareTitle"),
   html`<p class="caption">${t("privacy")}</p>
 ${pair(field("paperName"), field("truckName"))}
 <p class="caption">${t("howNumber")}</p>
 ${pair(field("paperRegistration"), field("truckRegistration"))}
 <details ${f.paperUnit || f.truckUnit ? "open" : ""}>
 <summary>${t("units")}</summary>
 <p class="caption">${t("unitHint")}</p>
 ${pair(field("paperUnit"), field("truckUnit"))}
 </details>`,
 )}
 </div>
 ${group(
   t("changes"),
   choices.changes.map((k) => check(k, t(k), f.changes.includes(k))),
 )}
 `;
}
function next(d, t) {
  const r = d.result;
  return html`<ol class="arrival-actions">${r.actions.map((k) => html`<li>${t(k)}</li>`)}</ol>`;
}
function later(d, t) {
  const r = d.result;
  return html`${r.remaining.length ? html`<h3>${t("more")}</h3><ul>${r.remaining.map((k) => html`<li>${t(k)}</li>`)}</ul>` : null}`;
}
function summary(d, t) {
  const r = d.result;
  const f = d.input;
  const context = [f.vehicle, ...f.changes];
  return html`<div class="verify-pairs"><h3>${t("noteAction")}</h3>
 <p>${context.map(t).join(" · ")}</p>
 ${
   r.pairs.length
     ? html`<dl>${["vehicleName", "registration", "unit"].map((label, i) => {
         const value = r.pairs[i];
         return html`<div><dt>${t(label)}</dt><dd class="${["different", "mixed"].includes(value) ? "arrival-diff" : ""}">${t(value)}</dd></div>`;
       })}</dl>`
     : null
 }
 ${r.issues.map((k) => html`<p>${t(k)}</p>`)}
 ${r.gaps ? html`<p>${t("followUp")}</p>` : null}
 <p class="caption">${t("notProof")}</p>
 ${r.previous.length ? html`<h3>${t("earlierTitle")}</h3><p>${r.previous.map(t).join(" ")}</p>` : null}</div>`;
}

function response(d, t) {
  const r = d.result;
  if (r.denied) return warning(t("denial"));
  return html`${r.earlierDenial ? warning(t("earlierDenial")) : null}
 ${r.call ? html`<p>${t(r.call)}</p>` : r.answered ? html`<p>${t("trusted")}</p>` : null}`;
}

function call(d, t, lang) {
  const r = d.result;
  return html`<div id="arrival-next">${next(d, t)}</div>
 ${summary(d, t)}
 <div id="arrival-later">${later(d, t)}</div>
 <div class="verify-script">
 <h3>${t("ask")}</h3>
 <p>${t("call")}</p>
 <p class="arrival-script">“${t(r.script)}”</p>
 ${lang === "es" ? html`<details><summary>${t("englishScript")}</summary><p lang="en" class="arrival-script">“${Arrival.text(r.script)}”</p></details>` : null}
 </div>
 ${check("independent", t("independent"), d.independent)}
 ${radios("office", t, d.office, d.input.vehicle === "ownRental")}
 <div aria-live="polite" aria-atomic="true" id="arrival-reply">${response(d, t)}</div>
 ${d.privateMove ? html`<p id="arrival-nothing" class="caption" ${r.canNote ? "hidden" : ""}>${t("nothing")}</p>` : html`<p class="caption">${t("publicOnly")}</p>`}
 ${button("arrivalReset", t("reset"))}`;
}

function paper(prepared, t) {
  return html`<p>${t("noteDetail")}</p>
 <div class="verify-guide"><h3>${t("context")}</h3><p>${prepared.detail}</p></div>`;
}

function sheet(d, lang, step = 0, f = d.input) {
  const t = translator(lang);
  const prepared = step === 2 ? d.prepare(lang === "es") : null;
  const title = t(["entry", "result", "noteTitle"][step]);
  const label = step === 0 ? t("compare") : null;
  const swap = html`<span lang="${lang === "en" ? "es" : "en"}">${t("language")}</span>`;
  const actions =
    step === 0
      ? U.submit(label)
      : step === 1
        ? html`${button("arrivalBack", t("edit"), "plain")}
 ${d.privateMove ? html`<button data-act="arrivalReview" type="button" class="solid" ${d.result.canNote ? "" : "disabled"}>${t("review")}</button>` : button("close", t("close"), "solid")}`
        : html`${button("arrivalBack", t("back"), "plain")}${button("arrivalSave", t("save"), "solid")}`;
  const body = html`<div class="sheet-top"><h2 id="sheet-title" tabindex="-1">${title}</h2>
 ${Urgent.detour(lang)}${U.iconBtn("close", t("close"), "close")}</div>
 <form id="modal" autocomplete="off" class="verify arrival">
 <div class="sheet-body" tabindex="0">
 <div class="line">${button("contacts", t("help"), "link", null, lang)}${button("arrivalLanguage", swap, "outline small")}</div>
 ${step === 0 ? details(d, t, f) : step === 1 ? call(d, t, lang) : paper(prepared, t)}
 <p class="error" tabindex="-1" role="alert" hidden></p>
 </div>
 <div class="sheet-actions">${actions}</div>
 </form>`;
  return {
    title,
    label,
    temporary: true,
    intake: true,
    arrival: { d, lang, step, prepared },
    body,
  };
}
export function start(book = null, lang = "en") {
  return sheet(new Arrival.TruckCheck(book), lang === "es" ? "es" : "en");
}

function read(fd) {
  return {
    vehicle: fd.get("vehicle"),
    route: fd.get("route"),
    changes: choices.changes.filter((k) => fd.has(k)),
    ...Object.fromEntries(choices.fields.map((k) => [k, fd.get(k) ?? ""])),
  };
}
export function input({ d, lang, step }, el) {
  if (el.type === "radio" && !el.checked) return;
  const form = el.form,
    t = translator(lang);
  if (step === 0) {
    if (el.name === "route") form.querySelector("#arrival-route").textContent = advice(el.value, t);
    if (el.name === "vehicle") {
      const own = el.value === "ownRental";
      form.querySelector("#arrival-truck").hidden = own;
      form.querySelector("#arrival-own").hidden = !own;
    }
    return;
  }
  if (step !== 1 || !["office", "independent"].includes(el.name)) return;
  if (el.name === "office") d.answer(el.value);
  else {
    d.confirmSource(el.checked);
    form.elements.namedItem("office").value = d.office;
  }
  U.mount(form.querySelector("#arrival-next"), next(d, t));
  U.mount(form.querySelector("#arrival-later"), later(d, t));
  U.mount(form.querySelector("#arrival-reply"), response(d, t));
  if (d.privateMove) {
    form.querySelector('[data-act="arrivalReview"]').disabled = !d.result.canNote;
    form.querySelector("#arrival-nothing").hidden = d.result.canNote;
  }
}
export function compare({ d, lang, step }, fd) {
  if (step !== 0) return null;
  const f = read(fd);
  if (choices.fields.some((k) => f[k].length > 256)) throw new Error(translator(lang)("tooLong"));
  d.update(f);
  return sheet(d, lang, 1);
}
export function turn({ d, lang, step }, act, form) {
  switch (act) {
    case "arrivalLanguage":
      return sheet(
        d,
        lang === "es" ? "en" : "es",
        step,
        step === 0 ? read(new FormData(form)) : d.input,
      );
    case "arrivalReset":
      if (step === 1 && window.confirm(translator(lang)("resetTitle"))) {
        d.reset();
        return sheet(d, lang);
      }
      break;
    case "arrivalReview":
      if (step === 1 && d.result.canNote) return sheet(d, lang, 2);
      break;
    case "arrivalBack":
      if (step > 0) return sheet(d, lang, step - 1);
      break;
  }
  return null;
}
export function save({ d, lang, step, prepared }, book) {
  const t = translator(lang);
  if (step !== 2 || !prepared || !book || !d.privateMove) throw new Error(t("stale"));
  const result = prepared.save(book);
  return { ...result, message: t("saved") };
}
