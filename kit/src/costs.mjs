import * as E from "./engine.mjs";
import * as X from "./planning.mjs";
import * as Z from "./prices.mjs";
import * as W from "./rates.mjs";
import * as RateWords from "./ratewords.mjs";
import * as R from "./records.mjs";
import * as T from "./transport.mjs";
import * as U from "./ui.mjs";

const { html, button, select, check, pair, input, warning, group, go, datalist } = U;
const hint = (label) => html`<p class="caption">${label}</p>`;
const focus = (r, message) => ({ anchor: `option-${r.id}`, message, page: "costs" });
const unit = (key, basis, value, other, lang = "en", fd = null) => {
  const optional = ["high", "travelHigh", "mpgHigh"].includes(key);
  const existing = optional && value === other ? "" : (value ?? "");
  return input(key, W.fieldName(basis, key, lang), fd?.get(key) ?? existing, {
    mode: "numeric",
    max: 32,
    required: !optional,
    placeholder: RateWords.say(optional ? "optional" : "integer", lang),
  });
};
export function timeRule(rule, old, lang = "en", fd = null) {
  const choice = Object.hasOwn(RateWords.rules, rule) ? RateWords.rules[rule] : "unspecified";
  return html`${hint(RateWords.say(`${choice}Hint`, lang))}${rule === "up" ? unit("increment", "crew_time", old, null, lang, fd) : null}`;
}
export function rateFields(basis, l = null, lang = "en", fd = null) {
  const text = (k) => RateWords.say(k, lang);
  if (!Object.hasOwn(W.UNITS, basis)) return warning(text("badChoice"));
  const x = W.unit(l?.basis) === basis ? l : null;
  const picked = fd?.get("recording") ?? W.rule(x);
  const rule = Object.hasOwn(W.RULES, picked) ? picked : "";
  const fields = W.required[basis];
  const timed = W.hourly(basis);
  const quantity = (key, match) => unit(key, basis, x?.[key], match ? x?.[match] : null, lang, fd);
  // A localized decimal keyboard can hide the period that USD needs.
  const price = (key, label, amount, required = false) =>
    input(key, text(label), fd?.get(key) ?? E.priceInput(amount), {
      type: lang === "es" ? "text" : "money",
      max: 32,
      required,
      placeholder: "USD",
    });
  return html`${hint(text(`${RateWords.units[basis]}Hint`))}
    ${
      timed
        ? html`${select("recording", text("timeRule"), rule, RateWords.choices(RateWords.rules, lang))}
    <div id="time-rule">${timeRule(rule, x?.increment, lang, fd)}</div>`
        : null
    }
    ${hint(text("rateFormat"))}
    ${pair(price("rateLow", "lowPrice", x?.rateLow, true), price("rateHigh", "highPrice", x?.rateLow.amountCents === x?.rateHigh.amountCents ? null : x?.rateHigh))}
    ${fields.includes("count") ? quantity("count") : null}
    ${fields.includes("low") ? pair(quantity("low"), quantity("high", "low")) : null}
    ${
      timed
        ? html`${pair(quantity("travelLow"), quantity("travelHigh", "travelLow"))}
    ${quantity("minimum")}${hint(text("times"))}`
        : null
    }
    ${fields.includes("allowance") ? quantity("allowance") : null}
    ${fields.includes("mpgLow") ? pair(quantity("mpgLow"), quantity("mpgHigh", "mpgLow")) : null}
    ${fields.length ? hint(text("optionalHigh")) : null}`;
}
export function guidance(route, distance, lang = "en") {
  const text = (k) => RateWords.say(k, lang);
  const valid = /^[0-9]{1,6}$/.test(distance) && Number(distance) > 0 && Number(distance) <= 100000;
  const source =
    route === "washington"
      ? U.link("guide", text("waGuide"), lang)
      : route === "interstate"
        ? U.link("federalGuide", text("usGuide"), lang)
        : null;
  return html`${route === "washington" && distance && !valid ? warning(text("badDistance")) : null}<p>${W.questions(route, valid ? Number(distance) : null, lang)}</p>${source}${route === "washington" && (!valid || Number(distance) <= 55) ? html`<p>${U.link("waTariff", text("waTariff"), lang)}</p>` : null}`;
}
export function priceResult(fd, lang = "en") {
  const charge = W.calculate(Z.line(fd, lang), lang);
  return html`<section class="rate-amount"><h3>${RateWords.say("result", lang)}</h3><p class="price">${W.display(charge.cents)}</p><p>${charge.method}</p>${hint(RateWords.say("explain", lang))}</section>`;
}
export function worksheet(b, language = "en", fd = null) {
  return rateView(b, "", "", language === "es" ? "es" : "en", fd);
}
export function rate(b, id = "", extra = "") {
  if (!id && ["es", "en", ""].includes(extra)) return worksheet(b, extra);
  return rateView(b, id, extra, "en");
}
function rateView(b, id, extra, lang, values = null) {
  const option = id ? Z.row(b, id) : null;
  const position = extra !== "" ? Number(extra) : null;
  const old = position === null ? null : option?.sheet.lines[position];
  if (position !== null && !old) throw new Error("Check the list of prices again.");
  const text = (k) => RateWords.say(k, lang);
  const entered = values?.get("basis");
  const basis = Object.hasOwn(W.UNITS, entered)
    ? entered
    : (W.unit(old?.basis) ?? (option ? "fixed" : "crew_time"));
  const key = b ? E.route(b.profile).key : "unknown";
  const remembered = values?.get("rateRoute");
  const route = Object.hasOwn(X.ROUTES, remembered)
    ? remembered
    : key === "state"
      ? "other_state"
      : key;
  const routes =
    lang === "es"
      ? RateWords.choices(
          {
            washington: "washington",
            interstate: "interstate",
            other_state: "otherState",
            unknown: "unknown",
          },
          lang,
        )
      : X.ROUTES;
  const distance = values?.get("distance") ?? "";
  return {
    title: option ? (old ? "Change a price" : "Add a price") : text("title"),
    label: option ? (old ? "Update price" : "Add price") : text("calculate"),
    rate: true,
    temporary: !option,
    worksheet: option ? null : lang,
    body: html`${
      option
        ? html`<p>${option.sheet.title}. Add only charges outside any selected offers and reservations.</p>
    ${select("category", "Cost area", old?.category ?? "transport", W.AREAS)}
    ${select("part", "Stage", old?.part ?? "whole_move", W.PARTS)}`
        : hint(text("privacy"))
    }
    ${select("basis", text("choice"), basis, RateWords.choices(RateWords.units, lang))}
    <div id="rate-fields">${rateFields(basis, old, lang, values)}</div>
    ${hint(text("changing"))}
    ${option ? button("previewRate", "Preview charge", "outline", "money") : null}
    <div id="rate-result" tabindex="-1" aria-live="polite"></div>
    <details id="rate-questions" class="advice"><summary>${text("questions")}</summary>
      ${select("rateRoute", text("shipment"), route, routes)}
      <div id="rate-distance" ${route === "washington" ? null : "hidden"}>${input("distance", text("distance"), distance, { mode: "numeric", max: 32, placeholder: text("optional") })}</div>
      <div id="rate-guide">${guidance(route, distance, lang)}</div>
    </details>`,
    apply(n, fd) {
      if (!option) throw new Error("This calculation has no connected move.");
      const line = Z.line(fd);
      const r = Z.row(n, id),
        s = r.sheet;
      if (position === null) s.lines.push(line);
      else s.lines[position] = line;
      s.checked = s.checked.filter((k) => k !== old?.category && k !== line.category);
      s.aligned = false;
      r.occurredAt = new Date().toISOString();
      return focus(r, "Price recorded. Check the updated cost area.");
    },
  };
}
const bookingLabel = (r) =>
  `${r.terms.vendor} · ${R.RENTAL[r.terms.kind]} · ${E.priceText(r.terms.total)}`;
export function optionForm(b, id = "", extra = "") {
  const copy = extra === "copy";
  const previous = id ? Z.row(b, id) : null;
  const old = previous?.sheet;
  const earlier = previous ? Z.review(b, previous) : null;
  const offers = X.latestOffers(b),
    active = T.current(b);
  const selected = offers.find((o) => o.id === old?.offerId);
  const questions = earlier?.updates ?? [];
  return {
    title: copy ? "Duplicate option" : old ? "Review option" : "New cost option",
    label: copy ? "Create copy" : old ? "Keep changes" : "Create option",
    body: html`<p>${copy ? "A separate option keeps the entered rates. Confirm coverage again." : "Saving an option does not choose a company, change bookings or make a payment."}</p>
   ${questions.map(warning)}
   ${input("title", "Short name", copy ? "" : (old?.title ?? ""), { required: true, max: 60, placeholder: "Weekend van", hint: "Leave out names of people, addresses, phone numbers and codes." })}
   ${select("method", "How you’d move", old?.method ?? b.profile.method, E.METHOD)}
   ${
     offers.length
       ? html`${select("offerId", "Include one current offer", selected?.id ?? "", { "": "No linked price", ...Object.fromEntries(offers.map((o) => [o.id, E.offerReference(b, o)])) })}
      ${hint("Includes separately priced services you recorded on the offer. Check what’s covered. Leave out credited deposits.")}`
       : null
   }
   ${
     active.length
       ? group(
           "Include these bookings",
           active.map((r) =>
             check(`booking-${r.id}`, bookingLabel(r), old?.reservationIds.includes(r.id)),
           ),
         )
       : null
   }
   ${
     questions.length
       ? html`${datalist([
           [
             "Taking",
             `${b.items.filter((i) => i.disposition === "move").reduce((n, i) => n + X.amount(b, i.id), 0)} pieces`,
           ],
           ["Pickup", E.when(E.dates(b).pickup)],
           ["Delivery", E.when(E.dates(b).delivery)],
         ])}
   ${check("again", "I checked the updated move, my rates and the sources chosen above. Remove any prices I left unselected.", false)}`
       : null
   }
   ${hint("You can add more prices and check cost coverage after saving this option.")}`,
    apply(n, fd) {
      if (questions.length && !fd.has("again"))
        throw new Error("Review the current move and selected prices first.");
      const offerId = Z.read(fd, "offerId") || null;
      if (offerId && !offers.some((o) => o.id === offerId))
        throw new Error("Choose a current offer.");
      const method = Z.read(fd, "method");
      const reservationIds = active.filter((r) => fd.has(`booking-${r.id}`)).map((r) => r.id);
      const reset =
        !old ||
        copy ||
        questions.length ||
        offerId !== old.offerId ||
        method !== old.method ||
        JSON.stringify(reservationIds) !== JSON.stringify(old.reservationIds);
      const sheet = {
        title: Z.read(fd, "title"),
        method,
        offerId,
        reservationIds,
        lines: structuredClone(old?.lines ?? []),
        checked: reset ? [] : old.checked,
        aligned: reset ? false : old.aligned,
      };
      const list = X.use(n).costs;
      const entry = E.make({ sheet, changed: [] });
      if (old && !copy) {
        list[list.findIndex((r) => r.id === id)] = entry;
      } else list.push(entry);
      return focus(
        entry,
        copy
          ? "Separate option created."
          : old
            ? "Current option saved."
            : "Option created. Add any remaining prices.",
      );
    },
  };
}
export function coverage(b, id) {
  const r = Z.row(b, id),
    review = Z.review(b, r);
  if (review.updates.length) throw new Error("Review this option and its current prices first.");
  return {
    title: "Check coverage",
    label: "Save checks",
    body: html`<h3>${r.sheet.title}</h3><p>Check an area only if you have counted it once, confirmed it is included or established it doesn’t apply. Leave unknown costs open.</p>
   ${Object.entries(W.AREAS).map(([k, label]) => check(k, label, r.sheet.checked.includes(k)))}
   ${group("Same work", check("aligned", "I checked the same belongings, access, dates and services without counting anything twice.", r.sheet.aligned))}
   ${hint("These checks record your review. They cannot establish identity, authority or the final bill.")}`,
    apply(n, fd) {
      const value = Z.row(n, id);
      value.sheet.checked = Object.keys(W.AREAS).filter((k) => fd.has(k));
      value.sheet.aligned = fd.has("aligned");
      value.occurredAt = new Date().toISOString();
      return focus(value, "Your review is recorded.");
    },
  };
}
export function erase(b, id, extra) {
  const r = Z.row(b, id);
  const index = extra !== "" ? Number(extra) : null;
  const line = index === null ? null : r.sheet.lines[index];
  if (index !== null && !line) throw new Error("Review the current prices first.");
  return {
    title: line ? "Remove this price?" : "Remove this option?",
    label: line ? "Remove price" : "Remove option",
    danger: true,
    body: html`<p>${r.sheet.title}${line ? ` · ${W.display(W.calculate(line).cents)}` : null}</p><p>Your offers, bookings, payments and other options stay. Previously downloaded copies are unchanged.</p>`,
    apply(n) {
      if (line) {
        const found = Z.row(n, id);
        found.sheet.lines.splice(index, 1);
        found.sheet.checked = found.sheet.checked.filter((k) => k !== line.category);
        found.sheet.aligned = false;
        found.occurredAt = new Date().toISOString();
        return focus(found, "Price removed.");
      }
      const p = X.use(n);
      p.costs = p.costs.filter((o) => o.id !== id);
      return { message: "Option removed.", page: "costs" };
    },
  };
}

function reviewLines(review, print = false) {
  const { s, updates, gaps, notes, sources, cents, paid, calculations, id } = review;
  const questions = html`${gaps.map((v) => html`<li>${v}</li>`)}`;
  return html`<p class="kicker">${E.METHOD[s.method]}</p>
    <h2>${s.title}</h2><p class="caption">${Z.tradeoffs[s.method]}</p>
    ${updates.map(warning)}
    ${gaps.length ? (print ? html`<ul>${questions}</ul>` : html`<details class="advice"><summary>${gaps.length} open ${gaps.length === 1 ? "question" : "questions"}</summary><ul>${questions}</ul></details>`) : null}
    ${updates.length ? null : html`<div class="line title-line"><h3>Known subtotal</h3><strong>${W.display(cents)}</strong></div>`}
    ${!updates.length && sources.length ? datalist(sources.map((x) => [x.title, x.cents ? W.display(x.cents) : "Price unknown"])) : null}
    ${paid !== null ? hint(`Net paid on the linked offer · ${R.dollars(paid)}. Payments are outside this calculation.`) : null}
    ${
      !print
        ? html`<div class="actions">${button("costOption", updates.length ? "Review sources" : "Edit option", updates.length ? "outline" : "link", "edit", id)}
    ${button("costOption", "Duplicate", "link", "copy", id, "copy")}
    ${button("erasePrice", "Remove", "link concern", "bin", id)}</div>`
        : null
    }
    ${calculations.map(
      (calculation, i) => html`<div class="rate-line">
      <div class="line"><strong>${calculation.heading}</strong><strong>${W.display(calculation.cents)}</strong></div><p class="caption">${calculation.method}</p>
      ${!print ? html`<div class="actions">${button("rate", "Edit price", "link", "edit", id, i)}${button("erasePrice", "Remove price", "link concern", null, id, i)}</div>` : null}</div>`,
    )}
    ${
      !print
        ? html`<div class="actions">
      ${calculations.length < 30 ? button("rate", "Add a price or rate", "outline", "plus", id) : null}
      ${updates.length ? null : button("coverage", `Check coverage · ${s.checked.length}/8`, "link", "check", id)}
    </div>`
        : null
    }
    ${notes.length && !updates.length ? html`<ul class="caption">${notes.map((n) => html`<li>${n}</li>`)}</ul>` : null}`;
}
export function comparison(b, fd) {
  const pair = Z.compare(b, Z.read(fd, "left"), Z.read(fd, "right"));
  return html`${[pair.left, pair.right].map(
    (r) => html`<div class="rate-line"><h3>${r.s.title}</h3>
   ${r.updates.length || r.gaps.length ? warning(r.updates[0] ?? r.gaps[0]) : null}
   ${r.cents ? html`<p>Known subtotal · ${W.display(r.cents)}</p>` : null}
   ${hint(Z.tradeoffs[r.s.method])}</div>`,
  )}
   <p><strong>${pair.message}</strong></p>${hint("A price comparison cannot certify a company or guarantee a bill.")}`;
}

export function page(b) {
  const rows = Z.costs(b),
    names = Object.fromEntries(rows.map((r, i) => [r.id, `${i + 1} · ${r.sheet.title}`]));
  return html`${U.head(
    "Moving costs",
    "Use the prices you were given. Compare a mover, a rental, a container or your own vehicle.",
    [
      button("costOption", "New option", "solid", "plus"),
      button("rate", "Check a rate", "outline", "money"),
      button("drive", "Plan your trips", "outline", "time"),
      button("ways", "Compare ways to move"),
      rows.length ? button("print", "Print costs", "plain", "print", "costs") : null,
      go("plan", "Back to plan"),
    ],
  )}
 <div class="spread"><div class="flow">
  ${
    rows.length >= 2
      ? html`<section>
    <h2>Compare two options</h2>
    <form id="compare-costs">
      ${pair(select("left", "First option", rows[0].id, names), select("right", "Second option", rows[1].id, names))}
      <p class="error" hidden tabindex="-1" role="alert"></p>
      ${U.submit("Compare")}
      <div id="cost-results" tabindex="-1" aria-live="polite"></div>
    </form>
  </section>`
      : null
  }
  ${rows.length ? rows.map((r) => html`<section class="cost-sheet" tabindex="-1" id="option-${r.id}">${reviewLines(Z.review(b, r))}</section>`) : U.empty("Start with one option", "Choose the written prices to include. Add a rate for each shift, storage period or trip. Unchecked costs stay open.", button("costOption", "Create first option", "link", "plus"))}
 </div><aside><section>
   <h2>Count each charge once</h2>
   <p>Use the same belongings, dates, services and access. A deposit credited toward the price is already part of that price.</p>
   ${hint(W.explanation)}
   <p>Prices are separate from payments, refunds and extra requests. Save a copy after changes. Each copy keeps the latest working options.</p>
   <div class="actions">${go("movers", "Movers & quotes")}${go("transport", "Equipment & help")}${go("money", "Money")}</div>
 </section></aside></div>`;
}

export function paper(b) {
  return html`<p>${W.explanation}</p><p>Review all questions and dated original paperwork before choosing. The options do not book services or alter your payments.</p>
 ${Z.costs(b).map((r) => html`<section class="cost-sheet">${reviewLines(Z.review(b, r), true)}</section>`)}`;
}
