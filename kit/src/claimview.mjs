import * as Claims from "./claims.mjs";
import * as ClaimWords from "./claimwords.mjs";
import * as E from "./engine.mjs";
import * as U from "./ui.mjs";

const { html, button, check, select, pair } = U;
const { language, steps, rules, links, routeKeys } = ClaimWords;
const action = (id, title, extra = "", style = "link") =>
  button("claimStep", title, style, null, id, extra);
const terms = (s) => (Object.hasOwn(rules, s.service) ? rules[s.service] : null);
const sourceFor = (s) => s.sources.find((r) => r.id === s.editing?.source);
const usd = (amount) => E.dollars(E.readUSD(amount, true).amountCents);
const privateField = (w, k, value, options = {}) =>
  U.input(k, w(k), value, { max: 2048, ...options });
const control = (id, title, primary = false) =>
  action(id, title, "", primary ? "co-button co-go" : "co-button co-move");
const messages = (w, keys) => keys.map((k) => html`<p>${w(k)}</p>`);
function linksFor(s, w) {
  const keys = terms(s)?.links;
  if (!keys?.length) return null;
  return html`<details><summary>${w("sources")}</summary>
  <div class="references">${keys.map((k) => html`<a class="out" rel="noopener noreferrer" referrerpolicy="no-referrer" target="_blank" href="${links[k]}">${w(k)}${U.icon("share")}<span class="sr">${s.lang === "es" ? " (otra pestaña)" : " (opens in another tab)"}</span></a>`)}</div></details>`;
}
export function launch(lang = "en", id = "") {
  const title = language(lang)("start");
  return button(
    "claim",
    html`<span lang="${lang}">${title}</span>`,
    "link",
    lang === "en" ? "file" : null,
    lang,
    id,
  );
}
export function start(book, lang = "en", id = "") {
  const s = Claims.start(book, lang);
  if (id && s.sources.some((r) => r.id === id)) s.first = id;
  return sheet(s, book);
}
function guidance(s, w) {
  const trip = terms(s);
  return trip ? html`<div class="cl-law">${messages(w, trip.before)}${linksFor(s, w)}</div>` : null;
}
function guide(s, w) {
  return html`<p>${w("intro")}</p><p class="cl-temporary">${w("temporary")}</p>
  ${select("service", w("service"), s.service, { "": w("chooseService"), ...Object.fromEntries(routeKeys.map((k) => [k, w(k)])) })}
  <div id="cl-route" aria-live="polite">${guidance(s, w)}</div>
  ${messages(w, ["contact", "preserve"])}<p class="caption">${w("noFiling")}</p>`;
}
function shipment(s, w) {
  const carriers = [
    ...new Set(s.sources.filter((r) => !r.blocked && r.carrier).map((r) => r.carrier)),
  ];
  return html`<p>${w("instructions")}</p>
    ${carriers.length === 1 ? html`<p class="cl-temporary">${w("carrierNote")} · <bdi>${carriers[0]}</bdi></p>` : null}
    <p class="caption">${w("noSecrets")}</p>
    ${["to", "from", "reference"].map((k) => privateField(w, k, s[k]))}
    ${privateField(w, "date", s.date, { type: "date", hint: w("dateHelp") })}`;
}
const counts = (row, w) =>
  html`<p>${w("missing")} · <strong>${row.missing}</strong> &nbsp; ${w("damaged")} · <strong>${row.damaged}</strong></p>`;
function label(r, w) {
  return html`<p><b>${w(r.kind)} ${r.tag} · <bdi>${r.name}</bdi></b></p>
  ${r.carrier ? html`<small>${w("carrierNote")} · <bdi>${r.carrier}</bdi></small>` : null}${counts(r, w)}`;
}
function property(s, w) {
  const chosen = new Set(s.rows.map((r) => r.source));
  const remaining = s.sources.filter((r) => !chosen.has(r.id));
  if (s.first) remaining.sort((a, b) => Number(b.id === s.first) - Number(a.id === s.first));
  return html`<h3>${w("choose")}</h3><p>${w(s.sources.length ? "sourceCheck" : "sameLoss")}</p>
  ${
    s.rows.length
      ? html`<h4>${w("selection")} · ${s.rows.length}</h4>
    <ol class="cl-rows">${s.rows.map(
      (r) => html`<li>
    <div class="cl-price"><strong><bdi>${r.piece}</bdi></strong><b>${usd(r.money)}</b></div>${counts(r, w)}
    ${r.detail ? html`<p><bdi>${r.detail}</bdi></p>` : null}
    <div class="actions">${action("row", html`${w("editRow")}<span class="sr"> · ${r.piece}</span>`, r.id)}
      ${action("remove", html`${w("remove")}<span class="sr"> · ${r.piece}</span>`, r.id)}</div>
    </li>`,
    )}</ol>
    <p class="cl-price cl-total">${w("total")} <b>${E.dollars(Claims.totals(s))} USD</b></p>`
      : null
  }
  ${action("manual", w("manual"), "", "outline")}<p class="caption">${w("manualHelp")}</p>
  ${
    remaining.length
      ? html`<h3>${w("reports")} · ${remaining.length}</h3>
    <p>${w("sourceHelp")}</p>
    <ul class="cl-rows">${remaining.map(
      (r) => html`<li>${label(r, w)}
    ${r.blocked ? html`<p class="caption">${w("uncertain")}</p>` : action("source", html`${w("use")}<span class="sr"> · ${w(r.kind)} ${r.tag}</span>`, r.id)}</li>`,
    )}</ul>`
      : null
  }`;
}
function editor(s, w) {
  const r = s.editing,
    report = sourceFor(s);
  const n = (k) => privateField(w, k, r[k], { mode: "numeric" });
  return html`${
    report
      ? html`<div class="cl-law"><small>${w("sourceLocal")}</small>${label(report, w)}
  <p class="caption">${w("lockedCount")}</p>
  ${report.safe ? action("sourceName", w("sourceName")) : null}</div>`
      : null
  }
  ${privateField(w, "piece", r.piece, { hint: w("noSecrets") })}
  ${report ? null : pair(n("missing"), n("damaged"))}
  ${privateField(w, "detail", r.detail, { hint: w("detailHelp") })}
  <p>${w("math")}</p>
  ${report?.amount ? action("sourceAmount", html`${w("sourceAmount")} · ${usd(report.amount)}`) : null}
  ${privateField(w, "money", r.money, { type: "money", placeholder: "0.00", hint: w("dollars") })}`;
}
function preview(s, w) {
  const different = Claims.differentCarrier(s);
  const controls = (id, solid) =>
    html`<button data-act="claimStep" data-id="${id}" type="button" id="cl-${id}" class="${solid ? "solid" : "outline"}" ${!s.privateCopy || !s.intent || (different.length && !s.carrierCheck) ? "disabled" : ""}>${w(id)}</button>`;
  return html`<p>${w("previewHelp")}</p>
    <pre id="cl-letter" tabindex="0" aria-label="${w("letter")}">${s.preview.text}</pre>
    <p>${w("actual")}</p><h3>${w("confirm")}</h3>
    ${
      different.length
        ? html`<div class="cl-carrier"><h4>${w("carrierDiff")}</h4>
    <p>${w("carrierOnLetter")} · <strong><bdi>${s.to.trim()}</bdi></strong></p>
    ${different.map((name) => html`<p>${w("carrierNote")} · <strong><bdi>${name}</bdi></strong></p>`)}
    <p>${w("carrierWhy")}</p>${check("carrierCheck", w("carrierCheck"), s.carrierCheck)}</div>`
        : null
    }
    ${check("intent", w("intent"), s.intent)}${check("privateCopy", w("privateCopy"), s.privateCopy)}
    <p class="caption">${w("printPrivacy")}</p>
    <div class="actions cl-exports">${controls("copy", true)}${controls("print", false)}</div>
    <p role="status" id="cl-status"></p>
    <h3>${w("next")}</h3>${messages(w, ["send", ...(terms(s)?.before ?? [])])}
    <h3>${w("later")}</h3>${messages(w, ["laterHelp", ...(terms(s)?.after ?? [])])}
    ${linksFor(s, w)}<p class="cl-temporary">${w("temporary")}</p>`;
}
function controls(s, w) {
  if (s.stage === "preview")
    return html`${control("back", w("edit"))}
    ${button("close", w("close"), "co-button co-move")}`;
  if (s.stage === "line")
    return html`${control("stop", w("stopEdit"))}${control("save", w(s.editing.id === s.next ? "saveRow" : "updatedRow"), true)}`;
  return html`${s.stage === "guide" ? null : control("back", w("back"))}
    ${control("proceed", w(s.stage === "property" ? "preview" : "proceed"), true)}`;
}
export function sheet(s, book) {
  const w = language(s.lang),
    other = s.lang === "es" ? "en" : "es";
  const valid = s.same(book) && (s.stage !== "preview" || Claims.current(s, book));
  const here = s.stage === "line" ? "property" : s.stage;
  const title = w(
    valid
      ? s.stage === "line"
        ? "claimLine"
        : s.stage === "guide"
          ? "letterTitle"
          : s.stage
      : "letterTitle",
  );
  const render = { guide, shipment, property, line: editor, preview };
  const body = html`<div class="sheet-top co-top pack-top cl-top">
    <h2 id="sheet-title" tabindex="-1">${title}</h2>
    ${valid ? control("language", html`<span lang="${other}">${w("language")}</span>`) : null}
    ${button("close", w("close"), "co-button co-move")}
  </div>
  <form id="modal" autocomplete="off" spellcheck="false" novalidate>
    <div class="sheet-body co cl-body" tabindex="0">
    ${
      valid
        ? html`<div class="cl-head"><p>${w("progress")} ${steps.indexOf(here) + 1} / ${steps.length} · ${w(here)}</p>
      ${s.example ? html`<b>${w("practice")}</b>` : null}</div>
      ${render[s.stage](s, w)}`
        : null
    }
    <p class="error" role="alert" tabindex="-1" id="cl-error" ${valid ? "hidden" : null}>${valid ? null : w("stale")}</p>
    </div>
    ${valid ? html`<div class="sheet-actions co-actions cl-actions">${controls(s, w)}</div>` : null}
  </form>`;
  return { title, body, temporary: true, intake: true, claim: s };
}

function clearError(dialog) {
  const note = dialog.querySelector("#cl-error");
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
export function error(s, dialog, { reason, field }) {
  clearError(dialog);
  const w = language(s.lang),
    note = dialog.querySelector("#cl-error");
  if (!note) return;
  const el = field ? dialog.querySelector(`#f-${field}`) : null;
  note.textContent = el ? `${w(field)} · ${w(reason)}` : w(reason);
  note.hidden = false;
  if (el) {
    el.setAttribute("aria-invalid", "true");
    el.setAttribute("aria-errormessage", "cl-error");
    el.closest(".field").after(note);
    el.focus();
    el.scrollIntoView({ block: "center" });
  } else note.focus();
}
export function paste(s, dialog, event) {
  const k = event.target.name;
  if (!editable(s, k)) return;
  const raw =
    event.type === "drop"
      ? event.dataTransfer?.getData("text/plain")
      : event.clipboardData?.getData("text/plain");
  // Single-line inputs may silently remove pasted line breaks, changing a number.
  if (raw == null || /[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/u.test(raw) || raw.length > 512) {
    event.preventDefault();
    error(s, dialog, {
      reason:
        k === "money" ? "badAmount" : ["missing", "damaged"].includes(k) ? "badCount" : "badText",
      field: k,
    });
  }
}
const editable = (s, k) => {
  if (s.stage === "shipment") return ["to", "from", "reference", "date"].includes(k);
  if (s.stage !== "line" || !s.editing) return false;
  return (
    ["piece", "detail", "money"].includes(k) ||
    (s.editing.source === null && ["missing", "damaged"].includes(k))
  );
};
export function input(s, target, dialog, book) {
  const k = target.name;
  if (!dialog.contains(target) || !s.same(book)) return;
  const w = language(s.lang);
  if (s.stage === "preview" && ["intent", "privateCopy", "carrierCheck"].includes(k)) {
    if (s[k] === target.checked) return;
    s[k] = target.checked === true;
    s.copyAttempt = null;
    const approved = !!visibleCopy(s, book, dialog);
    for (const id of ["copy", "print"]) dialog.querySelector(`#cl-${id}`).disabled = !approved;
    dialog.querySelector("#cl-status").textContent = "";
    clearError(dialog);
    return;
  }
  if (s.stage === "guide" && k === "service") {
    if (s.service === target.value) return;
    s.service = target.value;
    U.mount(dialog.querySelector("#cl-route"), html`${guidance(s, w)}`);
  } else if (editable(s, k)) {
    const model = s.stage === "line" ? s.editing : s;
    if (model[k] === target.value) return;
    model[k] = target.value;
  } else return;
  clearError(dialog);
  s.changed = true;
  Claims.invalidate(s);
}
export function permitClose(s, confirm) {
  const w = language(s.lang);
  return !s.changed || confirm(`${w("discard")}\n\n${w("forget")}`);
}
function showReview(s, book) {
  Claims.invalidate(s);
  const reviewed = Claims.review(s, book);
  if (reviewed.problem) return { issue: reviewed.problem };
  s.stage = "preview";
  s.preview = reviewed.preview;
  return { redraw: true };
}
// Only an explicit choice adds or removes a line. A language change keeps
// the caller's words verbatim and always invalidates both decisions.
export function change(s, book, id, extra = "", confirm = () => false) {
  if (!s.same(book) || (s.stage === "preview" && !Claims.current(s, book))) return { redraw: true };
  const w = language(s.lang);
  if (id === "language") {
    s.lang = s.lang === "es" ? "en" : "es";
    if (s.stage === "preview") return { ...showReview(s, book), restore: true };
    Claims.invalidate(s);
    return { redraw: true, restore: true };
  }
  if (id === "back" && ["shipment", "property", "preview"].includes(s.stage)) {
    s.stage = steps[steps.indexOf(s.stage) - 1];
    Claims.invalidate(s);
    return { redraw: true };
  }
  if (id === "proceed" && s.stage === "guide") {
    if (!terms(s)) return { issue: { field: "service", reason: "badService" } };
    s.stage = "shipment";
    return { redraw: true };
  }
  if (id === "proceed" && s.stage === "shipment") {
    const issue = Claims.header(s);
    if (issue) return { issue };
    s.stage = "property";
    return { redraw: true };
  }
  if (s.stage === "property") {
    if (id === "proceed") return showReview(s, book);
    if (id === "remove") {
      const idx = s.rows.findIndex((r) => String(r.id) === extra);
      if (idx < 0) return { issue: { reason: "stale" } };
      if (!confirm(`${w("discardRow")}\n\n${w("notTouched")}`)) return {};
      s.rows.splice(idx, 1);
      s.changed = true;
      Claims.invalidate(s);
      return { redraw: true };
    }
    if (!["manual", "row", "source"].includes(id)) return {};
    const reason = Claims.begin(
      s,
      id === "source" ? extra : null,
      id === "row" ? Number(extra) : null,
    );
    if (reason) return { issue: { reason } };
    s.initialLine = JSON.stringify(s.editing);
    return { redraw: true };
  }
  if (s.stage === "line" && s.editing) {
    if (id === "stop") {
      if (s.initialLine !== JSON.stringify(s.editing) && !confirm(w("dropChanges"))) return {};
      s.stage = "property";
      s.editing = null;
      s.initialLine = null;
      return { redraw: true };
    }
    if (id === "save") {
      const issue = Claims.keep(s);
      if (issue) return { issue };
      s.initialLine = null;
      return { redraw: true };
    }
    if (id === "sourceName" || id === "sourceAmount") {
      const report = sourceFor(s);
      const value = id === "sourceName" ? report?.safe : report?.amount;
      if (!value) return { issue: { reason: "uncertain" } };
      const field = id === "sourceName" ? "piece" : "money";
      s.editing[field] = value;
      s.changed = true;
      return { redraw: true, field };
    }
  }
  return {};
}
// Compare what was actually displayed with a fresh rendering of the same
// revision. The internal version string must never be inserted into the DOM.
export function visibleCopy(s, book, dialog) {
  if (
    !dialog.open ||
    !dialog.querySelector('[name="intent"]')?.checked ||
    !dialog.querySelector('[name="privateCopy"]')?.checked ||
    (Claims.differentCarrier(s).length && !dialog.querySelector('[name="carrierCheck"]')?.checked)
  )
    return null;
  const text = Claims.approved(s, book);
  return text && dialog.querySelector("#cl-letter")?.textContent === text ? text : null;
}
export function paper(s, book, dialog) {
  const text = visibleCopy(s, book, dialog);
  const w = language(s.lang);
  if (!text) return html`<p lang="${s.lang}">${w("noPreview")}</p>`;
  return html`<article class="cl-paper" lang="${s.lang}">${text.split("\n\n").map((block) => html`<p>${block}</p>`)}</article>`;
}
export async function clipboard(s, currentBook, dialog, trigger, env) {
  const w = language(s.lang),
    text = visibleCopy(s, currentBook(), dialog);
  if (!text || trigger.disabled || !dialog.contains(trigger)) return;
  const preview = s.preview,
    status = dialog.querySelector("#cl-status");
  const attempt = {};
  s.copyAttempt = attempt;
  trigger.disabled = true;
  status.textContent = w("writing");
  let copied = false;
  try {
    await env.clipboard.writeText(text);
    copied = true;
  } catch {
    // Permission and local-file policies vary. Keep the reviewed text intact.
  }
  if (s.copyAttempt !== attempt || !dialog.contains(trigger) || !dialog.contains(status)) return;
  const valid = s.preview === preview && visibleCopy(s, currentBook(), dialog) === text;
  trigger.disabled = !valid;
  status.textContent = w(valid ? (copied ? "copied" : "copyFailed") : "whatChanged");
}
