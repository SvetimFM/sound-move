import * as Agenda from "./agenda.mjs";
import * as Agreement from "./agreement.mjs";
import * as BidView from "./bidview.mjs";
import * as D from "./bookings.mjs";
import * as C from "./capacity.mjs";
import * as ClaimView from "./claimview.mjs";
import * as CleanView from "./cleanview.mjs";
import * as Clock from "./clockbook.mjs";
import * as N from "./companies.mjs";
import * as Q from "./compare.mjs";
import * as Y from "./costs.mjs";
import * as E from "./engine.mjs";
import * as FileWords from "./filewords.mjs";
import * as Finder from "./finder.mjs";
import * as Handout from "./handout.mjs";
import * as H from "./home.mjs";
import * as HousingView from "./housingview.mjs";
import * as Incident from "./incident.mjs";
import * as L from "./labels.mjs";
import * as Loss from "./loss.mjs";
import * as MailView from "./mailview.mjs";
import * as NightView from "./nightview.mjs";
import * as OfferDesk from "./offerdesk.mjs";
import * as Opener from "./opener.mjs";
import * as PackView from "./packview.mjs";
import * as B from "./payment.mjs";
import * as PiecePages from "./piecepages.mjs";
import * as X from "./planning.mjs";
import * as V from "./proof.mjs";
import * as R from "./records.mjs";
import * as ReleaseView from "./releaseui.mjs";
import * as S from "./scope.mjs";
import * as Apart from "./separate.mjs";
import * as SpaceView from "./spaceview.mjs";
import * as T from "./transport.mjs";
import * as TT from "./truckwords.mjs";
import * as U from "./ui.mjs";
import * as Urgent from "./urgent.mjs";
import * as Verify from "./verify.mjs";
import * as RoomView from "./walkview.mjs";
import * as WeightView from "./weightview.mjs";

const { html, button, icon, iconBtn, go, head, section, warning, link, remove, empty } = U;
const fileText = FileWords.text("en");
const linkLabels = {
  curb: "Seattle parking",
  container: "Street permits",
  usps: "USPS",
  reuse: "King County directory",
  wa: "Washington UTC",
  federal: "FMCSA",
};
export function examples() {
  return html`<p>Practice with fictional companies and amounts. No one is contacted. Leave your own details out of an example.</p>
   <div class="examples">
   ${[
     [
       "quotes",
       "Compare quotes",
       "Seattle to Bellevue. Check a proposed price change and an elevator reservation that no longer fits.",
     ],
     [
       "bids",
       "Spot a disputed offer",
       "Seattle to Portland. A broker quotes $570 less. Check a separate shuttle charge and what the carrier said about the payee.",
     ],
     [
       "counts",
       "Find gaps in a quote",
       "Seattle to Tacoma. Read a short $850 offer. Check how many chairs and boxes it covers and what to ask about a lamp.",
     ],
     [
       "family",
       "Find missing chairs",
       "Seattle to Tacoma. Use “Find a mover sticker” to check B-003 for the chairs and B-03 for a carton. Check the count before recording delivery.",
     ],
     [
       "delivery",
       "Check a delivery bill",
       "Seattle to Bellevue. Check a $7,250 invoice, a $200 credit and a separate $2,400 request in Money.",
     ],
   ].map(
     ([key, label, detail]) =>
       html`<div>${button("tryMove", label, "outline", "arrow", key)}<p>${detail}</p></div>`,
   )}
   </div>
   <p class="caption">Exit example returns you to your own setup in this tab. Your details stay out of the example.</p>`;
}
export function welcome(p = E.blank().profile) {
  return html`<div class="welcome">
    <div class="intro">
      <h1 tabindex="-1">Your Seattle move.</h1>
      <p class="lede">Check movers, compare quotes and track your boxes all the way home.</p>
      ${Urgent.entry()}
      ${Verify.start()}
      ${Opener.form(p)}
    </div>
    <figure id="scene"></figure>
  </div>
  <section class="shortcuts" aria-labelledby="begin-here"><h2 id="begin-here" class="quick-title">Start with what you have</h2>
    ${button("quickPicks", html`Count a room${icon("arrow")}`, "shortcut", "items")}
    ${button("quickList", html`Bring in a list${icon("arrow")}`, "shortcut", "items")}
    ${button("quickQuote", html`Check a quote${icon("arrow")}`, "shortcut", "movers")}
    ${button("checkMath", html`Check charges${icon("arrow")}`, "shortcut", "money")}
    ${button("quickCharge", html`Log an extra charge${icon("arrow")}`, "shortcut", "money")}
    ${button("crew", html`Time the crew${icon("arrow")}`, "shortcut", "time", "start")}
    ${button("quickRelease", html`Record a delivery problem${icon("arrow")}`, "shortcut", "truck")}
  </section>
  <details class="opening-tools">
    <summary>More moving tools · <span lang="es">Más herramientas</span></summary>
    <div class="home-tools">
      <div><h3>Rental homes · <span lang="es">Viviendas</span></h3>
        ${RoomView.launch()}${RoomView.launch(null, true)}</div>
      <div><h3>Before packing · <span lang="es">Antes de empacar</span></h3>
        ${PackView.launch()}${PackView.launch("es")}
        ${CleanView.launch()}${CleanView.launch("es")}</div>
      <div><h3>Leaving home · <span lang="es">Al salir</span></h3>
        ${NightView.launch()}${NightView.launch("es")}</div>
      <div><h3>Address changes · <span lang="es">Cambio de dirección</span></h3>
        ${MailView.launch()}${MailView.launch("es")}</div>
      <div><h3>Utilities · <span lang="es">Servicios</span></h3>
        ${button("utilities", "Utilities & suspicious bills", "link", "phone")}
        ${button("utilities", html`<span lang="es">Servicios y cobros sospechosos</span>`, "link", null, "old", "es")}</div>
      <div><h3>Shipment weight · <span lang="es">Peso del envío</span></h3>
        ${WeightView.launch()}${WeightView.launch("es")}</div>
      <div><h3>Loss or damage · <span lang="es">Pérdidas o daños</span></h3>
        ${ClaimView.launch()}${ClaimView.launch("es")}</div>
      <div><h3>Trips &amp; parking</h3>
        ${button("drive", "Plan your trips", "link", "time")}
        ${button("parking", "Plan Seattle parking", "link", "plan")}</div>
      <div><h3>Prices &amp; protection</h3>
        ${button("rate", "Check a rate", "link", "money")}
        ${button("checkMath", html`<span lang="es">Revisar los cargos</span>`, "link", "money", "es")}
        ${Loss.link()}</div>
      <div><h3>Renters · <span lang="es">Inquilinos</span></h3>
        ${HousingView.launch("en")}${HousingView.launch("es")}</div>
    </div>
  </details>`;
}

// The lifecycle stage and each calendar window mean different things.
// A bid can supply a range even when the resident hasn't chosen a date.
function tripDates(b) {
  const terms = E.chosen(b)?.terms;
  return ["pickup", "delivery"].map((key) => {
    const planned = b.profile[`${key}On`],
      offered = terms?.[key];
    return [
      E.STAGES[key],
      planned
        ? E.dayName(planned)
        : offered
          ? `${E.when(offered.earliestOn, offered.latestOn)} · on offer`
          : "Date open",
    ];
  });
}

export function openPreview(b, replacing, dirty, setup = false) {
  const warnings = [...new Set(b.offers.flatMap((o) => E.handoff(b, o).concerns))];
  const issues = E.issues(b);
  const shipment = E.cargo(b);
  const requests = Incident.requestHistory(b);
  const totals = E.balance(b);
  return html`<h3>${E.trip(b.profile)}</h3>
   <p>${b.demo ? "Fictional example · " : null}${E.METHOD[b.profile.method]}</p>
   ${U.datalist([
     ["Stage", E.STAGES[b.stage]],
     ...tripDates(b),
     ...E.reservations(b)
       .filter((r) => E.utilityHome(r.kind))
       .map((r) => [r.label, E.dayName(r.startOn)]),
     ...["old", "new"]
       .filter((home) => b.done.includes(`services-${home}`))
       .map((home) => [E.utilityTitle(home), "Marked done in the copy"]),
     ...(b.mail ? [["Mail & address review", `${b.mail.length} of 3 reviewed`]] : []),
     ["Offers", b.offers.length],
     ["Company checks", b.checks.length],
     ["Pieces", b.items.reduce((s, i) => s + X.amount(b, i.id), 0)],
     ...(b.planning
       ? [
           ["Working options", b.planning.costs.length],
           ["Prospective companies", b.planning.leads.length],
           ["Group counts", b.planning.counts.length],
           ["Sticker lists", b.planning.stickers.length],
         ]
       : []),
     ["Ledger entries", b.entries.length],
     ...(b.entries.some((e) => e.kind === "payment" || e.kind === "refund")
       ? [[fileText("paid"), E.dollars(totals.paid)]]
       : []),
     ...(requests.followUp
       ? [
           [fileText("extra"), E.dollars(totals.extras)],
           [fileText("followUp"), requests.followUp],
         ]
       : []),
     ["Truck notes", b.journal.length],
     ...(b.separate ? [["Personal checks and corrections", b.separate.length]] : []),
     ...(shipment.held
       ? [
           ["Off the load", shipment.held],
           ["Brought home separately", shipment.personal],
         ]
       : []),
     ...Clock.count(b),
     ["Issues", issues.length],
     ["Still open", issues.filter((r) => r.state !== "resolved").length],
     ...(b.worksheets
       ? [
           ["Booking records", b.worksheets.reservations.length],
           ["Room records", b.worksheets.placements.length],
         ]
       : []),
   ])}
    ${requests.followUp ? html`<p>${fileText("requestCaution")} ${fileText("requestNumbers")}</p>` : null}
    ${shipment.separateConflicts ? warning(Apart.conflict) : null}
    ${b.done.includes("utilities") ? html`<p>The earlier joint utility reminder leaves both homes to check separately.</p>` : null}
   ${b.done.some((k) => k.startsWith("services-")) || b.bookings.some((b) => E.utilityHome(b.kind)) ? html`<p>Check these dates with each provider. A utility reminder does not start or stop service.</p>` : null}
   ${RoomView.preview(b)}
   ${ReleaseView.preview(b)}
    ${warnings.length ? warning(html`<strong>Check the original paperwork and independent contacts</strong><ul>${warnings.slice(0, 3).map((v) => html`<li>${v}</li>`)}</ul>${warnings.length > 3 ? `${warnings.length - 3} more to review in Movers.` : null}`) : null}
    ${b.planning?.costs.length ? warning("Recheck imported prices, coverage and sources before comparing options.") : null}
    <p>Confirm the source of this file. Homer checks the format. Anyone with access to the file may have edited its contents.</p>
    ${b.checks.length ? html`<p>Recheck the companies independently before handing over money or belongings.</p>` : null}
    ${setup ? warning("Opening this file will clear the setup you started in this tab. Cancel to keep it.") : null}
    ${replacing ? warning(dirty ? "This replaces your move in memory, including unsaved changes. Cancel and save a copy first if needed." : "This replaces the move in memory. Your saved files will be unchanged.") : null}`;
}
function actOn(t, primary = false) {
  if (primary && t.booking) {
    const home = E.utilityHome(t.booking.kind);
    return home
      ? button("utilities", "Review utility date", "solid", "plan", home, "date")
      : button("book", "Review appointment", "solid", "plan", t.booking.id);
  }
  const style = primary ? "solid" : "link";
  if (t.key === "address") return MailView.launch("en", primary);
  if (t.key === "essentials") return NightView.launch("en", "bag", primary);
  if (t.ref && t.section === "companies")
    return button("seeLead", "Open contact", style, null, t.ref);
  if (t.key === "services-old" || t.key === "services-new")
    return button(
      "utilities",
      t.key === "services-old" ? "Old home utilities" : "New home utilities",
      style,
      null,
      t.key.slice("services-".length),
    );
  if (["curb", "container"].includes(t.link))
    return button(
      "parking",
      `Check ${t.key.endsWith("-pickup") ? "pickup" : "delivery"} ${t.key.startsWith("post-") ? "notice" : "parking"}`,
      style,
      null,
      t.key.endsWith("-pickup") ? "pickup" : "delivery",
    );
  if (t.key === "access") return button("access", "Review building access", style);
  if (t.key === "plan-days") return button("profile", "Review dates", style, null, "dates");
  if (t.key === "plan-place") return go("transport", "Equipment & help", style);
  if (t.section && (!t.link || primary || t.key.startsWith("check-")))
    return go(
      t.section,
      primary
        ? t.section === "transport"
          ? "Equipment & help"
          : `Open ${U.TABS[t.section].toLowerCase()}`
        : undefined,
      style,
    );
  return null;
}
function taskRow(t, today, reference = false) {
  const serviceDate = E.utilityHome(t.booking?.kind);
  const timing = Agenda.timing(t, today, E.when, reference);
  const external = t.link && !["curb", "container"].includes(t.link);
  return html`<li class="task ${t.done ? "done" : ""}" tabindex="-1" id="task-${t.key}">
    ${
      t.ref
        ? html`<div class="task-ref">${icon("plan")}<strong>${t.title}</strong></div>`
        : html`<label class="check"><input type="checkbox" data-task="${t.key}" aria-describedby="when-${t.key}" ${t.done ? "checked" : ""}><span>${t.title}</span></label>`
    }
    <div class="task-meta"><span class="date" id="when-${t.key}">${timing}</span>
      ${actOn(t)}
      ${external ? link(t.link, linkLabels[t.link]) : null}
      ${t.key === "access" && !t.done ? button("book", "Add an elevator date") : null}
      ${t.booking ? [serviceDate ? button("utilities", "Change date", "link", null, serviceDate, "date") : button("book", "Reschedule", "link", null, t.booking.id), remove("bookings", t.booking.id, t.booking.label)] : null}</div>
  </li>`;
}
function timeline(schedule, today, chronological) {
  const sorted = schedule.active && chronological;
  const groups = Agenda.display(schedule, sorted);
  const any = schedule.total > schedule.done.length;
  return html`
    ${
      schedule.active && groups.length
        ? html`<div class="line agenda-control">
      <strong>${sorted ? "By date" : (schedule.caption ?? "Dates to check")}</strong>
      ${button("order", sorted ? "Show priorities first" : "Show in date order")}
    </div>`
        : null
    }
    <p class="caption">Suggested dates help you plan. Check actual deadlines directly. A checkmark doesn’t book a service or reserve space.${!sorted && schedule.active ? " Switch to date order for the original suggestions." : null}</p>
    ${groups.map(
      (g) => html`<div class="agenda-group ${g.key === "first" ? "start-here" : ""}">
       ${schedule.active && !sorted ? html`<h3>${Agenda.headings[g.key]}</h3>` : null}
       <ul class="rows">${g.rows.map((t) => taskRow(t, today, sorted))}</ul></div>`,
    )}
    ${!any ? empty("Checklist complete", "Your delivery and issue records remain separate.") : null}
    ${schedule.done.length ? html`<details id="done"><summary>Completed (${schedule.done.length})</summary><p class="caption">Uncheck to reopen. Changes can reopen parking or utility checks.</p><ul class="rows">${schedule.done.map((t) => taskRow(t, today))}</ul></details>` : null}`;
}
function plan(b, chronological) {
  const today = E.dayLocal(),
    schedule = E.agenda(b, today),
    focus = E.priority(b, today, new Date(), schedule),
    dates = E.dates(b),
    selection = focus.task ? schedule.dated.find((t) => t.key === focus.task) : null,
    conflicts = E.conflicts(b);
  const direct = focus.incident
    ? Incident.link(focus, "solid")
    : focus.request
      ? button("draft", "Request a breakdown", "solid", "file", focus.request)
      : focus.dateConflict
        ? button("reservations", "Review dates", "solid", "plan")
        : selection
          ? actOn(selection, true)
          : focus.section === "plan"
            ? null
            : go(
                focus.section,
                focus.section === "transport"
                  ? "Equipment & help"
                  : `Open ${U.TABS[focus.section].toLowerCase()}`,
                "solid",
              );
  const next = direct ?? button("timeline", "See timeline", "solid", "plan");
  return html`${head(
    E.trip(b.profile),
    [
      E.METHOD[b.profile.method],
      E.STAGES[b.stage],
      ...tripDates(b).map(([key, value]) => `${key} ${value === "Date open" ? "open" : value}`),
    ].join(" · "),
    [button("profile", "Edit move", "outline", "edit")],
  )}
    <div class="spread">
      <div class="flow">
        <section class="focus"><p class="kicker">${b.stage === "closed" ? "Your home" : (schedule.caption ?? "Up next")}</p>
          <h2 id="next-move" tabindex="-1">${focus.title}</h2><p>${focus.detail}</p>${next}${schedule.active && direct ? button("timeline", "See timeline", "link") : null}
        </section>
        ${focus.flags.length ? html`<section class="important"><h2>Worth a look</h2>${focus.flags.map((f) => html`<div class="flag"><h3>${f.title}</h3><p>${f.detail}</p>${f.alert ? B.concernButton(b, f.alert) : f.incident ? Incident.link(f) : f.section === "plan" ? button("reservations", "Review dates") : go(f.section)}</div>`)}</section>` : null}
        <div class="actions plan-actions">${[
          button("ways", "Compare ways to move"),
          go("transport", "Equipment & help"),
          E.streetStops(b).length && b.stage !== "closed"
            ? button("parking", "Plan Seattle parking", "link", "plan")
            : null,
          go("costs", "Compare costs"),
          button("print", "Print plan", "plain", "print", "plan"),
        ]}</div>
        <section id="timeline" tabindex="-1">
          ${section("Timeline", button("book", "Add a date", "link", "plus"))}
          ${b.stage !== "closed" ? button("profile", "Review a date change", "link", "plan", "dates") : null}
          <div class="line subtle"><span>${schedule.done.length} of ${schedule.total} done</span>${button("calendar", "Export calendar", "link", "save")}</div>
          ${timeline(schedule, today, chronological)}
        </section>
      </div>
      <aside>
        ${H.care(b)}${N.dates(b)}
        <section id="dates" tabindex="-1"><h2>Your dates</h2>${U.datalist(tripDates(b))}
          ${(!b.profile.pickupOn && dates.pickup) || (!b.profile.deliveryOn && dates.delivery) ? html`<p class="caption">Until you choose a day, preparation checks use the start of each offer window. The calendar shows the full range.</p>` : null}
          ${conflicts.filter((c) => focus.detail !== c && !focus.flags.some((f) => f.detail === c)).map(warning)}
          ${E.reservations(b).map((r) => html`<div class="line reserve"><div><strong>${r.label}</strong><small>${E.when(r.startOn, r.endOn)}</small></div>${E.utilityHome(r.kind) ? iconBtn("utilities", `Change ${r.label}`, "edit", E.utilityHome(r.kind), "date") : iconBtn("book", `Change ${r.label}`, "edit", r.id)}</div>`)}
          ${D.schedule(b)}
          <div class="actions">${button("profile", "Change trip dates", "link", null, "dates")}${button("book", "Add a date", "link", "plus")}${button("utilities", "Utilities & suspicious bills", "link", "phone")}${b.stage === "closed" ? MailView.launch() : null}</div>
          <div id="rental-entry" tabindex="-1" class="actions">${RoomView.launch(b)}</div>
        </section>
        ${
          E.withMover(b) && b.stage === "planning"
            ? html`<section><h2>Access & services</h2><p>${
                S.needs(b)
                  ? S.topics(S.needs(b))
                      .map((k) => R.SERVICE[k])
                      .join(" · ") || "No services selected"
                  : "Prepare the same request for every bidder."
              }</p>${button("access", S.needs(b) ? "Edit needs" : "Set needs", "link", "edit")}</section>`
            : null
        }
        <section><h2>At the truck</h2><p>Write down any new charge before you lose the details. Keep the original paperwork.</p>
          ${button("entry", "Log an extra charge", "outline", "money", "extra_requested")}
          <div class="actions">${button("contacts", "Get mover help", "link", "help")}</div></section>
        <section class="phase"><h2>Move stage</h2><p>${E.STAGES[b.stage]}. You can change this at any time without changing the delivery count.</p>${button("stage", "Change stage", "link", "edit")}</section>
      </aside>
    </div>`;
}
function reviewParty(b, o, subject) {
  const { check, label, concerns, gaps } = E.authority(b, o, subject);
  const which = subject === "company" ? o.terms.vendor : o.terms.carrier;
  const number = b.offers.findIndex((row) => row.id === o.id) + 1;
  return html`<div class="party"><div><strong>${subject === "company" ? "Company" : "Carrier"} · ${label}</strong>
    <span>${subject === "company" ? o.terms.vendor : o.terms.carrier}</span>
    ${
      check
        ? html`<small>Latest check · ${[E.SOURCE[check.source], E.dayName(E.dayLocal(new Date(check.occurredAt))), check.registeredName, check.registration].filter(Boolean).join(" · ")}</small>
       ${E.inquiry(b, check) ? html`<small>${E.callSummary(b, check)}</small>` : null}`
        : null
    }
       ${concerns.length ? html`<small><strong>Still open across your checks</strong></small>` : null}
       ${concerns.map((c) => html`<small class="concern">${c}</small>`)}
       ${check && gaps.length ? html`<small>${gaps[0]}</small>` : null}</div>
    ${button("check", html`${check ? "Recheck" : "Record check"}<span class="sr"> · ${subject} · ${which} · Offer #${number}</span>`, "outline small", null, o.id, subject)}</div>`;
}
export function comparison(b) {
  const offers = b.offers;
  const rows = offers.map((o) => S.review(b, o));
  const data = offers.map((o, i) => [
    ...E.termRows(o.terms),
    V.sizeKey(b, o),
    ...Q.comparableRows(rows[i]),
  ]);
  const different = new Set(rows.map((r) => r.planned)).size > 1;
  return html`${different ? warning("The planned carton counts differ. Use the same plan to compare these offers.") : null}<p class="caption">${S.method}</p><div class="table-wrap" tabindex="0" role="region" aria-label="Compare terms, scroll horizontally for more">
    <table><caption class="sr">Every offer in entry order. Missing terms are shown explicitly.</caption>
      <thead><tr><th scope="col">Terms</th>${offers.map((o, i) => html`<th scope="col">${i + 1}. ${E.OFFER[o.kind]}<br>${o.terms.vendor}</th>`)}</tr></thead>
      <tbody>${data[0].map(([name], index) => html`<tr><th scope="row">${name}</th>${data.map((rows) => html`<td>${rows[index][1]}</td>`)}</tr>`)}</tbody>
    </table></div>`;
}
function versionWork(b, o, review, featured) {
  const t = o.terms,
    active = b.selected === o.id,
    previous = E.byId(b.offers, o.baselineId),
    number = b.offers.indexOf(o) + 1,
    records = b.checks.filter((c) => c.offerId === o.id);
  const named = (action, title, style, symbol = null) =>
    button(
      action,
      html`${title}<span class="sr"> · Offer #${number} · ${t.vendor}</span>`,
      style,
      symbol,
      o.id,
    );
  return html`<div class="version-work">
    ${reviewParty(b, o, "company")}${E.reviewsCarrier(b, o) ? reviewParty(b, o, "carrier") : null}
    <div class="actions revision-actions">
      ${named("readOffer", "Check a new agreement", "link", "file")}
      ${named("offer", "Revise by hand", "link", "edit")}
      ${active ? button("choose", html`Deselect<span class="sr"> offer #${number}</span>`, "link") : o.kind !== "proposed" ? named("choose", "Select this offer", "outline") : null}
    </div>
    ${o.kind === "proposed" ? html`<p class="caption">A proposal can’t set your dates or payments. If both sides have agreed, save the new terms as a separate revision.</p>` : null}
    ${previous ? Agreement.summary(b, o, previous, review.changes, featured) : null}
    ${N.offerControl(b, o)}
    ${Q.scopeCard(b, o, review.scope)}
    <details class="work-tools" id="history-${o.id}"><summary>All terms &amp; checks<span class="sr"> · Offer #${number}</span></summary>
      ${U.datalist(E.termRows(t))}
      <p class="caption">Entered ${E.instant(o.occurredAt)}. A recorded match is your own check. Recheck after 30 days, opening a file or a change in crew, payee or terms.</p>
      ${records.map((c) => html`<div class="line"><small>${[E.instant(c.occurredAt), E.SOURCE[c.source], c.subject, E.historyLabel(b, o, c), c.registeredName, c.registration, E.callSummary(b, c)].filter(Boolean).join(" · ")}</small>${remove("checks", c.id, "registration check")}</div>`)}
      ${V.offerControl(b, o)}
      ${button("remove", `Remove offer #${number}`, "link concern", "bin", o.id, "offers")}
    </details>
    <div class="actions tight">
      ${named("questions", "Draft questions", "outline", "file")}
      ${b.offers.length > 1 ? named("bidPair", "Compare this offer", "link", "movers") : null}
      ${named("paymentHelp", "Before you pay", "link", "money")}
      ${Loss.link()}
    </div>
  </div>`;
}

// The first check stays visible on the list. The remaining items move
// with their own controls. Closing this section can discard all its nodes.
const concerns = (review) => (review.alert ? review.flags.slice(1) : review.flags);
function firstCaution(review, flags) {
  return flags.length
    ? `${flags.length}${review.alert ? " more" : ""} to review · ${flags[0]}`
    : null;
}
export function earlierVersion(b, o, displayed) {
  const review = E.offerReview(b, o);
  const flags = concerns(review);
  // An independent check may have aged since the list was displayed.
  // Only skip the first caution if that same message is still visible.
  const rest = displayed === firstCaution(review, flags) ? flags.slice(1) : flags;
  return html`${rest.length ? html`<ul class="cautions">${rest.map((f) => html`<li>${f}</li>`)}</ul>` : null}
    ${versionWork(b, o, review, false)}`;
}

function offerRow(b, o, featured = false) {
  const t = o.terms,
    active = b.selected === o.id,
    review = E.offerReview(b, o),
    previous = E.byId(b.offers, o.baselineId),
    number = b.offers.indexOf(o) + 1,
    dated = E.dayLocal(new Date(o.occurredAt)),
    credit = previous && E.receipts(b, o.id).warning,
    flags = concerns(review),
    compact = !featured && OfferDesk.longHistory(b);
  const caution = firstCaution(review, flags);
  const tools = compact ? null : versionWork(b, o, review, featured);
  return html`<article id="offer-${o.id}" class="offer${featured ? " featured-offer" : compact ? " earlier-offer" : ""}" tabindex="-1" aria-label="Offer #${number} · ${E.offerLabel(o)}${active ? " · Selected" : null}">
    <p class="kicker offer-stamp"><span>${active ? "In your plan · " : null}#${number} · ${E.OFFER[o.kind]}</span> <time datetime="${dated}">${E.dayName(dated)}</time></p>
    <div class="line title-line">${featured ? html`<h2>${t.vendor}</h2>` : html`<h3>${t.vendor}</h3>`}<strong>${E.priceText(t.total)}</strong></div>
    <p class="subtle">${E.ROLE[t.role]} · ${E.PRICE[t.quoteType]}${t.identifier ? ` · ${t.identifier}` : null}${t.carrier ? ` · Carrier ${t.carrier}` : null}${featured ? ` · Deposit ${E.priceText(t.deposit)}` : null}</p>
    ${previous ? html`<p class="caption">Revises #${b.offers.findIndex((x) => x.id === previous.id) + 1} · ${review.changes.length ? (review.changes.length === 1 ? "1 recorded change" : `${review.changes.length} recorded changes`) : "No changes in recorded fields"}</p>` : null}
    ${review.alert ? html`<p class="concern">${review.alert.summary}</p>${B.concernButton(b, review.alert)}` : null}
    ${credit ? warning(credit) : null}
    ${
      caution
        ? compact
          ? html`<p class="first-caution">${caution}</p>`
          : html`<details class="cautions"><summary>${caution}</summary>
      <ul>${flags.map((f) => html`<li>${f}</li>`)}</ul></details>`
        : html`<p>Review the original paperwork. A completed check can’t guarantee a mover’s conduct.</p>`
    }
    ${featured ? tools : html`<details id="open-${o.id}" class="work-tools version-tools"${compact ? html` data-version="${number}"` : null}><summary>Review offer #${number}<span class="sr"> · ${E.offerLabel(o)}</span></summary>${compact ? html`<div data-offer-body></div>` : tools}</details>`}
  </article>`;
}
function movers(b) {
  const [lead, ...others] = OfferDesk.order(b);
  const add = button("offer", "Add a quote", "solid", "plus");
  const read = button("readOffer", "Read an agreement", "outline", "file");
  const compare = button("bidPair", "Compare two offers", "outline", "movers");
  return html`<div class="offer-desk">
    <div class="desk-start">
      <h1 tabindex="-1">Movers &amp; quotes</h1>
      ${lead ? (E.chosen(b) ? null : html`<p>No offer selected. Showing the newest entry.</p>`) : html`<p>Start with a company name, a written estimate or a search for movers.</p>`}
      <div class="actions">${add}${others.length ? html`${compare}${OfferDesk.launch(b)}` : read}</div>
    </div>
    <div class="spread"><div class="flow">
      ${lead ? html`<section aria-label="Your offers">${offerRow(b, lead, true)}</section>` : html`<section>${Verify.start()}${N.shortcut(b)}</section>`}
      <section class="desk-resources">
        ${
          lead
            ? html`<details id="offer-tools" class="work-tools"><summary>Shortlist, mover checks &amp; costs</summary>
           <div class="actions">${go("companies", "Shortlist")}${Verify.start()}
           ${others.length ? read : null}${button("checkMath", "Check charges & credits", "link", "money")}${go("costs", "Compare costs")}</div>
        </details>`
            : html`<div class="actions">${button("checkMath", "Check charges & credits", "link", "money")}${go("costs", "Compare costs")}${Loss.link()}</div>`
        }
        ${lead ? BidView.shortcut(b) : null}
      </section>
      ${Q.accessSummary(b)}
      ${
        others.length
          ? html`<section>
        ${section(others.length === 1 ? "One other offer" : `${others.length} other offers`)}
        <p class="caption">Newest first. Open any offer to check it or record a revision. Your plan changes only when you choose.</p>
        ${others.map((o) => offerRow(b, o))}
        ${others.length >= 4 ? button("workTop", "Back to your offers", "link", "up") : null}
      </section>`
          : null
      }
    </div><aside>
      ${U.regulator(b.profile)}${lead ? N.shortcut(b) : null}
      <section><h2>Before you pay</h2><ol><li>Call a number obtained independently. Ask if the company is a broker or a carrier.</li>
        <li>Match the registration and legal name to the paperwork. Check the actual carrier separately.</li>
        <li>Ask about stairs, long carries, shuttles and packing. Keep written changes and receipts.</li></ol>
      ${button("profile", "Change route", "link", "edit")}</section></aside></div>
    ${
      others.length
        ? html`<section class="full" id="compare" tabindex="-1">${section("Side by side")}
    ${OfferDesk.longHistory(b) ? html`<details class="work-tools" data-version="table" id="all-terms"><summary>All ${b.offers.length} offers in entry order</summary><div data-offer-body></div></details>` : comparison(b)}</section>`
        : null
    }
  </div>`;
}
function itemRow(b, item, observed, check) {
  return html`<li class="piece" data-find-id="${item.id}" id="piece-${item.id}" tabindex="-1"><div class="piece-text"><small>${E.tag(item)}${X.amount(b, item.id) > 1 ? ` · ${X.amount(b, item.id)} pieces` : null}${item.fragile ? " · Fragile" : null}</small>
     <strong>${item.label}</strong>${PackView.itemPrompt(item.id, check)}${item.disposition !== "move" ? html`<small>${E.DISPOSITION[item.disposition]}</small>` : null}</div>
    <div class="actions tight">${item.disposition === "move" ? html`<label class="check"><input type="checkbox" data-pack="${item.id}" ${item.packed ? "checked" : ""}><span>Packed<span class="sr"> · ${E.tag(item)} · ${item.label}${X.amount(b, item.id) > 1 ? ` · all ${X.amount(b, item.id)} pieces` : null}</span></span></label>` : null}
      ${C.control(b, item)}
      ${observed ? null : iconBtn("item", `Edit ${E.tag(item)}`, "edit", item.id)}
      ${remove("items", item.id, E.tag(item))}</div></li>`;
}

// Compute room order and the complete loading history once per revision.
// A page renderer sees only the lines it will draw, grouped as before.
function byRoom(items) {
  const groups = new Map();
  for (const item of items) {
    if (!groups.has(item.room)) groups.set(item.room, []);
    groups.get(item.room).push(item);
  }
  return groups;
}
export function pieceList(b, tab, mode) {
  if (!b || !["items", "truck"].includes(tab)) return null;
  if (tab === "items") {
    const packIndex = PackView.check(b.items);
    const observed = new Set(b.conditions.map((c) => c.subjectId));
    const ordered = [...byRoom(b.items).values()].flat();
    const entries = new Map(ordered.map((i) => [i.id, i]));
    return {
      packIndex,
      observed,
      rows: Finder.index(b, tab, mode, ordered),
      render: (shown) => html`<div id="matching-pieces">
    ${[...byRoom(shown.map((r) => entries.get(r.id)))].map(
      ([
        room,
        items,
      ]) => html`<div class="room">${section(room, html`<div class="actions tight">${b.stage !== "closed" ? iconBtn("quickPicks", `Count items in ${room}`, "items", "", room) : null}${iconBtn("item", `Add to ${room}`, "plus", "", room)}</div>`)}
    <ul class="rows">${items.map((i) => itemRow(b, i, observed.has(i.id), packIndex.get(i.id)))}</ul></div>`,
    )}
    </div>`,
    };
  }
  const load = E.cargo(b);
  const tags = new Map((b.planning?.stickers ?? []).map((s) => [s.subjectId, s.codes]));
  const entries = new Map(load.lines.map((l) => [l.item.id, l]));
  return {
    load,
    tags,
    rows: Finder.index(b, tab, mode, load.lines),
    render: (shown) =>
      html`<ul class="rows" id="matching-pieces">${shown.map((r) => loadRow(entries.get(r.id), mode === "delivery", tags.get(r.id) ?? []))}</ul>`,
  };
}
function items(b, _mode, list) {
  const arriving = ["delivery", "closed"].includes(b.stage);
  const { packIndex, observed } = list;
  const moving = b.items.filter((i) => i.disposition === "move");
  const amounts = X.quantities(b),
    units = (rows) => rows.reduce((n, i) => n + (amounts.get(i.id) ?? 1), 0);
  return html`${head(
    b.stage === "closed" ? "Your home record" : "Belongings",
    b.stage === "closed"
      ? "Your room list and any open issues are still here."
      : b.stage === "delivery"
        ? "Find a label and check what arrived. You can still add something you missed."
        : "Use one line per box. Identical loose pieces moving together can share a line.",
    [
      b.stage === "closed"
        ? null
        : button("quickPicks", "Count a room", b.items.length ? "plain" : "solid", "items"),
      b.stage === "closed" ? null : button("list", "Bring in a list", "plain", "file"),
      button(
        "item",
        "Add a piece",
        b.items.length || b.stage === "closed" ? "solid" : "plain",
        "plus",
      ),
    ],
  )}
    <div class="spread"><div class="flow">
      ${H.panel(b)}
      ${arriving && !packIndex.size ? html`<details><summary>Packing and recycling guides</summary>${PackView.summary(packIndex)}</details>` : PackView.summary(packIndex)}
      ${arriving ? html`<h2 id="manifest" tabindex="-1">Original moving list</h2>` : null}
      ${
        b.items.length
          ? html`<section><div class="line"><p class="subtle">${units(moving.filter((i) => i.packed))} of ${units(moving)} packed · ${units(b.items) - units(moving)} staying out</p>
      ${SpaceView.launch(b)}
      ${button("print", "Print labels", "link", "print", "labels")}
      ${["planning", "pickup"].includes(b.stage) ? Handout.launch() : null}</div>
      ${Finder.field("items")}
      ${PiecePages.contents(list)}
      ${observed.size ? html`<p class="caption">Piece names are locked once they have a truck record. Add a note at pickup or delivery to correct a description.</p>` : null}</section>`
          : empty(
              "Choose how to begin",
              "Count common items in English or Spanish, paste a list or open a CSV. Give each box a number, even when boxes have the same contents.",
              b.stage === "closed"
                ? null
                : button("list", "Paste a list or choose a file", "link", "file"),
            )
      }
    </div><aside>
      ${H.care(b)}
      ${
        arriving
          ? H.moveHistory(b)
          : html`${C.shortcut(b)}
      <section><h2>What to pack first</h2><p>Start with out-of-season things and books. Use smaller boxes for dense things. Cushion fragile items separately, fill gaps and check each box’s weight rating.</p>
      <p>Keep documents, keys and overnight supplies close. Keep access codes out of your records.</p>
      ${go("truck", "Check the truck")}</section>
      <section><h2>Leaving items behind?</h2><p>Change a piece to Donate, Sell, Store separately or Discard before pickup. Only pieces marked “Taking it” appear at the truck.</p>
        ${E.isSeattle(b.profile, "from") ? link("reuse", "King County reuse & recycling") : null}</section>`
      }</aside></div>`;
}

function loadRow(l, delivery, codes) {
  const current = delivery ? l.status : l.restored ? null : l.pickup?.status;
  const mark = delivery ? "received" : "loaded";
  const named = (text) =>
    html`${text}<span class="sr"> · ${E.tag(l.item)}${l.quantity > 1 ? ` · ${l.quantity} pieces` : null}</span>`;
  const quick = Finder.quickStatus(l, delivery ? "delivery" : "pickup");
  const label = delivery ? "Received" : "Loaded";
  // Group household decisions under the pickup they actually modify.
  // Device clock times can run backwards and are for display only.
  const checks = new Map();
  for (const decision of l.separate) {
    if (!checks.has(decision.pickupId)) checks.set(decision.pickupId, []);
    checks.get(decision.pickupId).push(decision);
  }
  const history = l.notes.map(
    (n) => html`<div class="line"><div><strong>${E.observation(n)}</strong>
    <small>${E.instant(n.occurredAt)}</small><p>${n.detail}</p>
    ${checks.get(n.id)?.map((decision) => html`<p>${Apart.labels[decision.choice]}<small>${E.instant(decision.occurredAt)}</small></p>`)}
    </div>${remove("conditions", n.id, "this observation")}</div>`,
  );
  const historyLength = l.notes.length + l.separate.length;
  return html`<li class="load-line" data-find-id="${l.item.id}" id="piece-${l.item.id}" tabindex="-1">
    <div class="line"><div class="piece-text"><small>${E.tag(l.item)}${l.quantity > 1 ? ` × ${l.quantity}` : null} · ${l.item.room}${l.item.fragile ? " · Fragile" : null}</small>
      <strong>${l.item.label}</strong>
      ${L.badges(codes)}
      <small class="${l.issue ? "concern" : ""}">${l.separateConflict ? Apart.conflict : l.personal ? Apart.labels.here : l.withheld ? Apart.kept : delivery ? (E.observation(l.delivery) ?? "Unchecked") : l.restored ? "Pickup unconfirmed" : (E.observation(l.pickup) ?? "Pickup unchecked")}${delivery && l.loaded ? " · Loaded at pickup" : null}${delivery && l.partialPickup ? ` · Pickup · ${E.observation(l.pickup)}` : null}</small>
    </div><div class="actions tight">
      ${l.reviewSeparate || l.quantity > 1 ? null : current === mark ? html`<span class="checked">${icon("tick")}${label}</span>` : quick ? button("mark", named(label), "outline small", "check", l.item.id, quick) : null}
      ${l.reviewSeparate ? button("separate", named(l.separateConflict ? "Review pickup" : "Review off-load choice"), "outline small", null, l.item.id, "truck") : button("observe", named(l.quantity > 1 ? (delivery ? "Count received" : "Count loaded") : current && current !== "unchecked" ? "Change / note" : "Other / note"), l.quantity > 1 ? "outline small" : "link", null, l.item.id, delivery ? "delivery" : "pickup")}
     ${button("stickers", named(codes.length ? "Edit stickers" : "Stickers"), "link", null, l.item.id)}
    </div></div>
    ${historyLength ? html`<details><summary>History (${historyLength})</summary>${history}</details>` : null}
  </li>`;
}
function checkHandoff(b) {
  if (!E.withMover(b)) return null;
  const { concerns, gaps, alert } = E.handoff(b);
  if (!concerns.length && !gaps.length)
    return html`<p class="check-again" id="at-handoff" tabindex="-1">Reconfirm the crew and payee if anything changes. Ask for a receipt.</p>`;
  const all = [...concerns, ...gaps];
  return html`<div class="handoff" id="at-handoff" tabindex="-1">
    ${warning(html`<strong>${concerns.length ? "Review before handoff or payment" : "Confirm who is here"}</strong><br>${all[0]}`)}
    ${alert ? B.concernButton(b, alert) : null}
    ${all.length > 1 ? html`<details><summary>${all.length - 1} more to check</summary><ul>${all.slice(1).map((v) => html`<li>${v}</li>`)}</ul>${alert ? go("movers", "Check the companies") : null}</details>` : null}
    ${alert ? null : go("movers", "Check the companies")}</div>`;
}

function returnToTools(title, count) {
  if (count < 12) return null;
  return html`<div class="work-return" role="group" aria-label="Move shortcuts">
   ${button("workTop", title, "link", "up")}
   ${Urgent.detour()}
   </div>`;
}

function truck(b, mode, list) {
  const delivery = mode === "delivery",
    { load, tags } = list,
    o = E.chosen(b);
  const [total, ...details] = Finder.totals(load, mode);
  const name = o ? o.terms.carrier || (o.terms.role === "carrier" ? o.terms.vendor : null) : null;
  return html`<div class="spread work-page">
    <div class="flow">
      <div class="work-top">
        <div class="line">
          <h1 tabindex="-1">At the truck</h1>
          ${load.lines.length ? button("findLoad", "Search list", "link", "search") : null}
        </div>
        <div class="switch" role="group" aria-label="Displayed list. Switching lists leaves your move stage unchanged.">
          ${["pickup", "delivery"].map((k) => html`<button type="button" aria-pressed="${mode === k}" data-act="mode" data-id="${k}">${E.STAGES[k]} list</button>`)}
        </div>
        <p class="work-count" id="load-count"><strong>${total}</strong>${details.length ? html`<span>${details.join(", ")}</span>` : null}</p>
        ${checkHandoff(b)}
        <div class="actions">
          ${button("checkTruck", TT.words.entry[0], "solid", "truck")}
          ${NightView.launch()}
          ${button("stage", html`Change stage <span class="sr">· currently ${E.STAGES[b.stage]}</span>`, "link", "edit")}
        </div>
        <details class="work-tools" id="truck-problems">
          <summary>Charges, weight &amp; delivery problems</summary>
          <div class="actions">
            ${button("entry", "Log an extra charge", "outline", "money", "extra_requested")}
            ${WeightView.launch()}
            ${button("release", "Delivery problem", "outline", "file")}
            ${delivery && (load.missing || load.damaged) ? ClaimView.launch() : null}
            ${button("contacts", "Goods held?", "link", "help")}
            ${go("issues", "Review issues")}
          </div>
        </details>
        <details class="work-tools" id="truck-records">
          <summary>Crew &amp; notes</summary>
          <div class="actions">
            ${Clock.launch(b)}
            ${button("journal", "Add note", "plain", "plus")}
            ${b.journal.length ? button("truckNotes", `See notes (${b.journal.length})`, "link") : null}
            ${!delivery && ["planning", "pickup"].includes(b.stage) && b.items.length ? Handout.launch() : null}
          </div>
        </details>
      </div>
      <section>
        <div class="line"><h2>${delivery ? "What arrived?" : "What’s going?"}</h2>${iconBtn("print", "Print the truck checklist", "print", "truck")}</div>
        <p class="caption">${delivery ? "A damaged piece counts as received. Found a missing box? Change it to Received." : "Loading a piece leaves its delivery unchecked. Use Other to mark what you kept."}</p>
        ${
          !load.lines.length
            ? empty(
                "Nothing on the list yet",
                "List one box or group of loose pieces per line. You can log a charge or take notes without any belongings.",
                go("items", "Add belongings"),
              )
            : html`${Finder.field("truck", delivery, tags.size > 0, load.held > 0 || load.separateConflicts > 0)}${tags.size ? L.lookup() : null}${returnToTools("Back to truck", load.lines.length)}${PiecePages.contents(list)}<div class="actions">${go("items", "See belongings")}${go("issues", "Review issues")}</div>`
        }
      </section>
      <section><div class="section-head"><h2 id="truck-notes" tabindex="-1">Truck notes</h2>${button("journal", "Add note", "link", "plus")}</div>
        ${
          b.journal.length
            ? html`<ul class="rows">${[...b.journal].reverse().map(
                (
                  n,
                ) => html`<li class="piece" tabindex="-1" id="truck-note-${n.id}"><div><small>${E.JOURNAL[n.kind]} · ${E.instant(n.occurredAt)}</small>
          <p class="prose">${n.detail}</p></div>${remove("journal", n.id, "note")}</li>`,
              )}</ul>`
            : html`<p class="subtle">Note who came, the name and number on the truck, any paperwork changes and photo filenames. Keep original photos separately.</p>`
        }
      </section></div>
      <aside>
        ${
          E.withMover(b)
            ? html`<section><h2>Who’s here?</h2><p>${name ? html`Expected carrier · <strong>${name}</strong>` : "No carrier confirmed in your selected terms."}</p>
          ${o ? html`<p>${E.offerLabel(o)}</p>` : null}
          <p>If the names differ, ask who has custody. Call a number you obtained independently and ask for written confirmation.</p>
          <p>“What is the legal name and number of the company taking my things? Where can I get a copy of the change before loading?”</p>
          <div class="actions">${go("movers", "Check movers")}${button("contacts", "Get help", "link", "help")}</div></section>`
            : null
        }
        <section><h2>Keep your evidence</h2><p>Photograph each piece before and after transit. Save signed paperwork, original images and receipts. Add a note here with a short reference.</p></section>
        <section><h2>Move stage</h2><p>Currently ${E.STAGES[b.stage].toLowerCase()}. Switching lists leaves the stage unchanged.</p></section>
      </aside>
    </div>`;
}

function money(b) {
  const requests = Incident.requestHistory(b);
  const totals = E.balance(b),
    receipts = E.receipts(b),
    o = E.chosen(b);
  const rows = [
    ["Reference", o ? E.offerReference(b, o) : "No selected offer"],
    [
      "Net paid on these terms",
      receipts.included ? E.dollars(totals.linked) : "No linked payments or refunds",
    ],
    [
      "Reference less linked payments",
      receipts.warning
        ? "Confirm earlier credits first"
        : totals.difference === null
          ? "Unknown"
          : E.dollars(totals.difference),
    ],
  ];
  return html`<div class="spread work-page"><div class="flow">
    <div class="work-top">
      <h1 tabindex="-1">Charges &amp; payments</h1>
      <div class="work-sums">${U.datalist([
        ["Net paid after refunds", E.dollars(totals.paid)],
        ["All extra requests", E.dollars(totals.extras)],
        ["Other expenses", E.dollars(totals.expenses)],
        ...(requests.followUp ? [[fileText("followUp"), requests.followUp]] : []),
      ])}
      ${requests.followUp ? html`<p class="caption">${fileText("requestCaution")}</p>` : null}</div>
      ${b.entries.length ? button("seeLedger", `See ledger (${b.entries.length})`, "link", "down") : null}
      ${checkHandoff(b)}
      ${receipts.warning ? warning(receipts.warning) : null}
      <p class="caption">Record requests and payments separately. Homer never pays a company.</p>
      <div class="actions">
        ${button("entry", "Log a request", "solid", "plus", "extra_requested")}
        ${button("entry", "Payment or expense", "outline", "money", "payment")}
      </div>
      <div class="actions">
        ${button("bill", "Check a bill", "link", "file")}
        ${button("paymentHelp", "Payment help", "link", "help")}
      </div>
      <details class="work-tools" id="money-costs">
        <summary>Costs, crew &amp; weight</summary>
        <div class="actions">
          ${go("costs", "Compare costs")}
          ${Clock.launch(b)}
          ${WeightView.launch()}
        </div>
      </details>
    </div>
    <section><div class="section-head"><h2 id="ledger" tabindex="-1">Your ledger</h2>
      ${button("print", "Print ledger", "link", "print", "money")}</div>
      ${
        b.entries.length
          ? html`${returnToTools("Back to totals", b.entries.length)}<ul class="rows">${[
              ...b.entries,
            ]
              .reverse()
              .map(
                (n) => html`<li class="ledger" id="entry-${n.id}" tabindex="-1">
        ${requests.rows.has(n.id) ? html`<p><strong>${Incident.requestLabel(requests.rows.get(n.id))}</strong></p>` : null}
        <div class="line"><strong>${E.CASH[n.kind]}</strong><strong class="price">${E.priceText(n.amount)}</strong></div>
        ${n.reason !== E.CASH[n.kind] ? html`<p class="prose">${n.reason}</p>` : null}
        <small>${E.instant(n.occurredAt)} · ${E.offerReference(b, E.byId(b.offers, n.offerId))}</small>
        ${receipts.labels.has(n.id) ? html`<p class="caption">${receipts.labels.get(n.id)}</p>` : null}
        ${
          n.kind === "extra_requested"
            ? html`<div class="actions tight">${requests.rows.get(n.id).state === "resolved" ? null : button("draft", "Request a breakdown", "link", "file", n.id)}
          ${button("incidentOpen", `Review charge ${requests.rows.get(n.id).number}`, "link", "arrow", n.id)}
          ${WeightView.launch("en", n.id)}${button("contacts", "Find help now", "link", "help")}</div>
          ${V.demand(b, n)}`
            : null
        }
        <div class="actions">${remove("entries", n.id, E.CASH[n.kind])}</div></li>`,
              )}</ul>`
          : empty(
              "Keep the receipt",
              "A request can be disputed or withdrawn. If you paid the charge, also record a payment.",
              button("entry", "Record a payment", "link", "plus", "payment"),
            )
      }
      </section></div><aside>
        <section><h2>Compare with your offer</h2>${U.datalist(rows)}
          ${totals.otherCount ? warning(`${totals.otherCount} payment or refund record(s) sit outside this offer.`) : null}
          <p class="caption">This is arithmetic for checking receipts. What you owe depends on the agreement and services. Only linked payments and refunds for the same parties count here.</p>${go("movers", "Review your offer")}</section>
        <section><h2>Unexpected charge?</h2><p>Keep the request, time and reason. Ask for the rates, quantities and written approval. Save the response.</p>${button("contacts", "Find help", "link", "help")}</section>
      </aside></div>`;
}

function priorOutcomes(b, list, state) {
  const group = Incident.segment(b.updates, state.history?.ledger);
  return html`      <section id="records-ledger-other" tabindex="-1">${section(b.deliveryReports ? "Item & charge outcomes" : "Outcome history")}${V.historicalValues(b, list)}${Incident.steps(group, "other", "ledger")}
        ${
          b.updates.length
            ? html`<ul class="rows">${group.entries.map(({ row: u }) => {
                const row = E.byId(b.entries, u.entryId) ?? E.byId(b.conditions, u.entryId);
                return html`<li class="piece"><div><small>${E.instant(u.occurredAt)} · ${E.ISSUE[u.state]}</small><p>${row.subjectId ? E.tag(E.byId(b.items, row.subjectId)) : E.priceText(row.amount)} · ${u.remedy || "No outcome note"}${u.amount ? ` · ${E.priceText(u.amount)}` : null}</p></div>${remove("updates", u.id, "outcome record")}</li>`;
              })}</ul>`
            : html`<p class="subtle">If you find a missing piece, change its delivery status. Past observations stay in the truck history.</p>`
        }
      </section>`;
}
function incidentCard(b, i, state) {
  return i.kind === "release"
    ? ReleaseView.card(b, i, state)
    : html`<li class="incident" tabindex="-1" id="issue-${i.id}">
        <small>${i.kind === "extra" ? `${Incident.chargeLabel(b, i.id)} · ` : null}${E.ISSUE[i.state]} · Recorded ${E.instant(i.source.occurredAt)}</small>
        <h3>${i.title}${i.line ? ` · ${i.line.item.label}` : null}</h3>
        <p>${i.line ? i.line.delivery.detail : i.source.reason}</p><small>${E.offerLabel(i.offer)}</small>
        ${i.update ? html`<p>${[i.update.remedy, i.update.amount ? E.priceText(i.update.amount) : null].filter(Boolean).join(" · ")}</p>` : null}
        ${V.detail(b, i)}
        ${i.line?.separateConflict ? html`${warning(Apart.conflict)}${button("separate", "Review pickup", "outline", null, i.line.item.id, "issues")}` : i.line && i.state === "open" ? html`<p class="caption">Review draft asks about this report. A written claim can cover several losses.</p>` : null}
        <div class="actions">${i.kind === "extra" ? WeightView.launch("en", i.id) : null}${i.line && !i.line.separateConflict && i.state === "open" ? ClaimView.launch("en", i.id) : null}${i.line?.separateConflict || i.state === "resolved" ? null : button("draft", i.line ? "Review draft" : "Request a breakdown", "outline", "file", i.id)}${button("issue", "Outcome & status", "link", "edit", i.id)}</div>
        </li>`;
}
function issueList(b, selected, state = {}) {
  const list = E.issues(b);
  const long = list.length > Incident.inline;
  const guidance = E.lossGuidance(b.profile);
  if (state.past)
    return html`${head("Past records", "Review earlier values and outcomes for items and extra charges.", [button("incidentAll", "All issues", "outline")])}${priorOutcomes(b, list, state)}`;
  if (selected) {
    const row = list.find((i) => i.id === selected);
    const back = button("incidentAll", "All issues", "outline");
    if (!row)
      return html`<div id="incident-work" tabindex="-1">
      ${head("This report is no longer available", "It may have been removed or replaced. Open all issues to choose another report.", [back])}
    </div>`;
    return html`<div id="incident-work" tabindex="-1">
      ${head("Issues & drafts", "You’re viewing one report. Review the record before sharing.", [back])}
      <div class="spread"><section><h2>${row.kind === "release" ? "Delivery problem" : row.line ? "Item report" : "Extra charge"}</h2>
        <ul class="rows">${incidentCard(b, row, state)}</ul></section>
        <aside><section><h2>Need help?</h2>
          <p>A complaint to a regulator is separate from a written claim to a carrier. Homer never files either.</p>
          ${row.kind === "release" ? null : button("contacts", "Call options", "link", "phone")}
          ${button("book", "Add a follow-up date", "link", "plus", "claim")}
          ${row.line && E.withMover(b) ? html`<p>${guidance.body}</p>${U.link(guidance.source, "Official guidance for claims")}` : null}
        </section>${U.regulator(b.profile, true)}</aside>
      </div></div>`;
  }
  return html`${head(
    "Issues & drafts",
    "Review the record before sharing. You control who gets a copy. Homer never files a claim.",
    [
      button("release", "Record a delivery problem", "solid", "plus"),
      button("entry", "Log a charge", "outline", "money", "extra_requested"),
      go("truck", "Check delivery"),
    ],
  )}
    <div class="spread"><div class="flow">
      <section>
        ${
          list.length
            ? html`<h2>${list.filter((i) => i.state !== "resolved").length} still open</h2>
        ${long ? html`<p class="caption">${list.length} reports in all. The open count includes submitted reports.</p>` : null}
        ${long ? Incident.directory(b, list, state) : html`<ul class="rows">${list.map((i) => incidentCard(b, i, state))}</ul>`}`
            : empty(
                "No recorded issues",
                "Delivery reports, extra charges, missing pieces and damage you mark at the truck appear here. Unchecked pieces stay unchecked until you confirm what happened.",
                go("truck", "Check the list"),
              )
        }
      </section>
      ${long ? (b.updates.length || b.worksheets?.losses?.length ? html`<section>${button("incidentPast", "Past item and charge records", "link", "file")}</section>` : null) : priorOutcomes(b, list, state)}</div><aside>
        <section><h2>Loss or damage?</h2>${ClaimView.launch()}${ClaimView.launch("es")}<p>Contact the carrier promptly. Save the original paperwork, photos, dated written claim and proof of submission. A complaint to a regulator is a separate step.</p>
          ${
            E.withMover(b)
              ? html`<h3>${guidance.title}</h3><p>${guidance.body}</p>
            ${U.link(guidance.source, "Official guidance for claims")}
            <p class="caption">Confirm coverage and exact dates for your shipment. Recording an issue here does not file a claim or extend a deadline.</p>`
              : html`<p>Check your rental, container or insurance agreement for the steps and deadlines that apply to your move.</p>`
          }
          ${button("book", "Add a follow-up date", "link", "plus", "claim")}
        </section>
        ${U.regulator(b.profile, true)}
      </aside></div>`;
}
function transport(b) {
  return html`${head("Equipment & help", "Compare loads, check rental details and keep booking changes together.", [button("rental", "Add booking", "solid", "plus"), button("drive", "Plan your trips", "outline", "time"), button("ways", "Compare ways to move"), go("costs", "Compare costs"), go("plan", "Back to plan")])}
    <div class="spread"><div class="flow">${D.bookings(b)}${C.comparison(b)}</div>
    <aside><section><h2>Check access</h2><p>Measure doors and turning space. Confirm your loading area, clearance and any trailer requirements.</p>
      ${E.isSeattle(b.profile, "from") || E.isSeattle(b.profile, "to") ? html`<div class="references">${link("curb", "Seattle parking")}${link("container", "Container permits")}</div>` : null}</section></aside></div>`;
}
export function view(
  b,
  tab,
  mode,
  dirty,
  p,
  chronological = false,
  list = pieceList(b, tab, mode),
  selectedIssue = null,
  reportState = {},
) {
  const pages = {
    plan: () => plan(b, chronological),
    movers,
    items,
    truck,
    money,
    transport,
    companies: N.page,
    costs: Y.page,
    issues: () => issueList(b, selectedIssue, reportState),
  };
  return html`${U.mast(b, ["transport", "costs"].includes(tab) ? "plan" : tab === "companies" ? "movers" : tab, dirty)}
    <main tabindex="-1" id="main" class="frame ${b ? "book" : "first"}">${b ? Urgent.entry(true) : null}${b?.shifts ? Clock.resume(b) : null}${b ? pages[tab](b, mode, list) : welcome(p)}</main>${U.footer(b)}`;
}

function paperPlan(b, data) {
  const today = E.dayLocal();
  const schedule = E.agenda(b, today);
  const line = (t) =>
    html`<div class="print-task"><strong>${t.ref ? "·" : t.done ? "☑" : "□"} ${Agenda.timing(t, today, E.when, true)}</strong> ${data?.notes ? t.title : (t.safeTitle ?? (t.booking ? E.BOOK[t.booking.kind] : t.title))}</div>`;
  if (!schedule.active)
    return html`${[...X.schedule(b), ...T.reminders(b)].map((t) => line({ ...t, ref: true, title: t.safeTitle }))}
      ${[...schedule.dated, ...schedule.done].map(line)}`;
  return html`${schedule.caption ? html`<h2>${schedule.caption}</h2>` : null}
   ${schedule.groups.map((g) => html`<h3>${Agenda.headings[g.key]}</h3>${g.rows.map(line)}`)}
   ${schedule.done.length ? html`<h3>Completed</h3>${schedule.done.map(line)}` : null}`;
}

const header = (title, b) =>
  html`<div class="print-head"><strong>${icon("brand")} Homer · Seattle</strong><span>${b?.demo ? "Fictional example · " : null}${E.dayName(E.dayLocal())}</span></div><h1>${title}</h1>`;
const lineSheet = () => html`<div class="write-lines"><hr><hr><hr></div>`;
export function paper(b, key, data = null) {
  if (key !== "blank" && !b) throw new Error("Open the move before printing its records.");
  if (key === "costs") return html`${header("Cost options", b)}${Y.paper(b)}`;
  if (key === "draft")
    return html`${header("Draft for review", b)}<p class="prose">${E.shareText(data)}</p>`;
  if (key === "blank")
    return html`${header("Moving day · pocket checklist", null)}
    ${
      data?.shortcut
        ? html`<div class="print-help"><p>Blank checklist. To print a move, choose Files → Print plan. Turn off browser headers and footers to hide the file path.</p>
      <p lang="es">Lista en blanco. Para imprimir tu mudanza, elige Archivos → Imprimir el plan. Desactiva el encabezado y el pie de página del navegador para ocultar la ruta del archivo.</p></div>`
        : null
    }
    <p>Pickup ____________________   Delivery ____________________   Reference ____________________</p>
    <h2>Before you load</h2>
    <p>□ Match the legal names, phone, permit or USDOT number and actual carrier independently. Ask about complaints and household goods authority.</p>
    <p>□ Keep the survey, written estimate, inventory, valuation choice, cancellation terms and signed agreement. Ask for explanations of blanks or changes.</p>
    <p>□ Check parking and elevator access at both ends. Ask Seattle DOT early about temporary zones. For unpaid Seattle curb spaces, plan to post signs and notices 72 hours ahead.</p>
    <p>□ Photograph the condition of each piece. Number the boxes. Keep keys, medicines, valuables and documents with you.</p>
    <h2>At the truck</h2>
    <p>□ Verify who arrived. Note the truck name and number, crew, arrival time and which pieces left. Photograph any changed paperwork.</p>
    <p>□ If the price changes, ask for a written breakdown of rates, quantities, work, authorization and credits. Keep your original.</p>
    <p>When / who / why _______________________   Extra requested $________   Paid $________</p>
    ${lineSheet()}<h2>At delivery</h2>
    <p>□ Check off every piece. Note missing or damaged pieces on the paperwork and keep a copy. Save photos, receipts and written messages.</p>
    <p>□ Request the carrier’s claim instructions and deadlines promptly. Keep proof of submission.</p>
    ${lineSheet()}
    <h2>Independent checks and help</h2>
    <p>Wholly within Washington · Washington UTC · 1-888-333-9882 · utc.wa.gov/hiring-mover</p>
    <p>Between US states · FMCSA · 1-888-368-7238 · fmcsa.dot.gov/protect-your-move</p>
    <p>Confirm which rules apply to the complete trip. Keep this sheet private.</p>`;
  if (key === "labels") return Handout.labels(b, data === "detail");
  if (key === "movers")
    return html`${header("Written offers", b)}${b.offers.map(
      (o) => html`<article><h2>${E.offerReference(b, o)}</h2>
    ${U.datalist([...E.termRows(o.terms).filter(([k]) => data?.notes || k !== "Other terms"), V.sizeKey(b, o), ...Q.comparableRows(S.review(b, o))])}<p>${S.method}</p><h3>Check before committing</h3>
    <ul>${E.offerReview(b, o).flags.map((f) => html`<li>${f}</li>`)}</ul></article>`,
    )}`;
  if (key === "money") {
    const requests = Incident.requestHistory(b);
    const receipts = E.receipts(b);
    const selected = E.chosen(b);
    return html`${header("Move ledger", b)}
    <p>Reference · ${selected ? E.offerReference(b, selected) : "No selected offer"}</p>
    ${selected ? html`<p>Net paid on these terms · ${receipts.included ? E.dollars(receipts.linkedCents) : "No linked payments or refunds"}</p>` : null}
    ${receipts.warning ? warning(receipts.warning) : null}
    <p>Extra requests and payments are separate. Keep receipts.</p>
    ${
      requests.followUp
        ? html`<p>${fileText("requestCaution")} ${fileText("requestNumbers")}</p>
    ${data?.requestStatus ? html`<p>Statuses as recorded by the household.</p>` : html`<p>Request status omitted.</p>`}`
        : null
    }
    ${b.entries.map((n) => {
      const row = requests.rows.get(n.id);
      const title = row && (data?.requestStatus ? Incident.requestLabel(row) : row.label);
      return html`<article><h3>${title ? html`${title} · ` : null}${E.CASH[n.kind]} · ${E.priceText(n.amount)}</h3>
       ${data?.notes ? html`<p>${n.reason}</p>` : null}
       <p>${E.instant(n.occurredAt)} · ${E.offerReference(b, E.byId(b.offers, n.offerId))}</p>
       ${receipts.labels.has(n.id) ? html`<p>${receipts.labels.get(n.id)}</p>` : null}</article>`;
    })}`;
  }
  if (key === "truck")
    return html`${header("At the truck", b)}<p>Check the crew, registration, inventory and signed terms before loading. Keep a separate record of charges and receipts.</p>
     <table><thead><tr><th>Piece</th><th>Pickup</th><th>Delivery</th><th>Condition / photo ref.</th></tr></thead>
       <tbody>${E.cargo(b).lines.map((l) => html`<tr><td>${E.tag(l.item)}${l.quantity > 1 ? ` × ${l.quantity}` : null}${data?.names ? ` · ${l.item.room}` : null}<br>${data?.stickers ? html`${X.stickers(b, l.item.id).join(", ")}<br>` : null}${data?.names ? l.item.label : null}</td><td>${l.restored ? "Pickup unconfirmed" : (E.observation(l.pickup) ?? "□")}</td><td>${l.separateConflict ? html`Review pickup · ${E.observation(l.delivery)}` : l.withheld ? "Off the load" : (E.observation(l.delivery) ?? "□")}</td><td>${data?.notes ? [l.pickup?.detail, l.delivery?.detail].filter(Boolean).join(" · ") : null}</td></tr>`)}</tbody></table>
       <h2>Notes</h2>${!data?.notes ? null : b.journal.map((n) => html`<p>${E.instant(n.occurredAt)} · ${n.detail}</p>`)}${lineSheet()}`;
  if (key !== "plan") throw new Error("Choose a current print option.");
  const r = E.route(b.profile);
  return html`${header("Move plan", b)}<p>${E.trip(b.profile)} · ${E.METHOD[b.profile.method]}</p>
      ${U.datalist(tripDates(b))}
      ${E.conflicts(b, !!data?.notes).map(warning)}
      <p>Check deadlines and times directly. Start past suggestions now if still relevant. Dates with a dot are reminders from your other records.</p>
      ${paperPlan(b, data)}
      ${
        E.withMover(b)
          ? html`<h2>${r.title}</h2><p>${r.help}</p>
      ${r.phone ? html`<p>${E.SOURCE[r.source]} · ${r.phone} · ${E.LINKS[r.search]}</p>` : null}`
          : null
      }`;
}
