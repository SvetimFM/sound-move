import * as U from "./ui.mjs";
import * as Wgt from "./weight.mjs";
import * as WeightFlow from "./weightflow.mjs";
import * as Wt from "./weightwords.mjs";

const { html, button, check } = U;
const action = (id, label, extra = "", style = "link") =>
  button("weightStep", label, style, null, id, extra);
const control = (id, label, primary = false) =>
  action(id, label, "", primary ? "co-button co-go" : "co-button co-move");
const paragraphs = (keys, w) => keys.map((k) => html`<p>${w(k)}</p>`);
export function launch(lang = "en", id = "") {
  return button(
    "weight",
    html`<span lang="${lang}">${Wt.language(lang)("open")}</span>`,
    "link",
    lang === "en" ? "movers" : null,
    lang,
    id,
  );
}
export function start(book, lang = "en", id = "", detached = false) {
  return sheet(WeightFlow.start(book, lang, id, detached), book);
}
function options(s, w, group, items) {
  if (!items.length) return null;
  return html`<fieldset><legend>${w(group === "moment" ? "timing" : group)}</legend>
 ${items.map((k) => html`<label class="check"><input type="radio" name="${group}" value="${k}" ${s[group] === k ? "checked" : ""}><span>${w(k)}</span></label>`)}</fieldset>`;
}
function prompt(s, w) {
  const again = WeightFlow.reweighed(s);
  const key = Wgt.prompt(s.trip, s.method, s.moment, again),
    message = Wgt.procedure(s.trip, s.method, s.moment, again);
  return html`<aside class="wt-say"><h3>${w(Wt.prompts[key])}</h3>
 <p>${w(key)}</p>
 ${message ? html`<p class="caption">${w(message)}</p>` : null}</aside>`;
}
function reference(s, w) {
  const t = Wt.routes[s.trip];
  return html`<details><summary>${w("check")}</summary>${paragraphs(t.checks, w)}</details>
 <details><summary>${w("official")}</summary><p class="caption">${w("checkedOn")}</p>
 <div class="references">${t.links.map((k) => html`<a class="out" rel="noopener noreferrer" referrerpolicy="no-referrer" target="_blank" href="${Wt.links[k]}">${w(k)}${U.icon("share")}<span class="sr">${s.lang === "es" ? " (otra pestaña)" : " (opens in another tab)"}</span></a>`)}</div></details>`;
}
function route(s, w) {
  const t = Wt.routes[s.trip];
  return html`<div class="wt-time" aria-live="polite">${paragraphs(t.tips, w)}</div>
 ${options(s, w, "method", t.methods)}
 ${options(s, w, "moment", t.moments)}
 <div id="wt-say" aria-live="polite">${prompt(s, w)}</div>
 ${reference(s, w)}`;
}
function guide(s, w) {
  return html`<h3>${w("live")}</h3>
 <p>${w("lead")}</p>
 ${options(s, w, "trip", Object.keys(Wt.routes))}
 <p class="caption">${w("typeHelp")}</p>
 <div id="wt-route">${route(s, w)}</div>`;
}
function amount(s, w, k) {
  const label = w(Wt.fields[k]);
  const group = Wt.tickets.first.includes(k)
    ? "first"
    : Wt.tickets.second.includes(k)
      ? "second"
      : null;
  const usable = s.links[k];
  return html`<div class="wt-amount"><label class="field">
 <span>${label} (lb)</span>
 <input type="text" inputmode="decimal" autocomplete="off" ${group ? html`aria-label="${w(group)} · ${label} (lb)"` : null} id="f-${k}" name="${k}" value="${s.values[k] ?? ""}">
 </label>
 ${usable ? action("reuse", `${w(k === "offer" ? "usePrevious" : "useReported")} · ${Wgt.digits(usable)} lb`, k) : null}
 </div>`;
}
function fields(s, w, ticket) {
  const [a, b, c] = Wt.tickets[ticket];
  return html`<fieldset>
 <legend>${w(ticket)}</legend>
 ${action("scan", html`${w("scan")}<span class="sr"> · ${w(ticket)}</span>`, ticket)}
 ${U.pair(amount(s, w, a), amount(s, w, b))}
 ${amount(s, w, c)}
 </fieldset>`;
}
function readings(s, w) {
  const toggle = s.second ? "dropSecond" : "addSecond";
  return html`<p>${w("twoWays")}</p>
 <p>${w("format")}</p>
 ${fields(s, w, "first")}
 ${s.second ? fields(s, w, "second") : null}
 ${action(toggle, w(toggle), "", "outline")}
 <fieldset><legend>${w("optional")}</legend>
 <p>${w("countOnly")}</p>
 ${Object.keys(s.links).length ? html`<p>${w("useHelp")}</p>` : null}
 ${s.noPounds ? html`<div class="wt-time">${paragraphs(["noPounds", "volume"], w)}</div>` : null}
 ${amount(s, w, "offer")}${amount(s, w, "bill")}</fieldset>
 <details><summary>${w("seeSlip")}</summary>${paragraphs(["whyTare", "common", "volume"], w)}</details>
 ${check("samePair", w("samePair"), s.confirmed)}
 <p class="caption">${w("temporary")}</p>`;
}
function pastePage(s, w) {
  return html`<h3>${w(s.target)}</h3>
 ${paragraphs(["pasteHint", "onDevice"], w)}
 <label class="field"><span>${w("pasteLabel")}</span>
 <textarea rows="6" name="pasteLabel" id="f-pasteLabel" autocomplete="off" autocapitalize="off" autocorrect="off"></textarea></label>`;
}
function lines(s, w) {
  return html`<h3>${w(s.target)}</h3><p>${w("onDevice")}</p>
 ${Wt.tickets[s.target]
   .filter((k) => s.candidates[k])
   .map((k) => {
     const label = `${w(Wt.fields[k])} · ${Wgt.digits(s.candidates[k])} lb`;
     return s.values[k]
       ? html`<p>${label}<br><small>${w("keepExisting")}</small></p>`
       : check(k, label, s.chosen.has(k));
   })}`;
}
function line(w, k, n, signed = false, strong = false) {
  if (n == null) return null;
  return html`<div class="wt-line ${strong ? "wt-net" : ""}"><dt>${w(k)}</dt><dd>${Wgt.digits(n, signed)} lb</dd></div>`;
}
function calculation(w, k, t) {
  return html`<h3>${w(k)}</h3>
 <dl>
 ${
   t.gross === null
     ? line(w, "onlyNet", t.net, false, true)
     : html`
 ${line(w, "gross", t.gross)}
 ${line(w, "tare", t.tare)}
 ${line(w, "computed", t.net, false, true)}
 ${line(w, "printed", t.printed)}
 ${line(w, "netGap", t.netGap, true)}`
 }
 </dl>`;
}
function result(s, w) {
  const r = s.result,
    gaps = Object.entries(r.gaps).filter(([, n]) => n !== null);
  return html`<p class="wt-decision">${w(r.outcome)}</p>
 ${calculation(w, "first", r.first)}
 ${r.next ? calculation(w, "second", r.next) : null}
 ${
   gaps.length
     ? html`<h3>${w("gaps")}</h3><p class="caption">${w("uses")}</p>
 <dl>${line(w, "offer", r.offer)}${line(w, "bill", r.bill)}${gaps.map(([k, n]) => line(w, k, n, true))}</dl>`
     : null
 }
 ${gaps.length || r.first.netGap !== null || r.next?.netGap != null ? html`<p class="caption">${w("gapHelp")}</p>` : null}
 <p>${w("limits")}</p>
 ${s.privateMove ? action("note", w("reviewNote"), "", "outline") : null}
 ${action("fresh", w("fresh"))}`;
}

function review(s, w) {
  const ask = s.stage === "question";
  const promptKey = Wgt.prompt(s.trip, s.method, s.moment, WeightFlow.reweighed(s));
  const consent = promptKey === "demand" ? "confirmDemand" : "privateCopy";
  const output = (id, style) =>
    html`<button type="button" class="${style}" data-act="weightStep" data-id="${id}" id="wt-${id}" disabled>${w(id)}</button>`;
  return html`${
    ask
      ? html`<p>${w("noSending")}</p>
 ${s.result ? check("include", w("include"), s.include) : null}`
      : paragraphs(["privateNote", "inTab"], w)
  }
 <pre id="wt-preview" tabindex="0" aria-label="${w(ask ? "question" : "reviewNote")}">${WeightFlow.preview(s)}</pre>
 ${ask ? html`<p class="caption">${w("copyHelp")}</p>` : null}
 ${check("approve", w(ask ? consent : "saveCheck"), false)}
 <div class="actions wt-exports">
 ${ask ? html`${output("copy", "solid")}${output("print", "outline")}` : output("save", "solid")}
 </div>
 <p id="wt-status" role="status"></p>`;
}
function controls(s, w) {
  const back = control("back", w("back"));
  switch (s.stage) {
    case "guide":
      return html`${control("enter", w("goRead"))}${control("ask", w("askQuestion"), true)}`;
    case "readings":
      return html`${back}${control("run", w("run"), true)}`;
    case "paste":
      return html`${back}${control("read", w("readLines"), true)}`;
    case "lines":
      return html`${back}${control("take", w("takeReadings"), true)}`;
    case "result":
      return html`${control("back", w("edit"))}${control("ask", w("askQuestion"), true)}`;
    default:
      return html`${back}${button("close", w("closeSheet"), "co-button co-move")}`;
  }
}
const titles = {
  guide: "heading",
  readings: "enter",
  paste: "scan",
  lines: "reviewLines",
  result: "result",
  question: "question",
  note: "reviewNote",
};
const pages = { guide, readings, paste: pastePage, lines, result, question: review, note: review };
export function sheet(s, book) {
  const w = Wt.language(s.lang);
  if (s.stage !== "stale" && !s.same(book)) WeightFlow.clear(s);
  const valid = s.stage !== "stale";
  const title = valid ? w(titles[s.stage]) : w("heading");
  const other = s.lang === "es" ? "en" : "es";
  const body = html`<div class="sheet-top co-top wt-top">
 <h2 id="sheet-title" tabindex="-1">${title}</h2>
 ${valid ? control("language", html`<span lang="${other}">${w("switchLang")}</span>`) : null}
 ${button("close", w("closeSheet"), "co-button co-move")}
 </div>
 <form id="modal" autocomplete="off" spellcheck="false" novalidate>
 <div class="sheet-body co wt" tabindex="0">
 ${s.example ? html`<p class="wt-decision">${w("sample")}</p>` : null}
 ${valid ? pages[s.stage](s, w) : null}
 <p class="error" role="alert" tabindex="-1" id="wt-error" ${valid ? "hidden" : null}>${valid ? null : w("stale")}</p>
 </div>
 ${valid ? html`<div class="sheet-actions co-actions wt-actions">${controls(s, w)}</div>` : null}
 </form>`;
  return { title, body, temporary: true, intake: true, weight: s };
}

function clearError(s, dialog) {
  s.issue = null;
  const note = dialog.querySelector("#wt-error");
  if (note) {
    note.hidden = true;
    note.textContent = "";
  }
  const el = dialog.querySelector("[aria-invalid=true]");
  if (el) {
    el.removeAttribute("aria-invalid");
    el.removeAttribute("aria-errormessage");
  }
}
export function error(s, dialog, issue) {
  clearError(s, dialog);
  s.issue = issue;
  const w = Wt.language(s.lang),
    note = dialog.querySelector("#wt-error");
  if (!note) return;
  const { field, reason } = issue;
  const el = field ? dialog.querySelector(`[name="${field}"]`) : null;
  note.textContent = w(reason);
  note.hidden = false;
  if (el) {
    el.setAttribute("aria-invalid", "true");
    el.setAttribute("aria-errormessage", "wt-error");
    el.closest("label").after(note);
    el.focus();
    el.scrollIntoView({ block: "center" });
  } else note.focus();
}
export function visible(s, book, dialog) {
  if (!dialog.open || !dialog.querySelector('[name="approve"]')?.checked) return null;
  if (
    s.stage === "question" &&
    s.result &&
    dialog.querySelector('[name="include"]')?.checked !== s.include
  )
    return null;
  const text = WeightFlow.approved(s, book);
  return text && dialog.querySelector("#wt-preview")?.textContent === text ? text : null;
}
function updateApproval(s, book, dialog) {
  const enabled = !!visible(s, book, dialog);
  for (const id of ["copy", "print", "save"]) {
    const el = dialog.querySelector(`#wt-${id}`);
    if (el) el.disabled = !enabled;
  }
  const status = dialog.querySelector("#wt-status");
  if (status) status.textContent = "";
}
export function input(s, el, dialog, book) {
  if (!dialog.contains(el) || !s.same(book)) return;
  const k = el.name,
    w = Wt.language(s.lang);
  if (s.stage === "guide") {
    if (el.checked && WeightFlow.choose(s, k, el.value)) {
      if (k === "trip") U.mount(dialog.querySelector("#wt-route"), route(s, w));
      else U.mount(dialog.querySelector("#wt-say"), prompt(s, w));
    }
    return;
  }
  if (s.stage === "paste") {
    if (k === "pasteLabel") s.pasted = !!el.value;
  } else if (s.stage === "readings" && Object.hasOwn(Wt.fields, k)) {
    if (WeightFlow.write(s, k, el.value)) {
      dialog.querySelector('[name="samePair"]').checked = false;
      if (el.value.length > 32) {
        el.value = s.values[k];
        error(s, dialog, { reason: "invalid", field: k });
        return;
      }
    }
  } else if (["lines", "readings", "question", "note"].includes(s.stage)) {
    const prior = s.include;
    WeightFlow.mark(s, book, k, el.checked);
    if (s.stage === "question" || s.stage === "note") {
      if (prior !== s.include) {
        dialog.querySelector('[name="approve"]').checked = false;
        dialog.querySelector("#wt-preview").textContent = WeightFlow.preview(s);
      }
      updateApproval(s, book, dialog);
    }
  }
  clearError(s, dialog);
}
// A single-line field can remove line breaks on paste and silently combine
// two values. Only the separate paste screen accepts multiple lines.
export function paste(s, event, dialog) {
  const k = event.target.name;
  const single = s.stage === "readings" && Object.hasOwn(Wt.fields, k);
  if (!single && !(s.stage === "paste" && k === "pasteLabel")) return;
  const raw = (event.type === "drop" ? event.dataTransfer : event.clipboardData)?.getData(
    "text/plain",
  );
  if (
    raw == null ||
    (single ? raw.length > 32 || /[\p{Cc}\p{Cf}\p{Cs}\p{Zl}\p{Zp}]/u.test(raw) : raw.length > 4096)
  ) {
    event.preventDefault();
    error(s, dialog, { field: k, reason: single ? "invalid" : "unusable" });
  }
}
export function submit(s, book, id, extra, dialog, confirm) {
  if (!s.same(book)) return WeightFlow.clear(s);
  if (id === "save") {
    if (s.stage !== "note" || !visible(s, book, dialog))
      return { issue: { reason: "reviewFirst" } };
    return WeightFlow.save(s, book);
  }
  if (s.stage === "readings") {
    for (const k of Object.keys(Wt.fields)) {
      const el = dialog.querySelector(`[name="${k}"]`);
      if (el && WeightFlow.write(s, k, el.value))
        dialog.querySelector('[name="samePair"]').checked = false;
    }
    if (!dialog.querySelector('[name="samePair"]')?.checked) s.confirmed = false;
  }
  let raw = "";
  if (s.stage === "paste") {
    const field = dialog.querySelector("#f-pasteLabel");
    s.pasted = !!field.value;
    if (id === "read") {
      raw = field.value;
      field.value = "";
    }
  }
  return WeightFlow.change(s, book, id, extra, confirm, raw);
}
export function paper(s, book, dialog) {
  const text = s.stage === "question" ? visible(s, book, dialog) : null;
  const w = Wt.language(s.lang);
  if (!text) return html`<p lang="${s.lang}">${w("noPrint")}</p>`;
  return html`<article class="wt-paper" lang="${s.lang}">${text.split("\n\n").map((block) => html`<p>${block}</p>`)}</article>`;
}
export async function clipboard(s, currentBook, dialog, trigger, env) {
  const text = s.stage === "question" ? visible(s, currentBook(), dialog) : null;
  if (!text || trigger.disabled || !dialog.contains(trigger)) return;
  const status = dialog.querySelector("#wt-status"),
    w = Wt.language(s.lang);
  const attempt = {};
  s.attempt = attempt;
  trigger.disabled = true;
  status.textContent = "";
  let copied = false;
  try {
    await env.clipboard.writeText(text);
    copied = true;
  } catch {}
  if (s.attempt !== attempt || !dialog.contains(trigger) || !dialog.contains(status)) return;
  const allowed = visible(s, currentBook(), dialog) === text;
  trigger.disabled = !allowed;
  status.textContent = w(allowed ? (copied ? "copied" : "copyFailed") : "reviewFirst");
}
