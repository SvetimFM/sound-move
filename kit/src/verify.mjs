import * as Identity from "./identity.mjs";
import * as U from "./ui.mjs";

const { html, button, icon, iconBtn, warning } = U;
const steps = ["agency", "compare", "call", "follow"];
const labels = (language) =>
  Object.fromEntries(
    Object.entries(Identity.words).map(([key, row]) => [key, row[language === "es" ? 1 : 0]]),
  );

export function start() {
  return html`<div class="actions tight verify-start">
    ${button("checkMover", "Check a mover", "link", "movers")}
    <button lang="es" type="button" class="link" data-act="checkMover" data-id="es" aria-label="Verificar una empresa de mudanzas en español">En español</button>
  </div>`;
}
function resources(t, route, detail) {
  function link(key) {
    return html`<a class="out" href="${Identity.sites[key]}" rel="noopener noreferrer" target="_blank" referrerpolicy="no-referrer">${t[key]}${icon("share")}<span class="sr"> (${t.external})</span></a>`;
  }
  return html`<div class="verify-guide">
    ${detail ? html`<strong>${t.independent}</strong>` : null}
    ${route !== "wa" && route !== "us" && detail ? html`<p>${t.guidance}</p>` : null}
    ${
      route === "wa" || route === "unknown"
        ? html`
      ${detail ? html`<p>${t.useWA}</p>` : null}<p>${t.phoneWA}</p>
      <div class="actions tight">${link("waList")}${link("waHelp")}</div>`
        : null
    }
    ${
      route === "us" || route === "unknown"
        ? html`
      ${detail ? html`<p>${t.useUS}</p>` : null}<div class="actions tight">${link("federalList")}${link("federalHelp")}${detail ? link("federalFlags") : null}</div>`
        : null
    }
    ${route === "other" && !detail ? html`<p>${t.guidance}</p>` : null}
  </div>`;
}
function options(t, d, key) {
  return U.group(
    t[key],
    Identity.choices[key].map(
      (option) =>
        html`<label class="check"><input type="radio" name="${key}" value="${option}" ${d[key] === option ? "checked" : ""}><span>${t[option]}</span></label>`,
    ),
  );
}
function signs(t) {
  return html`<details class="verify-signs"><summary>${t.signs}</summary>
    <ul>
      <li><strong>${t.officeFlag}</strong> ${t.officeAsk}</li>
      <li><strong>${t.priceFlag}</strong> ${t.priceAsk}</li>
      <li><strong>${t.advanceFlag}</strong> ${t.advanceAsk}</li>
      <li><strong>${t.insuranceFlag}</strong> ${t.insuranceAsk}</li>
    </ul>
  </details>`;
}
function first(t, d) {
  return html`<p>${t.intro}</p><p class="caption">${t.privacy}</p>
    ${signs(t)}
    ${options(t, d, "route")}${options(t, d, "role")}
    <p class="caption">${t.separate}</p>
    <div id="verify-regulator">${resources(t, d.route, true)}</div>`;
}
function rowPreview(t, d) {
  const row = Identity.permitRow(d.row);
  if (!row) return html`${/[^ \t]/.test(d.row) ? t.invalidRow : null}`;
  return html`${t.pasted} · <strong>${row.permit}</strong> · ${t[row.status]} · ${row.temporary ? t.temporary : t.permanent}`;
}

const sideFields = {
  name: "registryName",
  phone: "registryPhone",
  dot: "registryNumber",
  permit: "registryNumber",
};
function pastedValue(t, d, key) {
  const source = Identity.fromListing(d, key);
  return source ? `${t.pasted} · ${source}` : "";
}
// An impossible date is already a blocking issue. Keep its explanation
// beside any earlier restriction, without repeating the same alert.
export function dateMessage(stamp, lang) {
  const result = Identity.dataDate(stamp, lang);
  if (!result || result.note === "dataInvalid") return null;
  const t = labels(lang);
  return html`${result.label ? html`<p>${t.dataDay} · <strong>${result.label}</strong></p>` : null}
  ${result.note === "dataFuture" ? warning(t[result.note]) : html`<p class="caption">${t[result.note]}</p>`}`;
}
function listingNote(t, d, lang) {
  if (!d.listing) return html``;
  const status = d.listing.permit;
  return html`<p class="caption">${t[d.listing.kind]}${status ? html` · ${t[status.status]} · ${status.temporary ? t.temporary : t.permanent}` : null}</p>${dateMessage(d.listing.stamp, lang)}`;
}
function discrepancies(t, d) {
  return html`${Identity.previewIssues(d).map((key) => warning(t[key]))}`;
}
// A warning about copied rows cannot fill a blank. Keep the paper number
// and any personal details out of the rendered text and live region.
export function permitRows(multiple, paper, lang = "en") {
  const t = labels(lang);
  const { note, indices } = Identity.comparePermits(multiple, paper);
  return html`<p>${t.severalIntro}</p>
    ${multiple.accountInactive ? warning(t.inactiveAccount) : null}
    ${warning(t[note])}
    <p class="caption">${t.severalHeading}</p>
    <ul class="permit-rows">
      ${multiple.rows.map(
        ({ permit, status, temporary }, i) => html`<li>
        <strong>${permit}</strong> · ${t[status]} · ${t[temporary ? "temporary" : "permanent"]}
        ${indices.includes(i) ? html`<strong>${t.writtenMark}</strong>` : null}
      </li>`,
      )}
    </ul>
    ${multiple.rows.some((row) => row.temporary) ? html`<p>${t.needTerm}</p>` : null}
    <p>${t.severalAsk}</p>`;
}

const previousRows = new WeakMap();
export function updateRows(target, multiple, paper, lang) {
  const panel = permitRows(multiple, paper, lang);
  const html = U.content(panel);
  // Comparing the next digit should not repeat an unchanged announcement.
  if (previousRows.get(target) === html) return;
  U.mount(target, panel);
  previousRows.set(target, html);
}

function preview(t, d, number, lang) {
  if (!d.pasted) return html``;
  const item = d.listing;
  return html`<div class="verify-pairs">
    ${
      item
        ? html`<h3>${t.preview}</h3>
      ${listingNote(t, d, lang)}
      <dl>${[
        ["name", item.name],
        [number, item.number],
        ["phone", item.phone ?? t.noOffice],
      ].map(([key, text]) => html`<div><dt>${t[key]}</dt><dd>${text}</dd></div>`)}</dl>
      <div role="status" id="listing-issues">${discrepancies(t, d)}</div>
      ${item.stamp?.kind === "impossible" ? null : U.check("useListing", t.useListing, d.usingListing)}`
        : d.multiple
          ? html`<h3>${t.several}</h3><div role="status" id="permit-review">${permitRows(d.multiple, d.offerNumber, lang)}</div>`
          : warning(t.noListing)
    }
    ${button("verifyRemove", t.forgetListing, "plain")}
  </div>`;
}
function listing(t, d, number, lang) {
  if (!number) return null;
  return html`<div class="verify-listing">
    <details id="listing-control">
      <summary>${number === "permit" ? t.pasteWA : t.pasteUS}</summary>
      <p>${number === "permit" ? t.selectWA : t.selectUS}</p>
      <p class="caption" id="listing-hint">${t.recordHint}</p>
      <label class="field"><span>${t.target}</span>
        <textarea id="listing-paste" rows="2" autocorrect="off" autocapitalize="none" autocomplete="off" spellcheck="false" aria-describedby="listing-hint"></textarea>
      </label>
    </details>
    <div id="listing-preview" tabindex="-1">${preview(t, d, number, lang)}</div>
  </div>`;
}
function updateCopy(state, form) {
  const { d, lang } = state,
    t = labels(lang);
  for (const key of new Set(Object.values(sideFields))) {
    const hint = form.querySelector(`#copy-${key}`);
    if (hint) hint.textContent = pastedValue(t, d, key);
  }
  if (d.multiple) {
    const rows = form.querySelector("#permit-review");
    if (rows) updateRows(rows, d.multiple, d.offerNumber, lang);
  }
  const issues = form.querySelector("#listing-issues");
  if (issues) U.mount(issues, discrepancies(t, d));
}
function applySelection(state, form, text) {
  const { lang, d } = state,
    t = labels(lang);
  const control = form.querySelector("#listing-control");
  if (!control) return;
  const target = form.querySelector("#listing-preview");
  state.d = text === null ? Identity.removeListing(d) : Identity.paste(d, text);
  form.querySelector("#listing-paste").value = "";
  control.open = false;
  U.mount(target, preview(t, state.d, d.route === "wa" ? "permit" : "dot", lang));
  updateCopy(state, form);
  const destination = state.d.pasted ? target : control.querySelector("summary");
  destination.focus({ preventScroll: true });
  destination.scrollIntoView({ block: "nearest" });
}
export function remove(state, form) {
  if (state.step === 1 && state.d.pasted) applySelection(state, form, null);
}
// Handle a deliberate paste only. The raw block is never put in the DOM or
// retained in the worksheet. A single-line input could otherwise join lines.
export function handlePaste(state, event, dialog) {
  const field = event.target;
  const target = field.id === "listing-paste";
  if (target) event.preventDefault();
  if (state.step !== 1 || !field.form) return;
  if (!target && !Identity.detailFields.includes(field.name)) return;
  if (target && dialog) {
    const form = dialog.querySelector("#modal");
    const control = form?.querySelector("#listing-control");
    if (
      event.type !== "paste" ||
      !dialog.open ||
      form !== field.form ||
      !dialog.contains(field) ||
      field !== form.querySelector("#listing-paste") ||
      field.disabled ||
      field.hidden ||
      !control?.open ||
      control.hidden
    )
      return;
  }
  let value;
  try {
    const text = event.clipboardData?.getData("text/plain");
    if (typeof text === "string") value = text;
  } catch {
    // An unreadable replacement withdraws any previous preview. Never
    // show an error from the clipboard, which may contain private text.
  }
  if (target) {
    applySelection(state, field.form, value ?? "");
    return;
  }
  const plain = field.name === "row" ? value?.replaceAll("\t", "") : value;
  if (
    value &&
    !/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/u.test(plain) &&
    value.length + field.value.length - (field.selectionEnd - field.selectionStart) <=
      field.maxLength
  )
    return;
  event.preventDefault();
  field.value = "";
  input(state, field, true);
}

function details(t, d, lang) {
  const number = d.route === "wa" ? "permit" : d.route === "us" ? "dot" : null;
  function fields(side) {
    function field(suffix, label) {
      const key = `${side}${suffix}`;
      const pasted = side === "registry";
      const invalid = d[key].includes("�");
      return html`<label class="field"><span>${t[label]}</span>
      <input name="${key}" type="text" autocomplete="off" autocapitalize="none" autocorrect="off" spellcheck="false"
        ${label === "phone" ? html`inputmode="tel"` : null} value="${invalid ? "" : d[key]}" aria-invalid="${invalid ? "true" : "false"}" aria-label="${t[side]} · ${t[label]}" maxlength="512" aria-describedby="problem-${key}${pasted ? ` copy-${key}` : ""}">
        ${pasted ? html`<small id="copy-${key}">${pastedValue(t, d, key)}</small>` : null}
        <small class="verify-note" role="status" id="problem-${key}">${invalid ? t.oneLine : null}</small></label>`;
    }
    return U.group(
      t[side],
      html`${side === "registry" ? listing(t, d, number, lang) : null}${field("Name", "name")}
      ${number ? field("Number", number) : null}${field("Phone", "phone")}`,
    );
  }
  return html`<p>${t.optional}</p>
    ${fields("offer")}${fields("registry")}
    ${
      number === "permit"
        ? html`<label class="field"><span>${t.row}</span>
      <textarea rows="2" name="row" maxlength="1024" autocorrect="off" autocapitalize="none" spellcheck="false" aria-describedby="verify-hint">${d.row === "�" ? "" : d.row}</textarea>
      <small id="verify-hint">${t.rowHint}</small></label>
      <p class="caption" id="verify-row" role="status">${rowPreview(t, d)}</p>`
        : null
    }
    ${resources(t, d.route, false)}`;
}
function summary(t, d, final, lang) {
  const result = Identity.report(d);
  const list = (title, items) =>
    html`<div><strong>${t[title]}</strong><ul>${items.map((k) => html`<li>${t[k]}</li>`)}</ul></div>`;
  return html`${
    result.alerts.length
      ? warning(
          list(
            "pause",
            result.alerts.map((k) => Identity.displayAlert(d, k)),
          ),
        )
      : null
  }
    ${!final && d.changed ? html`<p class="caption">${t.changed}</p>` : null}
    ${final && result.tasks.length ? list("questions", result.tasks) : null}
    <div class="verify-pairs"><h3>${t.pairHeading}</h3>
    <dl>${Object.entries(result.pairs).map(([key, status]) => html`<div><dt>${t[key]}${Identity.fromListing(d, sideFields[key]) ? html`<small> · ${t.pasted}</small>` : null}</dt><dd>${t[status]}</dd></div>`)}</dl>
    ${result.row ? html`<p>${rowPreview(t, d)}</p>` : null}${d.listing ? html`<strong>${t.pasted}</strong>${listingNote(t, d, lang)}` : null}</div>`;
}
function call(t, d, lang) {
  return html`<div id="verify-compared">${summary(t, d, false, lang)}</div>
    ${U.check("source", t.source, d.source)}
    ${options(t, d, "authority")}${options(t, d, "complaints")}
    <div class="verify-script"><strong>${t.safeCall}</strong><p>${t.script}</p></div>
    ${options(t, d, "response")}${resources(t, d.route, false)}`;
}
function result(t, d, lang) {
  return html`${summary(t, d, true, lang)}<p><strong>${t.reminder}</strong></p>
    ${signs(t)}
    <div class="verify-script"><strong>${t.safeCall}</strong><p>${t.script}</p></div>
    ${resources(t, d.route, false)}${button("verifyRestart", t.another, "outline")}`;
}
export function sheet(d = Identity.blank(), lang = "en", step = 0) {
  const t = labels(lang),
    title = t[steps[step]];
  const label = step === 3 ? t.close : step === 2 ? t.review : t.next;
  const swap =
    lang === "en" ? html`<span lang="es">Español</span>` : html`<span lang="en">English</span>`;
  const body = html`<div class="sheet-top"><h2 id="sheet-title" tabindex="-1">${title}</h2>${iconBtn("close", t.close, "close")}</div>
    <form id="modal" autocomplete="off" class="verify">
      <div class="sheet-body">
        <div class="line"><span class="caption">${step + 1} / 4</span>${button("verifyLanguage", swap, "outline small")}</div>
        ${[first, details, call, result][step](t, d, lang)}
        <p class="error" tabindex="-1" role="alert" hidden></p>
      </div>
      <div class="sheet-actions">
        ${step ? button("verifyBack", t.back, "plain") : null}
        <button type="submit" class="solid">${label}</button>
      </div>
    </form>`;
  return { title, label, temporary: true, verify: { d, lang, step }, body };
}
export function advance({ d, lang, step }, action) {
  switch (action) {
    case "verifyLanguage":
      return sheet(d, lang === "en" ? "es" : "en", step);
    case "verifyBack":
      return sheet(d, lang, Math.max(0, step - 1));
    case "verifyRestart":
      return sheet(Identity.blank(), lang);
    default:
      return step < 3 ? sheet(d, lang, step + 1) : null;
  }
}
export function input(state, el, invalidPaste = false) {
  const { form, name } = el;
  if (el.type === "radio" && !el.checked) return;
  if (el.id === "listing-paste") {
    el.value = "";
    return;
  }
  const d =
    name === "useListing"
      ? Identity.useListing(state.d, el.checked)
      : Identity.change(
          state.d,
          name,
          invalidPaste ? "�" : el.type === "checkbox" ? el.checked : el.value,
        );
  if (d === state.d) return;
  state.d = d;
  const t = labels(state.lang);
  if (name === "route")
    U.mount(form.querySelector("#verify-regulator"), resources(t, d.route, true));
  if (state.step === 1) {
    updateCopy(state, form);
    if (Identity.detailFields.includes(name) && name !== "row") {
      const error = form.querySelector(`#problem-${name}`);
      const invalid = d[name].includes("�");
      el.setAttribute("aria-invalid", String(invalid));
      if (error) error.textContent = invalid ? t.oneLine : "";
    }
  }
  if (name === "row") U.mount(form.querySelector("#verify-row"), rowPreview(t, d));
  if (state.step === 2) {
    for (const key of ["authority", "complaints", "response"]) {
      form.elements.namedItem(key).value = d[key];
    }
    U.mount(form.querySelector("#verify-compared"), summary(t, d, false, state.lang));
  }
}
