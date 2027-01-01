import * as E from "./engine.mjs";
import * as Services from "./services.mjs";
import * as U from "./ui.mjs";
import * as Urgent from "./urgent.mjs";

const { html, button, icon, iconBtn, datalist } = U;
const alternate = (lang) => (lang === "es" ? "en" : "es");
function date(day, lang) {
  return new Intl.DateTimeFormat(lang === "es" ? "es-US" : "en-US", {
    dateStyle: "full",
    timeZone: "UTC",
  }).format(new Date(`${day}T12:00:00Z`));
}
function link(t, key) {
  return html`<a class="out" href="${Services.sites[key]}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer">${t[key]}${icon("share")}<span class="sr"> (${t.opens})</span></a>`;
}
function help(t) {
  return html`<div class="service-help"><h3>${t.scam}</h3>
   <p>${t.pause} ${t.callback}</p>
   <a class="service-call" href="tel:+1${Services.phone}">${icon("phone")}<span>${t.customerService} · <b>${Services.phone}</b></span></a>
   ${link(t, "scamSource")}</div>`;
}
function support(t) {
  return html`<section><h3>${t.cityHeading}</h3><p>${t.support}</p>${link(t, "billHelp")}</section>`;
}
function fields(answers, t) {
  return Object.entries(Services.choices).map(([key, choices]) =>
    U.select(
      key,
      t[key],
      answers[key] ?? "unsure",
      Object.fromEntries(choices.map((tag) => [tag, t[tag]])),
    ),
  );
}
function result(t, answers) {
  const steps = Services.plan(answers);
  const sections = [
    ["ask", "ask"],
    ["power", "powerHeading"],
    ["water", "waterHeading"],
  ];
  return html`${sections.map(([id, heading]) => html`<section><h3>${t[heading]}</h3>${steps[id].map((key) => html`<p>${t[key]}</p>`)}</section>`)}
  <section><h3>${t.finish}</h3><p>${t.proof}</p></section>
  ${steps.links.length ? html`<div class="street-guides">${steps.links.map((k) => link(t, k))}</div>` : null}`;
}
function suggested(day, lang, t) {
  return day < E.dayLocal() ? t.startNow : date(day, lang);
}
function forDate(state, stop, t) {
  const { lang, step, day, review, home } = state;
  if (step === "review") {
    const dateToKeep = review.day;
    return html`<h3>${t[home]}</h3>${datalist([
      ...(stop.date ? [[t.previousDate, date(stop.date, lang)]] : []),
      [t.day, date(dateToKeep, lang)],
      [t.reminder, suggested(E.shiftDay(dateToKeep, -14), lang, t)],
      ...(stop.truck ? [[home === "old" ? t.loadDay : t.unloadDay, date(stop.truck, lang)]] : []),
    ])}<p>${t.timing}</p><p>${t.dateSeparate}</p><p>${t.disclaimer}</p>`;
  }
  return html`<h3>${t[home]}</h3><p>${t.dateIntro}</p>${stop.date ? html`<p>${t.previousDate} · ${date(stop.date, lang)}</p>` : null}
      ${U.date("utilityOn", t.day, day ?? "", false, t)}<p class="caption">${t.timing}</p>`;
}
function savedDate(t, stop, lang) {
  return html`<section>
    <h3>${t.dateHeading}</h3>
    ${stop.date ? html`<p>${t.previousDate} · ${date(stop.date, lang)}</p>` : html`<p>${t.fallback}</p>`}
    ${stop.reminder ? html`<p>${t.reminder} · ${suggested(stop.reminder, lang, t)}</p>` : null}
    ${button("utilitiesAction", stop.date ? t.editDate : t.beginDay, "outline", "plan", "date")}
  </section>`;
}

export function open(book, home = "old", lang = "en", step = "questions") {
  return sheet(book, {
    home: home === "new" ? "new" : "old",
    lang: lang === "es" ? "es" : "en",
    step: book && step === "date" ? "date" : "questions",
    answers: {},
  });
}
function sheet(book, state) {
  const { home, lang, step } = state;
  const stop = E.utilityStop(book, home);
  const t = Services.text(lang);
  const nextHome = home === "old" ? t.checkNew : t.checkOld;
  const other = alternate(lang);
  const dated = step === "date" || step === "review";
  const steps = step === "steps";
  const title = dated ? t.dateHeading : steps ? (home === "old" ? t.leaving : t.arriving) : t.title;
  const primary = dated
    ? step === "date"
      ? t.reviewDate
      : t.saveDay
    : steps
      ? t.close
      : t.checklist;
  const secondary = dated ? t.back : steps ? t.change : t.close;
  return {
    temporary: true,
    services: state,
    title,
    label: primary,
    body: html`<div class="sheet-top"><h2 id="sheet-title" tabindex="-1">${title}</h2>${Urgent.detour(lang)}${iconBtn("close", t.close, "close")}</div>
    <form id="modal" autocomplete="off" novalidate>
      <div class="sheet-body service-sheet">
       <div class="line"><button type="button" data-act="utilitiesAction" data-id="language" class="link" lang="${other}">${other === "es" ? "En español" : "English"}</button>
       ${steps ? button("utilitiesAction", t.printSteps, "link", "print", "print") : null}</div>
       ${
         dated
           ? forDate(state, stop, t)
           : html`
         ${steps ? null : help(t)}
         <div>
           <div class="line"><h3>${t[home]}</h3>${button("utilitiesAction", nextHome, "link", null, "home")}</div>
           <p class="caption">${t.switchNotice} ${t.temporary}</p>
         </div>
         ${steps ? result(t, { ...state.answers, home }) : html`<p>${t.privacy}</p>${fields(state.answers, t)}`}
         ${book ? savedDate(t, stop, lang) : null}
         ${steps ? help(t) : null}
         ${support(t)}
         <p class="caption">${t.disclaimer}</p>
       `
       }
       <p role="alert" tabindex="-1" class="error" hidden></p>
      </div>
      <div class="sheet-actions">${button(step === "questions" ? "close" : "utilitiesAction", secondary, "plain", null, "back")}
      ${steps ? button("close", primary, "solid") : U.submit(primary)}</div>
    </form>`,
  };
}
function read(state, fd) {
  if (state.step === "questions") {
    const answers = {};
    for (const [key, choices] of Object.entries(Services.choices)) {
      const value = fd.get(key);
      answers[key] = choices.includes(value) ? value : "unsure";
    }
    return { ...state, answers };
  }
  if (state.step === "date") return { ...state, day: fd.get("utilityOn") ?? "" };
  return state;
}
export function advance(book, view, fd, action) {
  const state = read(view.services, fd);
  const { home, step, lang, day } = state;
  const t = Services.text(lang);
  const show = (patch) => sheet(book, { ...state, ...patch });
  if (action === "language") return show({ lang: alternate(lang) });
  if (action === "home") return open(book, home === "old" ? "new" : "old", lang);
  if (action === "date" && book) return show({ step: "date", from: step, day: null, review: null });
  if (action === "back") {
    const back = step === "review" ? "date" : step === "date" ? state.from : "questions";
    return show({ step: back ?? "questions", review: null });
  }
  if (action === "next" && step === "questions") return show({ step: "steps" });
  if (action === "next" && step === "date") {
    if (!E.validDay(day) || day === E.utilityStop(book, home).date) throw new Error(t.invalid);
    return show({ step: "review", review: E.reviewUtilityDay(book, home, day) });
  }
  throw new Error(t.stale);
}

export function commit(next, book, view) {
  const { review, step, lang, home } = view.services,
    t = Services.text(lang);
  if (step !== "review" || review.stop.home !== home || review.source !== book)
    throw new Error(t.stale);
  E.addUtilityDay(next, review, book);
  return { page: "plan", anchor: `task-services-${home}`, message: `${t.saved} ${t.saveCopy}` };
}

// Cmd-P inside this helper must not fall back to a printout of the move.
// No cities, addresses, provider identifiers or unapproved dates.
export function paper(view, fd) {
  const { lang, home, answers } = read(view.services, fd);
  const t = Services.text(lang);
  const title = home === "old" ? t.leaving : t.arriving;
  return html`<article class="service-print" lang="${lang}">
   <h1>${title} · ${t.title}</h1>
   ${result(t, {
     ...answers,
     home,
     ...Object.fromEntries(
       Object.keys(Services.choices)
         .filter((k) => !answers[k])
         .map((k) => [k, "unsure"]),
     ),
   })}
   <h3>${t.scam}</h3><p>${t.pause} ${t.callback} <strong>${Services.phone}</strong></p>
   <h3>${t.cityHeading}</h3><p>${t.support}</p>
   <p>myutilities.seattle.gov · ${t.disclaimer}</p></article>`;
}
