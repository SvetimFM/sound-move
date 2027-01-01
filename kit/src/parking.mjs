import * as Streets from "./streets.mjs";
import * as U from "./ui.mjs";

const { html, button, icon, iconBtn, datalist, warning } = U;
function text(lang) {
  return Object.fromEntries(
    Object.entries(Streets.words).map(([k, v]) => [k, v[lang === "es" ? 1 : 0]]),
  );
}
function field(t, key, answer) {
  return U.select(
    key,
    t[key],
    answer,
    Object.fromEntries(Streets.choices[key].map((k) => [k, t[k]])),
  );
}
export function values(fd) {
  const result = { day: fd.get("day") ?? "", time: fd.get("clock") ?? "" };
  for (const [key, valid] of Object.entries(Streets.choices)) {
    const v = fd.get(key);
    result[key] = valid.includes(v) ? v : "unsure";
  }
  return result;
}
export function visible(d) {
  return { site: d.city === "inside", clock: !!Streets.plans[Streets.path(d)].clock };
}

export function sheet(stops = [], focus = "", lang = "en", source = null) {
  const target = stops.find((x) => x.stop === focus);
  const d = source ?? {
    city: "unsure",
    equipment: target?.container ? "container" : "unsure",
    space: "unsure",
    day: "",
    time: "",
  };
  const t = text(lang);
  const alternate = lang === "es" ? "en" : "es";
  const labels = [
    ["pickup", "usePickup"],
    ["delivery", "useDelivery"],
  ];
  const state = visible(d);
  return {
    parking: { stops, lang },
    label: t.view,
    title: t.title,
    temporary: true,
    body: html`<div class="sheet-top"><h2 id="sheet-title" tabindex="-1">${t.title}</h2>${iconBtn("close", t.close, "close")}</div>
   <form id="modal" autocomplete="off" novalidate>
    <div class="sheet-body">
     <div class="line"><button type="button" class="link" lang="${alternate}" data-act="parkingLanguage">${alternate === "es" ? "En español" : "English"}</button></div>
     <p>${t.intro}</p>
     ${field(t, "city", d.city)}
     <div id="street-site" ${state.site ? "" : "hidden"}>
       ${field(t, "equipment", d.equipment)}${field(t, "space", d.space)}
     </div>
     <div id="street-clock" ${state.clock ? "" : "hidden"}>
       <h3>${t.optional}</h3>
       <p class="caption">${t.dateNote}</p>
       ${labels.map(([kind, key]) => {
         const entry = stops.find((x) => x.stop === kind);
         return entry?.day
           ? button("fillDate", `${t[key]} · ${entry.day}`, "link", "plan", "day", entry.day)
           : null;
       })}
       ${U.date("day", t.date, d.day, false, t)}
       ${U.input("clock", t.time, d.time, { mode: "numeric", max: 5, placeholder: "0800", hint: t.example })}
     </div>
     <p role="alert" tabindex="-1" class="error" hidden></p>
     <div id="parking-result" tabindex="-1" hidden></div>
    </div>
    <div class="sheet-actions">${button("close", t.done, "plain")}<button type="submit" class="solid">${t.view}</button></div>
   </form>`,
  };
}
export function update(root, field) {
  const form = field.form;
  // A paid truck zone and a container drop can have different starts.
  // Don't carry a time from one stop into a new calculation.
  const day = form.elements.namedItem("day");
  if (Object.hasOwn(Streets.choices, field.name)) {
    U.setOptionalDate(day, null);
    form.elements.namedItem("clock").value = "";
  } else if (field === day && !day.value) {
    form.elements.namedItem("clock").value = "";
  }
  const state = visible(values(new FormData(form)));
  root.querySelector("#street-site").hidden = !state.site;
  root.querySelector("#street-clock").hidden = !state.clock;
  const out = root.querySelector("#parking-result");
  out.replaceChildren();
  out.hidden = true;
  root.querySelector(".error").hidden = true;
}
export function toggle(view, fd) {
  const { lang, stops } = view.parking;
  return sheet(stops, "", lang === "es" ? "en" : "es", values(fd));
}

export function result(d, lang, now = Date.now()) {
  const t = text(lang);
  const plan = Streets.plans[Streets.path(d)];
  const hhmm = /^[0-9]{4}$/.test(d.time) ? `${d.time.slice(0, 2)}:${d.time.slice(2)}` : d.time;
  const time = Streets.timing(plan.clock, d.day, hhmm, now);
  const lead = plan.steps[0];
  const important = time?.status && time.status !== "datesOpen";
  const when = time?.application
    ? html`<h4>${t.timing}</h4>${datalist(
        ["localStart", "postTarget", "application"]
          .filter((k) => time[k])
          .map((k) => [t[k], time[k]]),
      )}`
    : null;
  return html`<h3>${t.instructions}</h3>
 ${d.city === "inside" ? html`<p class="caption">${t[d.equipment]} · ${t[d.space]}</p>` : null}
 ${important ? warning(t[time.status]) : null}
 <p><strong>${t[lead]}</strong></p>
 ${plan.calls.length ? html`<div class="street-call">${plan.calls.map((k) => html`<a class="out" href="tel:${Streets.numbers[k]}">${t[k]} · ${Streets.numbers[k]}</a>`)}</div>` : null}
 ${when}
 ${time?.status === "datesOpen" ? html`<p>${t.datesOpen}</p>` : null}
 ${
   plan.clock
     ? html`<div class="street-steps">
   ${plan.clock === "box" ? html`<p>${t.boxSigns}</p>` : plan.clock === "easels" ? html`<p>${t.signs}</p>` : null}
   <p>${t.notice}</p>
   <p class="caption">${t.timingNote}</p>
 </div>`
     : null
 }
 ${plan.steps.length > 1 ? html`<ul>${plan.steps.slice(1).map((k) => html`<li>${t[k]}</li>`)}</ul>` : null}
 ${
   plan.links.length
     ? html`<h4>${t.details}</h4>
 <div class="street-guides">${plan.links.map((k) => html`<a class="out" href="${Streets.sites[k]}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer">${t[k]}${icon("share")}<span class="sr"> (${t.opens})</span></a>`)}</div>`
     : null
 }
 ${plan.links.length ? html`<p class="caption">${t.privacy}</p>` : null}
 ${button("parkingBack", t.revise, "link", "edit")}`;
}
