import * as Deposit from "./deposit.mjs";
import * as DepositForm from "./depositform.mjs";
import * as DepositWords from "./depositwords.mjs";
import * as E from "./engine.mjs";
import * as U from "./ui.mjs";
import * as Urgent from "./urgent.mjs";

const { html, icon } = U;
const button = (id, label, style = "link", symbol = null, extra = "") =>
  U.button("depositPage", label, style, symbol, id, extra);
const checked = (on) => (on ? "checked" : "");
const radios = (
  d,
  field,
  list,
) => html`<fieldset class="deposit-choices"><legend>${d.t(field)}</legend>
${DepositWords.lists[list].map((k) => html`<label class="check"><input type="radio" id="deposit-${field}-${k}" data-deposit-field="${field}" name="deposit-${field}" autocomplete="off" value="${k}" ${checked(d.data[field] === k)}><span>${d.t(k)}</span></label>`)}
</fieldset>`;
const issue = (d, errors, key) => {
  const error = errors.find((e) => e.field === key);
  return html`<small class="deposit-issue" id="deposit-error-${key}">${error ? d.t(error.message) : ""}</small>`;
};
const state = (errors, key) =>
  html`aria-invalid="${String(errors.some((e) => e.field === key))}" aria-describedby="deposit-error-${key}"`;

// Browsers strip line breaks from money inputs. Preserve them in
// a single-row textarea so pasted columns cannot become one amount.
function money(d, errors, key, title, value, number = "") {
  return html`<div>
    <label class="field" for="deposit-${key}"><span>${d.t(title)}${number ? html`<span class="sr"> · ${d.t("row")} ${number}</span>` : null}</span></label>
    <textarea id="deposit-${key}" data-deposit-field="${key}" rows="1" autocomplete="off" autocapitalize="off" autocorrect="off" spellcheck="false" inputmode="decimal" ${state(errors, key)}>
${value}</textarea>${issue(d, errors, key)}
  </div>`;
}
const repeat = (d, indices) =>
  html`${indices.length ? U.warning(`${d.t("repeated")} · ${indices.join(", ")}. ${d.t("repeatedHint")}`) : null}`;
function line(d, errors, row, i) {
  const key = `kind-${i}`;
  return html`<fieldset class="deposit-line">
    <legend>${d.t("row")} ${i + 1}</legend>
    <label class="field deposit-reason"><span>${d.t("rowType")}<span class="sr"> · ${d.t("row")} ${i + 1}</span></span>
      <span class="deposit-picker">
        <select id="deposit-${key}" autocomplete="off" data-deposit-field="${key}" ${state(errors, key)}>
        ${DepositWords.lists.charges.map((k) => html`<option value="${k}" ${k === row.kind ? "selected" : ""}>${d.t(k)}</option>`)}
        </select>
        <span class="deposit-selection" aria-hidden="true"><span id="deposit-selection-text-${key}">${d.t(row.kind)}</span>${icon("down")}</span>
      </span>
    </label>
    ${issue(d, errors, key)}
    ${money(d, errors, `value-${i}`, "rowValue", row.value, i + 1)}
    ${button("remove", `${d.t("removeRow")} ${i + 1}`, "link", "bin", String(i))}
  </fieldset>`;
}
function entry(d, result) {
  const s = d.data;
  const errors = d.checking ? result.errors : [];
  const t = (k) => d.t(k);
  return html`<p class="lede">${t("intro")}</p>
  <p class="caption">${t("privacy")}</p>
  ${radios(d, "place", "places")}
  ${radios(d, "kind", "kinds")}
  ${
    s.kind === "refundable"
      ? html`
    <p>${t("oneHome")}</p><p class="caption">${t("dollars")}</p>
    ${money(d, errors, "paid", "paid", s.paid)}
    ${radios(d, "statement", "statements")}
    ${s.statement === "mixed" ? U.warning(t("separate")) : null}
    ${
      Deposit.itemized(s)
        ? html`<h3>${t("rows")}</h3><p>${t("rowsHint")}</p>
      ${s.lines.map((row, i) => line(d, errors, row, i))}
      ${s.lines.length < Deposit.maximum ? html`<button type="button" data-act="depositPage" data-id="add" id="deposit-lines" class="outline" ${state(errors, "lines")}>${icon("plus")}${t("addRow")}</button>${issue(d, errors, "lines")}` : U.warning(t("rowLimit"))}`
        : null
    }
    ${
      Deposit.paperKnown(s)
        ? html`${money(d, errors, "written", "refundPrinted", s.written)}
    <p class="caption">${t("refundHint")}</p>`
        : null
    }
    ${radios(d, "returned", "returns")}
    ${
      s.returned === "received"
        ? html`${money(d, errors, "amount", "refundReceived", s.amount)}
    <p class="caption">${t("returnedHint")}</p>`
        : null
    }
    ${radios(d, "checklist", "checks")}
    ${
      Deposit.itemized(s)
        ? html`<div id="deposit-repeat" aria-live="polite">${repeat(d, result.repeated)}</div>
    <label class="check"><input type="checkbox" id="deposit-complete" data-deposit-field="complete" autocomplete="off" ${checked(s.complete)} ${state(errors, "complete")}><span>${t("complete")}</span></label>${issue(d, errors, "complete")}`
        : null
    }
    `
      : null
  }`;
}
function external(d, key) {
  return html`<a class="out" href="${DepositWords.links[key]}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer">${d.t(key)}${icon("share")}<span class="sr"> (${d.lang === "es" ? "se abre en otra pestaña" : "opens in another tab"})</span></a>`;
}
function contact(d, key) {
  const [number, hint] = DepositWords.contacts[key];
  return html`<div class="deposit-contact">${external(d, key)}
  <a href="tel:${number}">${icon("phone")}${number}</a><p>${d.t(hint)}</p></div>`;
}
function review(d, { report: r, repeated }) {
  const t = (k) => d.t(k);
  return html`${
    r.amounts.length
      ? html`<h3>${t("numbers")}</h3>
    <dl class="deposit-totals">${r.amounts.map((row) => html`<div><dt>${t(row.key)}</dt><dd>${E.dollars(row.cents)}</dd></div>`)}</dl>`
      : null
  }
  ${r.differences.map(
    (
      x,
    ) => html`<div class="deposit-gap ${x.cents ? "deposit-attention" : ""}"><strong>${t(x.key)}</strong>
  <p>${t(x.detail)}</p>${x.cents ? html`<p>${t("difference")} · <strong>${E.dollars(x.cents)}</strong></p>` : null}</div>`,
  )}
  ${repeat(d, repeated)}
  ${r.notes.map((k) => (k === "over" ? U.warning(t(k)) : html`<p>${t(k)}</p>`))}
  <h3>${t("evidence")}</h3>
  ${r.guidance.map((k) => html`<p>${t(k)}</p>`)}
  ${r.contacts.length ? html`<h3>${t("helpTitle")}</h3><p class="caption">${t("online")}</p>${r.contacts.map((k) => contact(d, k))}` : null}
  ${r.sources.length ? html`<h3>${t("sources")}</h3>${r.sources.map((k) => external(d, k))}` : null}`;
}
function letter(d, report, draft) {
  return html`<p class="lede">${d.t("readFirst")}</p>
    <p>${d.t("safe")}</p>
    ${
      report.amounts.length
        ? html`<label class="check"><input id="deposit-include" data-deposit-field="include" autocomplete="off" type="checkbox" ${checked(d.include)} aria-describedby="deposit-permission"><span>${d.t("include")}</span></label>
      <p class="caption" id="deposit-permission">${d.t("amountWarning")}</p>`
        : null
    }
    <h3 id="deposit-caption">${d.t("letterLabel")}</h3>
    <p class="caption">${d.t("selectLetter")}</p>
    <div id="deposit-letter" tabindex="0" role="region" aria-labelledby="deposit-caption">${draft}</div>
    ${button("print", d.t("printLetter"), "outline", "print")}`;
}
function footer(d) {
  if (d.stage === "form")
    return button(
      "review",
      d.t(d.data.kind === "refundable" ? "reviewNumbers" : "reviewQuestions"),
      "solid",
      "arrow",
    );
  if (d.stage === "review")
    return html`${button("edit", d.t("backForm"), "plain", "back")}${button("preview", d.t("preview"), "solid", "file")}`;
  return html`${button("back", d.t("backResult"), "plain", "back")}${U.button("close", d.t("doneKey"), "solid")}`;
}
export function page(d) {
  const result = Deposit.analyze(d.data);
  if (!result.report && d.stage !== "form") {
    d.stage = "form";
    d.checking = true;
    d.include = false;
  }
  const title = d.t({ form: "title", review: "reviewTitle", letter: "askTitle" }[d.stage]);
  const draft = d.draft;
  const other = d.lang === "es" ? "en" : "es";
  const body = html`<div class="sheet-top"><h2 id="sheet-title" tabindex="-1">${title}</h2>
    ${Urgent.detour(d.lang)}${U.iconBtn("close", d.t("closeTool"), "close")}</div>
    <div id="modal" class="deposit" role="group" aria-labelledby="sheet-title">
      <div class="sheet-body" tabindex="0">
        <div class="line">${button("language", html`<span lang="${other}">${d.t("language")}</span>`)}${button("restart", d.t("clearTool"))}</div>
        ${d.stage === "form" ? entry(d, result) : d.stage === "review" ? review(d, result) : letter(d, result.report, draft)}
        <p class="error" tabindex="-1" role="alert" hidden></p>
      </div>
      <div class="sheet-actions">${footer(d)}</div>
    </div>`;
  return { title, temporary: true, intake: true, deposit: d, depositDraft: draft, body };
}
export const start = (lang) => page(new DepositForm.Sheet(lang));

export function paper(view, host) {
  const d = view.deposit;
  const draft = view.depositDraft;
  if (
    !d ||
    !draft ||
    draft !== d.draft ||
    host.querySelector("#deposit-letter")?.textContent !== draft
  )
    return null;
  return html`<p class="prose deposit-copy" lang="${d.lang}">${draft}</p>`;
}

export function erase(host) {
  const draft = host.querySelector("#deposit-letter");
  if (draft) draft.textContent = "";
  for (const node of host.querySelectorAll("textarea[data-deposit-field]")) {
    node.value = "";
    node.defaultValue = "";
  }
}

// Tokens bind a field or button to one render, even when a later
// page has the same control IDs. Tokens do not retain worksheet data.
const command = (el) =>
  JSON.stringify([
    el.dataset.act,
    el.dataset.id,
    el.dataset.extra,
    el.dataset.depositField,
    el.id,
    el.type,
    el.type === "radio" ? el.value : null,
  ]);

export class Controls {
  #views = new WeakMap();
  #issued = new WeakMap();
  attach(host, screen) {
    if (!screen.deposit && !screen.visit) return;
    const token = {};
    this.#views.set(screen, token);
    for (const el of host.querySelectorAll("button[data-act]")) {
      if (screen.deposit || (el.dataset.act === "visit" && el.dataset.id === "deposit"))
        this.#issued.set(el, { token, command: command(el) });
    }
    if (screen.deposit)
      for (const field of host.querySelectorAll("[data-deposit-field]")) {
        this.#issued.set(field, { token, command: command(field) });
      }
  }
  guards(el) {
    return (
      this.#issued.has(el) ||
      el.dataset.act === "depositPage" ||
      (el.dataset.act === "visit" && el.dataset.id === "deposit")
    );
  }
  current(host, screen, el) {
    const key = this.#issued.get(el);
    return (
      !!key &&
      key.token === this.#views.get(screen) &&
      key.command === command(el) &&
      host.open &&
      host.contains(el)
    );
  }
}

export function focus(host, id, keep = false) {
  const el = host.querySelector(`#${id}`);
  el?.focus({ preventScroll: true });
  el?.scrollIntoView({ block: keep ? "nearest" : "center" });
}

function patchError(host, field, errors, d) {
  const el = host.querySelector(`#deposit-${field}`);
  if (!el) return;
  const issue = errors.find((e) => e.field === field);
  el.setAttribute("aria-invalid", String(Boolean(issue)));
  host.querySelector(`#deposit-error-${field}`).textContent = issue ? d.t(issue.message) : "";
}
export function update(host, d, el) {
  const field = el.dataset.depositField;
  if (el.type === "radio" && !el.checked) return false;
  if (!d.set(field, el.type === "checkbox" ? el.checked : el.value)) return false;
  // Only these choices alter the questions or the request. Keep a
  // location or checklist edit inside the same long, focused form.
  if (["kind", "statement", "returned", "include"].includes(field)) return true;
  if (field.startsWith("kind-"))
    host.querySelector(`#deposit-selection-text-${field}`).textContent = d.t(el.value);
  const result = Deposit.analyze(d.data);
  const errors = d.checking ? result.errors : [];
  if (field !== "complete" && el.type !== "radio") patchError(host, field, errors, d);
  const complete = host.querySelector("#deposit-complete");
  if (complete) {
    complete.checked = d.data.complete;
    patchError(host, "complete", errors, d);
    U.mount(host.querySelector("#deposit-repeat"), repeat(d, result.repeated));
  }
  return false;
}
