// This separate dialog can cover a half-written bill, quote or message.
// It never accepts a move object, editor text, storage or network access.
import * as Aid from "./assistance.mjs";
import * as FileWords from "./filewords.mjs";
import * as PayPanel from "./paypanel.mjs";
import * as Pickup from "./pickup.mjs";
import * as PickupView from "./pickupview.mjs";
import * as RepriceView from "./repriceview.mjs";
import * as Reprice from "./repricing.mjs";
import * as TT from "./truckwords.mjs";
import * as U from "./ui.mjs";
import * as Wt from "./weightwords.mjs";

const { html, icon } = U;
const other = (lang) => (lang === "es" ? "en" : "es");
function words(lang) {
  return Object.fromEntries(
    Object.entries(Aid.words).map(([k, v]) => [k, v[lang === "es" ? 1 : 0]]),
  );
}

export function entry(compact = false) {
  return html`<div class="aid-entry ${compact ? "aid-small" : ""}">
    ${U.button("contacts", compact ? Aid.words.compact[0] : Aid.words.start[0], "link", "phone")}
    ${U.button("contacts", html`<span lang="es">${Aid.words.entryES[1]}</span>`, "link aid-es", null, "es")}
    </div>`;
}
export function detour(lang = "") {
  return html`<button type="button" class="plain square" data-act="contacts" data-id="${lang === "es" ? "es" : ""}" title="${Aid.words.compact[0]} · ${Aid.words.compact[1]}">
    ${icon("phone")}<span class="sr"><span lang="en">${Aid.words.compact[0]}</span> · <span lang="es">${Aid.words.compact[1]}</span></span></button>`;
}
function link(t, lang, key) {
  const url = key === "recover" && lang === "es" ? Aid.sites.recoverES : Aid.sites[key];
  return html`<a class="out" href="${url}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer">${t[key]}${icon("share")}<span class="sr"> (${t.external})</span></a>`;
}
function phone(t, key, name, hours, clock) {
  const n = Aid.phones[key];
  return html`<div class="aid-phone"><strong>${t[key]}</strong><a href="tel:${n}">
    <span>${icon("phone")}${n}</span> <small>${t[name]}</small></a><p>${t[hours]}<br>${t[clock]}</p></div>`;
}
export function phoneFor(lang, key) {
  const t = words(lang);
  if (key === "washington") return phone(t, key, "waName", "waHours", "waClock");
  if (key === "interstate") return phone(t, key, "federalName", "federalHours", "federalClock");
  return null;
}
function phoneList(t) {
  return html`${phone(t, "washington", "waName", "waHours", "waClock")}${phone(t, "interstate", "federalName", "federalHours", "federalClock")}`;
}
function contacts(t, first = null) {
  return html`<strong class="aid-danger">${t.danger}</strong>
  ${first ? html`<div class="aid-index">${first}</div>` : null}<p class="aid-reminder">${t.carrier}</p>
  <div class="aid-phones">${phoneList(t)}</div>`;
}

function options(t, lang, key, contents, live, expanded) {
  if (!live) return html`<section class="aid-leaf"><h3>${t[key]}</h3>${contents}</section>`;
  return html`<details data-aid-topic="${key}" ${expanded.includes(key) ? "open" : ""}><summary>${t[key]}</summary>
    <div class="aid-inside" lang="${lang}">${contents}</div></details>`;
}

function prompt(t, lang, key) {
  return html`<blockquote>“${t[key]}”</blockquote>
  ${lang === "es" ? html`<div class="aid-english"><strong>${t.show}</strong><p lang="en">“${Aid.words[key][0]}”</p></div>` : null}`;
}
function response(t, lang, key, live) {
  const intro =
    key === "sent"
      ? t.askProvider
      : ["pressure", "crew", "pickup"].includes(key)
        ? t.askOffice
        : t.ask;
  return html`<p>${t[`${key}Action`]}</p>${key === "higher" ? RepriceView.invitation(lang, live) : null}<strong class="aid-say">${intro}</strong>
    ${prompt(t, lang, `${key}Request`)}
    ${key === "pickup" ? PickupView.invitation(lang, live) : null}
    ${live && (key === "pressure" || key === "sent") ? PayPanel.invitation(lang, key) : null}
    ${key === "sent" ? link(t, lang, "recover") : key === "held" ? link(t, lang, "federalRefusal") : null}`;
}
function hours(t, lang) {
  return html`<div class="aid-hours">
    <div>
    ${link(t, lang, "waHelp")}<p class="caption">${t.waClosed}</p></div>
    <div>
    ${link(t, lang, "federalHelp")}${link(t, lang, "federalFAQ")}</div>
  </div><p class="caption">${t.posted}</p>`;
}
function body(lang, live, expanded = [], withContacts = true, editing = false, lead = null) {
  const t = words(lang);
  const w = Wt.language(lang);
  const weightHelp = html`<strong class="aid-say">${w("live")}</strong><p>${w("lead")}</p><blockquote>“${w("ask")}”</blockquote>
  ${lang === "es" ? html`<p lang="en">“${Wt.words.ask[0]}”</p>` : null}`;
  const topic = (key, children) => options(t, lang, key, children, live, expanded);
  const situation = (key) =>
    topic(key, html`${response(t, lang, key, live)}${key === "higher" ? weightHelp : null}`);
  const first = live && withContacts && !editing && Aid.topics.includes(lead) ? lead : null;
  return html`<div class="aid-content" lang="${lang}">
    ${withContacts ? contacts(t, first ? situation(first) : null) : null}
    <div class="aid-index">
      ${topic("emergency", html`<p>${t.language}</p>${link(t, lang, "cityEmergency")}`)}
      ${topic("limits", html`<p>${t.route}</p>`)}
      ${live && !editing ? html`<button type="button" class="outline aid-arrival" data-aid="truck">${TT.words.entry[lang === "es" ? 1 : 0]}${icon("arrow")}</button>` : null}
      ${live && !editing ? html`<button type="button" class="link" data-aid="weight">${w("live")}${icon("arrow")}</button>` : null}
      <h3 class="aid-intro">${t.issue}</h3>
      ${Aid.topics.filter((key) => key !== first).map(situation)}
      ${topic(
        "talk",
        html`<p lang="en">“${t.interpret}”</p>${prompt(t, lang, "call")}
      <p>${t.incidentDay}</p><ul><li>${t.waFacts}</li><li>${t.billNumber}</li></ul><p>${t.nextContact}</p>`,
      )}
      ${topic("keep", html`<ul>${Aid.evidence.map((key) => html`<li>${t[key]}</li>`)}</ul><p>${t.missing}</p>`)}
    </div>
    <h3 class="aid-intro">${t.online}</h3>
    ${hours(t, lang)}
    <p class="caption">${t.privacy}</p>
  </div>`;
}

export const phoneFile = "Moving day - Seattle.pdf";
const phoneTitle = (lang) => FileWords.text(lang)("phoneGuide");

// The urgent handout uses the formal Spanish address.
function checkWorksheet(lang) {
  const note =
    lang === "es"
      ? "En una hoja de prueba, escriba una palabra en una línea y una X en una casilla. Guarde una copia y vuelva a abrirla en el lector que va a usar. Si falta algo, use papel. Guarde las hojas llenas en privado."
      : FileWords.text(lang)("paperTest");
  return html`<p class="caption paper-test">${note}</p>`;
}

export function sheet(lang = "en", editing = false, expanded = [], lead = null) {
  const t = words(lang);
  return html`<div class="sheet-top aid-top">
    <h2 id="truck-title" tabindex="-1">${t.compact}</h2>
    <button type="button" class="link" lang="${other(lang)}" data-aid="switch">${lang === "es" ? "English" : "Español"}</button>
    <button type="button" class="plain square" data-aid="close" aria-label="${t.close}">${icon("close")}</button>
  </div>
  <div class="sheet-body aid-wrap">
    ${body(lang, true, expanded, true, editing, lead)}
    <div class="aid-next">
      ${editing ? null : html`<button class="solid" type="button" data-aid="more">${t.more}${icon("arrow")}</button>`}
      <button type="button" class="outline" data-aid="print">${icon("print")}${t.print}</button>
      <button type="button" class="link" data-aid="paper">${icon("file")}${t.paper}</button>
      <button type="button" class="link" data-aid="phone">${icon("file")}${phoneTitle(lang)}</button>
      <div role="status" id="aid-download"></div>
      ${checkWorksheet(lang)}
      <button type="button" class="plain" data-aid="close">${editing ? t.returnToWork : t.close}</button>
    </div>
  </div>`;
}
export function paper(lang = "en") {
  const t = words(lang);
  return html`<article lang="${lang}" class="aid-print"><h1>Homer · ${t.compact}</h1>${body(lang, false)}
    <p>utc.wa.gov/FileComplaint · complaint.fmcsa.dot.gov</p></article>`;
}
export function fallback(packets) {
  // The fallback is already in the HTML when opened without JavaScript.
  return html`<main tabindex="-1" id="main" class="frame aid-fallback">
   <h1>Homer · Seattle</h1>
   <div class="aid-jump"><a href="#truck-en">${Aid.words.compact[0]}</a><a href="#truck-es" lang="es">${Aid.words.entryES[1]}</a></div>
   ${["en", "es"].map((lang) => {
     const t = words(lang),
       suffix = lang.toUpperCase();
     return html`<article lang="${lang}" id="truck-${lang}" tabindex="-1">
         <h2>${t.compact}</h2>${contacts(t)}
         <p>${t.offline}</p>
         <a class="out" href="data:application/pdf;base64,${packets[suffix]}" download="Homer Seattle - ${suffix}.pdf">${icon("file")}${t.paper}</a>
         ${packets.phone ? html`<a class="out" href="data:application/pdf;base64,${packets.phone}" download="${phoneFile}">${icon("file")}${phoneTitle(lang)}</a>` : null}
         ${checkWorksheet(lang)}
         ${body(lang, false, [], false)}
         ${PayPanel.fallback(lang)}
       </article>`;
   })}
  </main>`;
}

export function controller(dialog, commands) {
  let lang = "en",
    lead = null,
    editing = false,
    price = null,
    pickup = null,
    worksheet = null,
    payment = null,
    payEntry = null,
    previous = [],
    controls = new WeakMap();

  // Keep the action, destination and owner together. A covered editor,
  // detached field or control moved into this dialog is not an answer.
  function issue(button) {
    const { aid, price: pick, pickup: choice } = button.dataset;
    const topic = button.closest("details");
    controls.set(button, {
      aid,
      pick,
      choice,
      parent: button.parentElement,
      topic,
      section: topic?.dataset?.aidTopic,
    });
  }
  function available(node, event = null) {
    if (!dialog.open || !dialog.contains(node) || node.disabled || node.isConnected === false)
      return false;
    const doc = dialog.ownerDocument;
    const focused = doc?.activeElement?.closest?.("dialog[open]");
    if (doc?.hidden || (focused && focused !== dialog)) return false;
    for (let parent = node; parent; parent = parent.parentElement) {
      if (
        parent.hidden ||
        parent.inert ||
        parent.disabled ||
        parent.getAttribute?.("aria-disabled") === "true" ||
        parent.getAttribute?.("aria-hidden") === "true"
      )
        return false;
      if (parent === dialog) break;
    }
    if (node.checkVisibility?.({ visibilityProperty: true, opacityProperty: true }) === false)
      return false;
    if (event?.detail > 0 && doc?.elementFromPoint && (event.clientX || event.clientY)) {
      const hit = doc.elementFromPoint(event.clientX, event.clientY);
      if (!hit || !node.contains(hit)) return false;
    }
    return true;
  }
  function issued(button, saved, event) {
    return (
      saved &&
      available(button, event) &&
      button.dataset.aid === saved.aid &&
      button.dataset.price === saved.pick &&
      button.dataset.pickup === saved.choice &&
      button.parentElement === saved.parent &&
      button.closest("details") === saved.topic &&
      saved.section === saved.topic?.dataset?.aidTopic
    );
  }

  // Remember actual nodes, not just action names. Even another question with
  // the same options or a fresh rendering in Spanish gets new controls.
  function mount(markup) {
    controls = new WeakMap();
    dialog.lang = lang;
    U.mountDialog(dialog, markup, "truck-title");
    for (const button of dialog.querySelectorAll("button[data-aid]")) {
      issue(button);
    }
    if (!dialog.open) dialog.showModal();
    dialog.scrollTop = 0;
    dialog.querySelector(".sheet-body").scrollTop = 0;
  }
  function forgetPrice() {
    price = null;
    previous = [];
  }
  function forgetPayment() {
    if (payment) PayPanel.clearText(dialog, true);
    payment = null;
    payEntry = null;
  }
  function forgetPickup() {
    worksheet?.clear();
    worksheet = null;
    pickup = null;
  }
  function reset() {
    forgetPickup();
    forgetPayment();
    controls = new WeakMap();
    forgetPrice();
    U.clearDialog(dialog);
    lang = "en";
    lead = null;
    editing = false;
  }
  function expanded() {
    return [...dialog.querySelectorAll("details[open]")].map((el) => el.dataset.aidTopic);
  }
  function draw(open, focus = null) {
    mount(sheet(lang, editing, open, lead));
    const target = focus && dialog.querySelector(focus);
    if (target) {
      target.focus({ preventScroll: true });
      target.scrollIntoView({ block: "center", behavior: "instant" });
    } else {
      dialog.querySelector("#truck-title").focus({ preventScroll: true });
    }
  }
  function showPickup(path, entries = null, checked = null) {
    const next = Pickup.review(path);
    if (!next) return;
    forgetPickup();
    pickup = next;
    const t = words(lang);
    mount(PickupView.panel(lang, t, next, checked, phoneList(t)));
    if (next.sheet) worksheet = PickupView.bind(dialog, entries, checked);
    const target = dialog.querySelector(PickupView.focus(checked));
    target?.focus({ preventScroll: true });
    if (checked) target?.scrollIntoView({ block: "center", behavior: "instant" });
  }
  function leavePickup(target = null) {
    const open = [...new Set([...previous, "pickup", ...(target ? [target] : [])])];
    forgetPickup();
    previous = [];
    draw(open, target ? `[data-aid-topic="${target}"] summary` : 'button[data-aid="pickup"]');
  }
  function pickupAction(aid, choice) {
    const { path, options, issues } = pickup;
    switch (aid) {
      case "switch": {
        const entries = worksheet?.read(available);
        if (worksheet && !entries) return;
        const checked = worksheet?.reviewed() ? Pickup.calculate(entries) : null;
        lang = other(lang);
        showPickup(path, entries, checked);
        break;
      }
      case "pickup-choose":
        if (options.includes(choice)) showPickup([...path, choice]);
        break;
      case "pickup-calculate": {
        const input = worksheet?.read(available);
        if (input) showPickup(path, input, Pickup.calculate(input));
        break;
      }
      case "pickup-back":
        if (path.length) showPickup(path.slice(0, -1));
        break;
      case "pickup-restart":
        if (path.length) showPickup([]);
        break;
      case "pickup-return":
        leavePickup();
        break;
      case "pickup-issue":
        if (issues.includes(choice)) leavePickup(choice);
        break;
    }
  }

  // A calculation belongs to the entries the resident could see. Revoke
  // the previous button on input, without remounting a field under the cursor.
  dialog.addEventListener("input", (event) => {
    if (!worksheet?.changed(event.target)) return;
    event.stopPropagation();
    const button = dialog.querySelector('button[data-aid="pickup-calculate"]');
    if (!button || !issued(button, controls.get(button))) return;
    const next = button.cloneNode(true);
    controls.delete(button);
    button.replaceWith(next);
    issue(next);
  });
  // Also catch autofill and change-only edits in a mobile browser.
  dialog.addEventListener("change", (event) => {
    worksheet?.changed(event.target);
  });
  function showPrice(path) {
    const next = Reprice.review(path);
    if (!next) return;
    price = next;
    const t = words(lang);
    mount(RepriceView.panel(lang, t, next, phoneList(t)));
    dialog.querySelector("#price-question").focus({ preventScroll: true });
  }
  function leavePrice(held = false) {
    const open = [...new Set([...previous, "higher", ...(held ? ["held"] : [])])];
    forgetPrice();
    draw(open, held ? '[data-aid-topic="held"] summary' : 'button[data-aid="price"]');
  }
  function showPayment(page, reviewed = false) {
    if (!page) return;
    if (payment) PayPanel.clearText(dialog, true);
    payment = page;
    lang = page.lang;
    mount(PayPanel.panel(page, words(lang), editing));
    const target = dialog.querySelector(reviewed ? "#aid-word-review" : "#truck-title");
    target.focus({ preventScroll: true });
    if (reviewed) target.scrollIntoView({ block: "start", behavior: "instant" });
  }
  function leavePayment(held = false) {
    const home = payEntry;
    const open = [...new Set([...previous, home, ...(held ? ["held"] : [])])];
    forgetPayment();
    previous = [];
    draw(open, held ? '[data-aid-topic="held"] summary' : `button[data-aid="pay-${home}"]`);
  }
  dialog.addEventListener("cancel", (event) => {
    event.preventDefault();
    if (pickup) leavePickup();
    else if (price) leavePrice();
    else if (payment) leavePayment();
    else reset();
  });
  dialog.addEventListener("click", (event) => {
    const button = event.target.closest("button[data-aid]");
    if (!button) return;
    event.preventDefault();
    event.stopPropagation();
    const saved = controls.get(button);
    if (!issued(button, saved, event)) return;
    const { aid, pick } = saved;
    if (aid === "close") return reset();
    if (pickup) return pickupAction(aid, saved.choice);
    if (payment) {
      if (aid === "switch") showPayment(PayPanel.translate(dialog, payment, true));
      else if (aid === "pay-task") showPayment(PayPanel.start(lang, !payment.recovery));
      else if (aid === "pay-read" && !editing && button.closest("details")?.open)
        showPayment(PayPanel.scan(dialog, payment, true), true);
      else if (aid === "pay-back" || aid === "pay-held") leavePayment(aid === "pay-held");
      else if (aid === "pay-print") {
        PayPanel.clearText(dialog, true);
        commands.print(PayPanel.paper(lang));
      }
      return;
    }
    if (aid === "switch") {
      lang = other(lang);
      if (price) showPrice(price.path);
      else draw(expanded());
      return;
    }
    if (price) {
      switch (aid) {
        case "option":
          if (price.options.includes(pick)) showPrice([...price.path, pick]);
          break;
        case "back":
          if (price.path.length) showPrice(price.path.slice(0, -1));
          break;
        case "restart":
          showPrice([]);
          break;
        case "higher":
        case "held":
          leavePrice(aid === "held");
          break;
      }
      return;
    }
    switch (aid) {
      case "pay-pressure":
      case "pay-sent": {
        const topic = button.closest("details");
        const entry = aid === "pay-sent" ? "sent" : "pressure";
        if (!topic?.open || topic.dataset.aidTopic !== entry) return;
        payEntry = entry;
        previous = expanded();
        showPayment(PayPanel.start(lang, entry === "sent"));
        break;
      }
      case "pickup": {
        const topic = button.closest("details");
        if (!topic?.open || topic.dataset.aidTopic !== "pickup") return;
        previous = expanded();
        showPickup([]);
        break;
      }
      case "price": {
        const topic = button.closest("details");
        if (!topic?.open || topic.dataset.aidTopic !== "higher") return;
        previous = expanded();
        showPrice([]);
        break;
      }
      case "weight":
        if (!editing) {
          const chosen = lang;
          reset();
          commands.weight(chosen);
        }
        break;
      case "truck":
        if (!editing) {
          const chosen = lang;
          reset();
          commands.truck(chosen);
        }
        break;
      case "more":
        if (!editing) {
          reset();
          commands.more();
        }
        break;
      case "phone":
      case "paper": {
        const status = dialog.querySelector("#aid-download");
        try {
          if (aid === "phone") commands.phone();
          else commands.packet(lang.toUpperCase());
          status.textContent =
            lang === "es"
              ? "Se solicitó el PDF. Revise las descargas."
              : "PDF requested. Check your downloads.";
        } catch {
          status.textContent =
            lang === "es"
              ? "No se pudo descargar el PDF. Inténtelo de nuevo o imprima esta ayuda."
              : "Couldn’t download this PDF. Try again or print this help.";
        }
        break;
      }
      case "print":
        commands.print(paper(lang));
        break;
    }
  });
  return {
    checkPrice() {
      forgetPayment();
      forgetPickup();
      forgetPrice();
      lang = "en";
      editing = true;
      lead = null;
      showPrice([]);
    },
    open(initial, inEditor, topic) {
      forgetPayment();
      forgetPickup();
      forgetPrice();
      lang = initial === "es" ? "es" : "en";
      editing = !!inEditor;
      lead = !editing && Aid.topics.includes(topic) ? topic : null;
      draw(lead ? [lead] : []);
    },
    reset,
    get active() {
      return dialog.open;
    },
    clearText() {
      if (worksheet && dialog.open) showPickup(pickup.path);
      if (payment) PayPanel.clearText(dialog, true);
    },
    forPrint() {
      if (worksheet && dialog.open) showPickup(pickup.path);
      if (payment && dialog.open) {
        PayPanel.clearText(dialog, true);
        return PayPanel.paper(lang);
      }
      return dialog.open ? paper(lang) : null;
    },
  };
}
