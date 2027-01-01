import * as E from "./engine.mjs";
import * as Locality from "./locality.mjs";
import * as U from "./ui.mjs";

const { html, button } = U;
const advice = {
  washington: "Entire move in Washington? Check the mover’s household goods permit with UTC.",
  interstate: "Moving between US states? Check the mover and any broker separately with FMCSA.",
  state: "If the move stays in one state, check that state’s moving rules.",
  unknown: "Use both states to see which mover check may apply. You can leave them open.",
};

export function make(profile) {
  const b = E.blank();
  b.profile = Locality.accept(profile);
  return E.validate(b);
}

export function changed(p) {
  const initial = E.blank().profile;
  return Object.keys(initial).some((k) => (p[k] ?? "") !== (initial[k] ?? ""));
}

export function firstCheck(p) {
  if (p.method === "self_move")
    return "Check access and parking at both homes. Add a carrier check if someone else will transport your goods.";
  if (p.method === "rental")
    return "Check rental pickup, return and mileage terms. If someone else will drive, confirm who takes custody.";
  if (p.method === "container")
    return "Check placement at both homes and who transports the container. Ask which rules cover each service.";
  return advice[E.route(p).key];
}

// Only the opening screen has a same-day choice. A checked field
// identifies the day that was on screen at the time, never a future one.
export function dates(p, confirmed, partial = false) {
  const pickupOn = partial ? "incomplete" : p.pickupOn;
  const deliveryOn = E.validDay(pickupOn) && confirmed === pickupOn ? pickupOn : null;
  return { ...p, pickupOn, deliveryOn };
}

export function dateText(p) {
  if (!p.pickupOn) return "";
  if (!E.validDay(p.pickupOn)) return "Check the date";
  return `${E.dayName(p.pickupOn)} · ${p.deliveryOn === p.pickupOn ? "Pickup and delivery" : "Pickup only · Delivery open"}`;
}

export function deliveryChoice(p) {
  if (!E.validDay(p.pickupOn)) return html``;
  return html`<label class="check"><input name="sameDay" type="checkbox" value="${p.pickupOn}" aria-describedby="opening-day-note" ${p.deliveryOn === p.pickupOn ? "checked" : ""}><span>Delivery on ${E.dayName(p.pickupOn)} too</span></label>
    <p class="caption" id="opening-day-note">Leave this off to keep delivery open. You can change either day in Plan.</p>`;
}

export function quickDates(p) {
  return p && E.validDay(p.pickupOn)
    ? html`<p class="caption">${dateText(p)}. You can change dates in Plan.</p>`
    : null;
}

export function preview(p) {
  const pair = Locality.suggest(p);
  if (pair) {
    const trip = E.trip(Locality.fill(p, pair));
    return {
      summary: "Review the two cities",
      content: html`<div class="pair-choice"><strong>${trip}</strong>${button("useCities", "Use both cities", "outline", "tick")}</div>`,
    };
  }
  const stops = Locality.direct(p);
  if (!stops)
    return {
      summary: "Review the city or state",
      content: html`<p class="caption">Use one city per field and a matching state. Leave out street addresses and contacts.</p>`,
    };
  const live = Locality.fill(p, stops);
  const trip = stops.some(Boolean) ? E.trip(live) : "";
  const detail = [trip, dateText(p)].filter(Boolean).join(" · ");
  return {
    summary: detail,
    content: html`<p class="caption">${trip ? html`<strong>${trip}</strong><br>` : null}${firstCheck(live)}</p>`,
  };
}

export function form(p) {
  const current = preview(p);
  return html`<form id="setup" autocomplete="off" novalidate>
     ${U.select("method", "Planning for", p.method, E.METHOD)}
     <details id="places" ${current.summary ? "open" : ""}>
        <summary>Add cities or a date <span class="muted">(optional)</span><span id="stops-summary">${current.summary}</span></summary>
        <div class="route-fields">
          <p class="caption">Enter city names only. You can also paste both stops in From, like Seattle, WA → Tacoma, WA.</p>
          ${U.locations(p, true)}
          <div id="route-result" role="status" aria-atomic="true">${current.content}</div>
          ${U.date("pickup", "Pickup day", p.pickupOn)}
          <div id="opening-delivery" data-day="${p.pickupOn}" aria-live="polite">${deliveryChoice(p)}</div>
        </div>
     </details>
     <p class="error" role="alert" tabindex="-1" hidden></p>
     <div class="actions start">${U.submit("Make my plan")}${button("example", "Try an example")}</div>
     <p class="caption">Change your plan any time. Nothing is booked. Save a copy before you close this tab.</p>
  </form>`;
}

// The city parser only proposes a route. Starting a record from a shortcut
// must give the resident the same decision as starting from setup. The two
// possible base records are validated, have stable identities for the terms
// review and contain no unusable input. Neither is a saved move yet.
export function shortcut(profile) {
  const { base, omitted } = E.quickStart(profile);
  if (!omitted) return { base, firstStops: null };
  const pair = Locality.suggest(profile);
  let offer = null;
  if (pair) {
    const full = E.quickStart(Locality.fill(profile, pair));
    if (!full.omitted) offer = full.base;
  }
  return { base, firstStops: { open: base, offer, selected: null } };
}
export function quickChoice(first) {
  const { open, offer, selected } = first;
  const name = E.trip(open.profile);
  const openRoute = !open.profile.fromState && !open.profile.toState;
  const using = offer ? E.trip(offer.profile) : "";
  const day = offer?.profile.pickupOn ? ` · ${dateText(offer.profile)}` : "";
  const label = openRoute
    ? "Continue without cities or dates"
    : `Keep only the states shown · ${name} · Dates open`;
  return html`<fieldset id="quick-stops" tabindex="-1"><legend>Places for this move</legend>
   ${
     offer
       ? html`<p>You pasted two stops together. Choose where this record belongs.</p>
     <label class="check"><input type="radio" name="firstStops" value="pair" ${selected === "pair" ? "checked" : ""}><span>Use both cities · ${using}${day}</span></label>`
       : U.warning(
           "A place or date needs review. Cancel to fix setup, or record this now without the unfinished details.",
         )
   }
   <label class="check"><input type="${offer ? "radio" : "checkbox"}" name="firstStops" value="open" ${selected === "open" ? "checked" : ""}><span>${label}</span></label>
   <p class="caption">You can edit your move after saving. Leaving a place open may change which mover checks you see.</p>
   <p role="alert" id="quick-stops-error" tabindex="-1" hidden>Choose how to keep your places before continuing.</p>
 </fieldset>`;
}
export function chosenBase(first, value) {
  if (!first) return null;
  if (value === "pair") return first.offer;
  if (value === "open") return first.open;
  return null;
}

// The example owns a separate move. The opening fields never travel with it.
export class Draft {
  #prior = E.blank().profile;
  get profile() {
    return { ...this.#prior };
  }
  get pending() {
    return changed(this.#prior);
  }
  remember(profile) {
    this.#prior = { ...make(profile).profile };
  }
  clear() {
    this.#prior = E.blank().profile;
  }
}
