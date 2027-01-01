import * as Clean from "./cleanout.mjs";
import * as Disposal from "./cleanoutdata.mjs";
import * as Markup from "./markup.mjs";

const { html, mount } = Markup;

export function launch(lang = "en") {
  return html`<button type="button" class="link" data-act="cleanStart" data-id="${lang}"><span lang="${lang}">${Clean.text("open", lang)}</span></button>`;
}
const alt = (lang) => (lang === "es" ? "en" : "es");
function button(id, text, style = "", disabled = false) {
  return html`<button type="button" class="co-button ${style}" data-act="clean" data-id="${id}" ${disabled ? "disabled" : null}>${text}</button>`;
}
function link(url, label, t) {
  return html`<a class="co-out" href="${url}" rel="noopener noreferrer" referrerpolicy="no-referrer" target="_blank">${label} <span aria-hidden="true">↗</span><span class="co-sr"> (${t("newTab")})</span></a>`;
}
const source = (key, t) => link(Disposal.sources[key], t(key), t);
function phone(key) {
  return html`<a class="co-number" href="tel:+1${Disposal.phones[key].replaceAll("-", "")}">${Disposal.phones[key]}</a>`;
}

function urgent(t) {
  return html`<p class="co-alert"><strong>${t("emergency")}</strong> ${t("urgent")}</p>`;
}
function help(t) {
  return html`<div class="co-contact">
   <strong>${t("help")}</strong>
   ${phone("county")}
   <p class="co-meta">${t("hours")}</p>
  </div>`;
}
function compact(t) {
  return html`<div class="co-quick"><strong>${t("help")}</strong>${phone("county")}</div>`;
}
function atHome(t, expand = false) {
  const body = html`<p>${t("access")}</p><p>${t("excludes")}</p>${source("locations", t)}`;
  return expand
    ? html`<section class="co-together"><h3>${t("home")}</h3>${body}</section>`
    : html`<details><summary>${t("home")}</summary>${body}</details>`;
}
function call(t, lang, print = false) {
  const q = html`<p class="co-script">“${t("script")}”</p>`;
  return html`<section class="co-together"><h3>${t("say")}</h3>${q}
    ${
      print
        ? null
        : html`<details><summary>${t("interpreter")}</summary>
     <p class="co-script" lang="${alt(lang)}">“${Clean.text("script", alt(lang))}”</p></details>`
    }
  </section>`;
}
function refs(t, lang) {
  return html`<details class="co-sources"><summary>${t("references")}</summary>
    <p>${t("notes")}</p><p>${t("instructions")}</p>
    <div class="co-links">${["products", "locations", "mobile", "station", "fire", "warningSigns", "spill", "carrier"].map((k) => source(k, t))}</div>
  </details>
  <p class="co-meta co-ver">${t("checked")} · ${Clean.displayDay(Disposal.checked, lang)}</p>`;
}

function resultRow(item, t, i) {
  const path = item.path;
  return html`<article class="co-answer"><h4>${item.label[i]}</h4>
    ${path === "county" || path === "ask" ? null : html`<div class="co-route">${source(path, t)}${phone(path)}</div>`}
    <p>${item.guidance[i]}</p>
    ${link(item.source, html`${t("rule")}<span class="co-sr"> · ${item.label[i]}</span>`, t)}
  </article>`;
}

function hours(d, t, today, printing = false) {
  const { lang, day } = d;
  const timing = Clean.dates(day, today);
  const cells = timing.sites.map((slot) => {
    const site = Disposal.sites.find((s) => s.id === slot.id);
    const closed = slot.hours === "closed" || slot.hours === "holiday";
    return html`<li class="co-location">
      <div><strong>${site.name}</strong><p>${site.address}</p></div>
      <div class="co-slot">
      <strong class="${closed ? "co-off" : ""}">${t(slot.hours)}</strong>
      ${closed ? html`<p>${slot.next ? html`${t("next")} · ${Clean.displayDay(slot.next.day, lang)} · ${t(slot.next.hours)}` : t("wait")}</p>` : null}
      </div>
    </li>`;
  });
  const step = (k, delta) =>
    button(
      k,
      t(k),
      "co-move",
      !Clean.current(Clean.shift(day, delta)) || Clean.shift(day, delta) < today,
    );
  return html`${!printing && Clean.current(today) ? html`<div class="co-datebuttons">${step("earlier", -1)}${button("today", t("today"), "co-move")}${step("later", 1)}</div>` : null}
    ${
      timing.reason
        ? html`<p class="co-alert" role="status">${t(timing.reason)}</p>`
        : html`<h4 class="co-day" tabindex="-1">${Clean.displayDay(day, lang)}</h4><ul class="co-destinations">${cells}</ul>`
    }
  `;
}
function destinations(d, t, today, printing) {
  return html`<section class="co-when">
    <h3>${printing ? t("site") : t("when")}</h3>
    <p class="co-meta">${t("timing")}</p>
    ${
      printing || !Clean.current(today)
        ? null
        : html`<label class="co-date"><span>${t("date")}</span>
      <input type="date" id="co-calendar" autocomplete="off" value="${Clean.validDay(d.day) ? d.day : ""}"
             min="${today}" max="${Disposal.reviewBy}"></label>`
    }
    <div ${printing ? null : html`id="co-times" aria-live="polite"`}>${hours(d, t, today, printing)}</div>
    <p class="co-meta">${t("queue")}</p>
    <p class="co-note">${t("correction")}</p>
    <div class="co-links">${source("locations", t)}${source("station", t)}${source("mobile", t)}</div>
  </section>`;
}

function results(d, t, today, printing = false) {
  const { lang } = d;
  const i = lang === "es" ? 1 : 0;
  const selected = Clean.answers(d.selected);
  const mixed = selected.ask.length + selected.other.length > 0;
  return html`${printing ? null : html`<div class="co-reviewtop"><h3>${t("group")}</h3>${button("edit", t("choose"), "co-move")}</div>`}
    ${["ask", "other", "county"].map((k) =>
      selected[k].length
        ? html`<section class="co-group" data-route="${k}"><h3>${t(k)}</h3>
        ${k === "county" ? html`${mixed ? html`<p class="co-section-note">${t("alt")}</p>` : null}<p>${t("locationsIntro")}</p>` : null}
        ${selected[k].map((item) => resultRow(item, t, i))}
        ${k === "county" ? destinations(d, t, today, printing) : null}
       </section>`
        : null,
    )}
    ${selected.county.length || selected.ask.length ? atHome(t, printing) : null}
    ${call(t, lang, printing)}
    ${
      printing
        ? null
        : html`<section class="co-preview" hidden>
      <h3 tabindex="-1" aria-describedby="co-privacy">${t("beforePrint")}</h3>
      <p class="co-meta" id="co-privacy">${t("privacy")}</p>
      <button type="button" class="co-button co-go" aria-describedby="co-privacy" data-act="clean" data-id="print">${t("print")}</button>
    </section>`
    }
  `;
}

function choices(d, t) {
  const i = d.lang === "es" ? 1 : 0;
  return html`<fieldset class="co-pick">
    <legend>${t("prompt")}</legend><p class="co-meta">${t("pick")}</p>
    <div class="co-options">${Disposal.products.map(
      (p) => html`
     <button type="button" data-act="clean" data-id="toggle" data-extra="${p.id}" aria-pressed="${d.selected.includes(p.id) ? "true" : "false"}">
       <span class="co-mark" aria-hidden="true">✓</span><span>${p.label[i]}</span>
     </button>`,
    )}</div></fieldset>`;
}

function language(t, lang) {
  return button("language", html`<span lang="${alt(lang)}">${t("lang")}</span>`, "co-move");
}
function footer(d, t) {
  return d.show
    ? html`${button("edit", t("choose"), "co-move")}${button("preview", t("preview"), "co-go")}`
    : html`<span class="co-count" role="status">${t("selected")} · ${d.selected.length}</span>
     ${button("review", t("review"), "co-go", !d.selected.length)}`;
}

export function sheet(d, today = Clean.seattleDay(), backLabel = null) {
  const t = Clean.words(d.lang);
  const title = d.show ? t("group") : t("title");
  const body = html`<div class="sheet-top co-top">
    <h2 id="sheet-title" tabindex="-1">${title}</h2>
    ${language(t, d.lang)}
    <button type="button" class="co-button co-move" data-act="close">${backLabel ?? t("close")}</button>
   </div>
   <div id="modal" role="group" aria-labelledby="sheet-title">
   <div class="sheet-body co">
    <p class="co-kicker">${t("place")}</p>
    ${urgent(t)}
    ${compact(t)}<p class="co-meta">${t("hours")}</p>
    ${d.show ? results(d, t, today) : html`${choices(d, t)}${atHome(t)}${call(t, d.lang)}`}
    <p class="co-meta">${t("household")}</p>
    ${refs(t, d.lang)}
    ${button("clear", t("reset"), "co-move")}
   </div>
   <div class="sheet-actions co-actions">${footer(d, t)}</div></div>`;
  return { title, temporary: true, intake: true, cleanout: d, checkedToday: today, body };
}

export function paper(d, today = Clean.seattleDay()) {
  const t = Clean.words(d.lang);
  return html`<section class="co co-paper" lang="${d.lang}">
    <p class="co-kicker">${t("place")} · ${t("tool")}</p>
    <h2>${t("title")}</h2>
    ${urgent(t)}${compact(t)}<p class="co-meta">${t("hours")}</p>
    ${d.show ? results(d, t, today, true) : html`<p>${t("selectOne")}</p>${call(t, d.lang, true)}${atHome(t, true)}`}
    <p class="co-meta">${t("household")} ${t("instructions")}</p>
    <p class="co-meta">Homer · ${t("checked")} · ${Clean.displayDay(Disposal.checked, d.lang)} · kingcounty.gov</p>
  </section>`;
}

// Inline artwork is local and decorative. All functions remain available
// without images, fonts, cookies or a server.
function stillLife() {
  return html`<svg class="co-art" width="282" height="126" viewBox="0 0 282 126" fill="none" aria-hidden="true" focusable="false">
  <ellipse cx="139" cy="110" rx="129" ry="9" fill="currentColor" opacity=".13"/>
  <g stroke="#173d34" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round">
    <path d="M31 25 88 12 141 33l-10 69-52 11-48-17Z" fill="#e1af6c"/>
    <path d="m31 25 51 16 59-8m-59 8-3 72" />
    <path d="m31 25-18 16 51 17 18-17m0 0 18 15 59-9-18-14" fill="#f7d296"/>
    <path d="m62 23 27-6 32 14-27 4Z" fill="#94643c" stroke-width="1.8"/>
    <g transform="rotate(13 201 62)">
      <path d="M195 82c0-18-21-23-21-45a27 27 0 1 1 54 0c0 22-21 27-21 45Z" fill="#fed86c"/>
      <path d="M188 32q2-10 14-10" stroke="#fff5cd" stroke-width="5"/>
      <path d="M197 77h10v13l-6 3-6-3V77Zm-2 5h12m-12 4h12" fill="#c4d4c7"/>
    </g>
    <path d="M113 50h65v52c0 14-65 14-65 0Z" fill="#fcf6e7"/>
    <ellipse cx="145.5" cy="50" rx="32.5" ry="8" fill="#faecd1"/>
    <ellipse cx="145.5" cy="50" rx="25" ry="4" fill="#cc6845" stroke-width="1.5"/>
    <path d="M113 66q32 11 65 0v28q-31 11-65 0Z" fill="#da7651"/>
    <path d="M115 62c-11 24 63 35 61 0" stroke="#183e34"/>
    <path d="M147 58q-1 12 5 11c4-2 0-7 5-12" fill="#cc6845" stroke="none"/>
    <path d="M200 74h18v36h-18Zm5-4h8v4h-8Z" fill="#e9bb61"/>
    <path d="M200 84h18v26h-18Z" fill="#438b78"/>
    <path d="M229 60h20v50h-20Zm6-5h8v5h-8Z" fill="#f1ba5c"/>
    <path d="M229 74h20v36h-20Z" fill="#316e62"/>
    <path d="M236 67h6m-3-3v6m-34 9h8" stroke-width="2"/>
  </g></svg>`;
}

export function page(d, today = Clean.seattleDay()) {
  const { lang, show } = d;
  const t = Clean.words(lang);
  return html`<main class="co co-stand" lang="${lang}">
  <header class="co-brand">
    <span class="co-brandname"><b>Homer</b><span>${t("place")}</span></span>
    ${language(t, lang)}
  </header>
  <div class="co-lead">
    <div><p class="co-kicker">${t("tool")}</p><h1 tabindex="-1">${t("title")}</h1>
    ${show ? null : html`<p class="co-deck">${t("summary")}</p>`}</div> ${stillLife()}
  </div>
  ${urgent(t)}
  <div class="co-main">
    <div class="co-work">
      <div class="co-mobile">${compact(t)}</div>
      ${show ? results(d, t, today) : choices(d, t)}
      <div class="co-actions">${footer(d, t)}</div>
    </div>
    <aside>${help(t)}
     <p>${t("household")}</p>
     ${!show || (!Clean.answers(d.selected).county.length && !Clean.answers(d.selected).ask.length) ? atHome(t) : null}
     ${!show ? call(t, lang) : null}
     ${refs(t, lang)}
     ${button("clear", t("clear"), "co-move")}
    </aside>
  </div></main>`;
}
export function fallback(lang) {
  const t = Clean.words(lang);
  return html`<section class="co co-basic" lang="${lang}">
    <p class="co-kicker">${t("place")}</p><h2>${t("title")}</h2>
    ${urgent(t)}${help(t)}
    <p>${t("fallback")}</p>
    <p>${t("household")}</p>
    <div class="co-links">${source("products", t)}${source("locations", t)}</div>
    ${["paint", "medicine", "sharps"].map((key) => html`<div class="co-route">${source(key, t)} ${phone(key)}</div>`)}
    <p>${t("correction")}</p>${atHome(t, true)}
    <p class="co-meta">${t("checked")} · ${Clean.displayDay(Disposal.checked, lang)}</p>
  </section>`;
}

export function refreshDay(root, d, today = Clean.seattleDay(), focus = false) {
  const box = root.querySelector("#co-times");
  if (!box) return;
  const field = root.querySelector("#co-calendar");
  if (field) {
    field.min = Clean.current(today) ? today : "";
    field.disabled = !Clean.current(today);
    if (focus) field.value = Clean.validDay(d.day) ? d.day : "";
  }
  mount(box, hours(d, Clean.words(d.lang), today));
  if (focus) (box.querySelector(".co-day") ?? field)?.focus({ preventScroll: true });
}
export function calendar(root, d, field) {
  if (!d?.show || field?.id !== "co-calendar" || !root.contains(field)) return d;
  const updated = Clean.change(d, "date", field.value);
  refreshDay(root, updated);
  return updated;
}

export function operate(root, d, key, extra, trigger, render) {
  if (!d || !trigger || !root.contains(trigger)) return d;
  const today = Clean.seattleDay();
  const next = Clean.change(d, key, extra, today);
  switch (key) {
    case "preview": {
      if (!d.show) return d;
      const box = root.querySelector(".co-preview");
      box.hidden = false;
      box.querySelector("h3").focus({ preventScroll: true });
      box.scrollIntoView({ block: "center" });
      return d;
    }
    case "toggle": {
      if (d.show || !Disposal.products.some((p) => p.id === extra)) return d;
      trigger.setAttribute("aria-pressed", String(next.selected.includes(extra)));
      const count = next.selected.length;
      root.querySelector(".co-count").textContent = `${Clean.text("selected", d.lang)} · ${count}`;
      root.querySelector('[data-id="review"][data-act="clean"]').disabled = !count;
      break;
    }
    case "earlier":
    case "later":
    case "today":
      if (!d.show) return d;
      refreshDay(root, next, today, true);
      break;
    case "language":
    case "review":
    case "edit":
    case "clear":
      render(next);
      break;
    default:
      return d;
  }
  return next;
}
