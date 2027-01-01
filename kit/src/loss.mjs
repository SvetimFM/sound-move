import * as E from "./engine.mjs";
import * as Protection from "./protection.mjs";
import * as U from "./ui.mjs";

const { html, icon, check, input } = U;
function copy(lang) {
  return Object.fromEntries(
    Object.entries(Protection.words).map(([id, words]) => [id, words[lang === "es" ? 1 : 0]]),
  );
}
export function link() {
  return U.button("loss", Protection.words.openGuide[0], "link", "help");
}
function select(t, d, name) {
  return U.select(
    `loss-${name}`,
    t[name],
    d[name],
    Object.fromEntries(Protection.choices[name].map((id) => [id, t[id]])),
  );
}
function decimal(n) {
  return n % 100 ? (n / 100).toFixed(2) : String(n / 100);
}
function dollars(a, b) {
  return a === b ? E.dollars(a) : `${E.dollars(a)} – ${E.dollars(b)}`;
}
export function result(d, lang) {
  const t = copy(lang);
  const answer = Protection.assess(d);
  if (answer.state === "guide") return null;
  if (!answer.example) return html`<p class="error" role="alert">${t[answer.state]}</p>`;
  const x = answer.example;
  const weight = x.low === x.high ? decimal(x.low) : `${decimal(x.low)}–${decimal(x.high)}`;
  return html`<div class="paperwork">
   <h3>${t.example}</h3><p class="caption">${t.formula}</p>
   ${U.datalist([[`${decimal(x.rate)}¢ × ${weight} lb`, dollars(x.min, x.max)]])}
   ${x.rounded ? html`<p class="caption">${t.rounding}</p>` : null}
   ${
     x.price === null
       ? html`<p>${t.priceNone}</p>`
       : html`
      ${U.datalist([[t.price.split(" ·")[0], E.dollars(x.price)], ...(x.gapMax ? [[t.gap, dollars(x.gapMin, x.gapMax)]] : [])])}
      ${x.gapMax ? null : html`<p>${t.reaches}</p>`}`
   }
   <p class="caption">${t.limits}</p></div>`;
}
export function values(fd, changed = "") {
  const d = Protection.empty();
  for (const [k, options] of Object.entries(Protection.choices)) {
    const v = fd.get(`loss-${k}`);
    if (options.includes(v)) d[k] = v;
    if (changed === `loss-${k}`) return d;
  }
  if (Protection.eligible(d)) {
    d.one = fd.has("loss-one");
    d.range = fd.has("loss-range");
    for (const k of ["rate", "low", "price", ...(d.range ? ["high"] : [])]) {
      const v = fd.get(`loss-${k}`);
      d[k] = typeof v === "string" ? v : "";
    }
  }
  return d;
}

export function sheet(d = Protection.empty(), lang = "en", attempted = false) {
  const t = copy(lang);
  const other = lang === "es" ? "en" : "es";
  const route = Protection.routes[d.route];
  const amount = Protection.eligible(d);
  const decimalEntry = { mode: "decimal", max: 32 };
  return html`
 <div class="sheet-top"><h2 id="loss-title" tabindex="-1">${t.title}</h2>
   <button type="button" class="plain square" data-loss="done" aria-label="${t.close}">${icon("close")}</button></div>
 <form id="loss-guide" autocomplete="off" novalidate>
 <div class="sheet-body">
  <div class="line"><h3>${t.subtitle}</h3><button type="button" class="link" data-loss="language" lang="${other}">${other === "es" ? "En español" : "English"}</button></div>
  <p>${t.intro}</p>
  ${select(t, d, "route")}
  <div class="loss-notes">${route.steps.map((k) => html`<p>${t[k]}</p>`)}</div>
  ${select(t, d, "kind")}
  <p>${t[Protection.ask[d.kind]]}</p>
  ${
    amount
      ? html`<fieldset><legend>${t.optional}</legend>
    <p class="caption">${t.oneHint}</p>
    ${check("loss-one", t.one, d.one)}
    ${input("loss-rate", t.rate, d.rate, { ...decimalEntry, hint: d.route === "interstate" ? t.centsTip : t.waUnits })}
    ${check("loss-range", t.range, d.range)}
    ${input("loss-low", d.range ? t.light : t.exact, d.low, decimalEntry)}
    ${d.range ? input("loss-high", t.heavy, d.high, decimalEntry) : null}
    ${input("loss-price", t.price, d.price, { ...decimalEntry, hint: t.decimal })}
    <button type="submit" class="solid">${t.calculate}</button>
    <div id="loss-result" tabindex="-1" ${attempted ? "" : "hidden"}>${attempted ? result(d, lang) : null}</div>
  </fieldset>`
      : null
  }
  <p class="caption">${t.recordNote}</p>
  <h3>${t.links}</h3>
  <div class="street-guides">${route.links.map((id) => html`<a class="out" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer" href="${Protection.sites[id]}">${t[id]}${icon("share")}<span class="sr"> (${lang === "es" ? "abre otra pestaña" : "opens a tab"})</span></a>`)}</div>
  <p class="caption">${t.privacy}</p>
 </div>
 <div class="sheet-actions"><button type="button" class="plain" data-loss="done">${t.done}</button></div>
 </form>`;
}

// Its own native dialog preserves any unsubmitted editor underneath.
// Neither the entry point nor this controller takes a move as input.
export function controller(dialog) {
  function reset() {
    U.clearDialog(dialog);
  }
  function draw(d, lang, reveal = false, target = "") {
    const previous = dialog.querySelector(".sheet-body")?.scrollTop ?? 0;
    dialog.lang = lang;
    U.mountDialog(dialog, sheet(d, lang, reveal), "loss-title");
    if (!dialog.open) dialog.showModal();
    const next =
      dialog.querySelector("#loss-guide").elements.namedItem(target) ??
      dialog.querySelector("#loss-title");
    const focus = reveal ? dialog.querySelector("#loss-result") : next;
    if (target) dialog.querySelector(".sheet-body").scrollTop = previous;
    focus.focus({ preventScroll: true });
    if (target || reveal) focus.scrollIntoView({ block: reveal ? "start" : "nearest" });
  }
  dialog.addEventListener("cancel", (event) => {
    event.preventDefault();
    reset();
  });
  dialog.addEventListener("click", (event) => {
    const el = event.target.closest("button[data-loss]");
    if (!el) return;
    event.preventDefault();
    if (el.dataset.loss === "done") reset();
    else {
      const form = dialog.querySelector("#loss-guide");
      draw(
        values(new FormData(form)),
        dialog.lang === "en" ? "es" : "en",
        !!form.querySelector("#loss-result:not([hidden])"),
      );
    }
  });
  dialog.addEventListener("input", () => {
    const output = dialog.querySelector("#loss-result");
    if (output) {
      output.hidden = true;
      output.replaceChildren();
    }
  });
  dialog.addEventListener("change", (event) => {
    const el = event.target;
    if (["loss-route", "loss-kind", "loss-range"].includes(el.name)) {
      draw(values(new FormData(el.form), el.name), dialog.lang, false, el.name);
    }
  });
  dialog.addEventListener("submit", (event) => {
    event.preventDefault();
    event.stopPropagation();
    const output = dialog.querySelector("#loss-result");
    if (!output) return;
    U.mount(output, result(values(new FormData(event.target)), dialog.lang));
    output.hidden = false;
    output.focus({ preventScroll: true });
    output.scrollIntoView({ block: "start" });
  });
  return { open: (language) => draw(Protection.empty(), language === "es" ? "es" : "en"), reset };
}
