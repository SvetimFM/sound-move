import * as E from "./engine.mjs";
import * as O from "./methods.mjs";
import * as X from "./planning.mjs";
import * as Z from "./prices.mjs";
import * as W from "./rates.mjs";
import * as S from "./scope.mjs";
import * as U from "./ui.mjs";

const { html, select, money, check, pair, warning, group } = U;
const COPY = {
  prices: [
    "Lowest reviewed range",
    "Its entire range sits below every other possible method on your figures. Confirm the dates, work and terms before booking.",
  ],
  only: [
    "One method fits your answers",
    "Ask for a surveyed, written estimate. Check the actual carrier, crew and payee before handing anything over.",
  ],
  missing: [
    "Get the missing figures",
    "Check the open questions. Use Compare costs for prices covering the same belongings, dates and services.",
  ],
  overlap: [
    "There’s no clear price gap",
    "The lowest ranges overlap or meet. Compare how much work and scheduling you’ll take on.",
  ],
  effort: [
    "Ask about a crew first",
    "Get a written price covering transport, helpers and the packing you want. Verify the company independently.",
  ],
  control: [
    "Check your own vehicle first",
    "You have a driver and vehicle. Check trips, helpers and access hours for both days.",
  ],
  timing: [
    "Start with the dates",
    "Confirm appointments, access hours and a backup if the day changes.",
  ],
  timingOpen: [
    "Settle the dates first",
    "Specific pickup and delivery days are still open or conflicting. Check the dates in Plan before choosing based on cost.",
  ],
  budget: [
    "Revisit the spending limit",
    "Every method that fits starts above your limit on the reviewed figures. Ask for other prices or change the work.",
  ],
  checkLimit: [
    "Check the cost of this tradeoff",
    "Your preference points to a method that can exceed your spending limit. Check the work covered and compare other choices.",
  ],
  checkTerms: [
    "Check the open concerns first",
    "Resolve the questions below before relying on a price.",
  ],
  invalidBudget: [
    "Check the amount",
    "Enter dollars with up to two decimal places or leave the limit blank.",
  ],
  changed: [
    "Recheck prices for this plan",
    "Packing, loading and dates may affect each price. Save the plan and recheck the work covered on each worksheet.",
  ],
  unresolved: [
    "Resolve the open versions",
    "Choose the correct cost worksheet before comparing prices.",
  ],
};
const WORK = {
  professional: "A crew drives and handles the load. You check the company, terms and handoffs.",
  container:
    "The provider transports the container. You arrange placement, loading and collection at both ends.",
  rental: "You collect, drive and return the truck. You arrange the people to load and unload.",
  self_move: "You arrange the vehicle, packing, loading, trips and return of any borrowed gear.",
};
const LIMITS = {
  within: "Within your limit on the reviewed figures.",
  crosses: "Some of these prices exceed your limit.",
  above: "All reviewed prices start above your limit.",
};
const OPTIONS = { "": "Unsure", yes: "Yes", no: "No" };

function read(fd) {
  const a = O.blank();
  a.priority = Z.read(fd, "priority");
  a.packing = Z.read(fd, "packing");
  for (const key of O.ANSWERS) {
    const value = Z.read(fd, key);
    if (!Object.hasOwn(OPTIONS, value)) throw new Error("Review the answers above.");
    a[key] = value === "" ? null : value === "yes";
  }
  a.budget = E.readUSD(Z.read(fd, "budget"));
  return a;
}

// Cost and authority reviews can be substantial. Compute once per open
// dialog. No entered constraint changes the original worksheets in preview.
function facts(b, now) {
  const prices = Z.costs(b).map((r) => {
    const v = Z.review(b, r, now);
    return {
      method: v.s.method,
      name: v.s.title,
      low: v.comparable?.[0],
      high: v.comparable?.[1],
      gap: v.updates[0] ?? v.gaps[0],
    };
  });
  const warnings = E.conflicts(b);
  if (b.selected) {
    const handoff = E.handoff(b, E.chosen(b), now);
    const first = handoff.concerns[0] ?? handoff.gaps[0];
    if (first) warnings.push(first);
  }
  if (E.issues(b).some((r) => r.kind === "extra" && r.state !== "resolved"))
    warnings.push("An extra request is still open. Review it separately in Money.");
  const access = S.needs(b);
  const limited = access && [access.origin, access.destination].some((v) => v.truck === "limited");
  const without = { ...b, selected: null };
  const terms = E.chosen(b)?.terms;
  const losesWindow = Boolean(terms?.pickup || terms?.delivery);
  return {
    prices,
    warnings,
    limited,
    losesWindow,
    daysOpen: E.daysOpen(b),
    daysWithout: E.daysOpen(without),
    after: E.dates(without),
  };
}

function row(r, a) {
  const mover = r.method === "professional";
  const extra = [];
  if (a.hiredLoading === true)
    extra.push(
      mover
        ? "Include loading and unloading in writing."
        : "Price loading and unloading help separately.",
    );
  if (a.hiredLoading === null && !mover) extra.push("Decide who will load and unload.");
  return html`<article class="way">
    <h3>${E.METHOD[r.method]}</h3>
    ${r.blocked.map(warning)}
    <p>${WORK[r.method]}</p>
    ${r.open.map((note) => html`<p><strong>${note}</strong></p>`)}
    <p>${[Z.tradeoffs[r.method], ...extra].join(" ")}</p>
    <p class="price"><strong>${r.range ? W.display(r.range) : r.lines.length ? "Review incomplete" : "No worksheet yet"}</strong></p>
    ${LIMITS[r.limit] ? html`<p>${LIMITS[r.limit]}</p>` : null}
    ${r.lines.map((line) => html`<p class="caption">${line.name} · ${line.gap ?? W.display([line.low, line.high])}</p>`)}
  </article>`;
}

function comparison(b, info, a, method) {
  const drops = Boolean(b.selected && method !== "professional");
  const changed =
    (drops && info.losesWindow) || O.scope(a).some((v, i) => v !== O.scope(b.choices)[i]);
  const daysOpen = drops ? info.daysWithout : info.daysOpen;
  const answer = O.compare(a, info.prices, {
    changed,
    daysOpen,
    warning: info.warnings.length > 0,
  });
  const [heading, explain] = COPY[answer.reason];
  const reminders = [];
  if (info.limited)
    reminders.push("Truck access is limited. Check clearance and the last stretch at both homes.");
  if (a.packing === "mover")
    reminders.push("Include full packing, materials and a confirmed packing day.");
  if (a.packing === "shared") reminders.push("List what you pack and what a paid crew packs.");
  if ((a.firmDays === true || a.priority === "timing") && answer.reason !== "timingOpen")
    reminders.push(
      daysOpen
        ? "Resolve the dates before relying on a price."
        : "Confirm both days and building access with everyone involved.",
    );
  const selected = answer.rows.find((r) => r.method === method);
  const head = answer.reason === "prices" ? `${heading} · ${E.METHOD[answer.focus]}` : heading;
  return {
    drops,
    status: html`<strong>${head}</strong> ${explain}`,
    rows: html`${info.warnings.map(warning)}
    ${reminders.map((note) => html`<p>${note}</p>`)}
    ${answer.rows.map((r) => row(r, a))}`,
    consequence: html`${selected?.blocked.length ? warning("This choice conflicts with your answers. Check them or choose a different method.") : null}
    ${drops ? warning(`This clears the selected offer and its date windows. Pickup · ${E.dayName(info.after.pickup)}. Delivery · ${E.dayName(info.after.delivery)}.`) : null}`,
  };
}

export function form(b) {
  const a = b.choices ?? O.blank();
  const method = b.profile.method;
  const info = facts(b, new Date());
  const first = comparison(b, info, a, method);
  const ask = (name, label) =>
    select(name, label, a[name] === null ? "" : a[name] ? "yes" : "no", OPTIONS);
  return {
    title: "Ways to move",
    label: "Save plan",
    body: html`<p>Compare four ways to move with your own figures. An open answer stays open. You can change the plan later.</p>
    ${pair(select("priority", "What matters most?", a.priority, O.PRIORITY), select("packing", "Who packs?", a.packing, O.PACKING))}
    ${pair(ask("canDrive", "Can you or a helper drive?"), ask("vehicle", "Have a suitable vehicle?"))}
    ${ask("placement", "Can you place a container at both homes?")}
    ${pair(ask("hiredLoading", "Need paid loading help?"), ask("firmDays", "Need specific days?"))}
    ${money("budget", "Spending limit in USD (optional)", a.budget)}
    <p class="caption">Zero means no spending. A saved copy includes this amount. Printouts and calendar reminders omit it.</p>
    <div class="ways-result" id="ways-status" role="status" aria-atomic="true">${first.status}</div>
    <div id="ways-rows">${first.rows}</div>
    ${group(
      "Your plan",
      html`
      ${select("method", "How you’ll move", method, E.METHOD)}
      <div id="ways-change">${first.consequence}</div>
      <div id="ways-release" hidden>${check("release", "Clear my mover selection and keep the offer and payments on file.", false)}</div>
      <p>Saving updates the checklist. Your offers, payments and reservations stay on file. Nothing is booked, sent or canceled.</p>
      ${b.bookings.length || b.worksheets?.reservations.length ? warning("Check your existing appointments and any cancellation deadlines separately.") : null}
    `,
    )}
    `,
    ways(fd) {
      return comparison(b, info, read(fd), Z.read(fd, "method"));
    },
    apply(n, fd) {
      const method = Z.read(fd, "method");
      if (!O.METHODS.includes(method)) throw new Error("Choose how to move.");
      const current = read(fd);
      if (O.practical(method, current).blocked.length)
        throw new Error(
          "This method conflicts with your answers. Check the limits or choose another method.",
        );
      if (n.selected && method !== "professional" && !fd.has("release"))
        throw new Error("Confirm clearing your mover selection, or keep Hire movers.");
      X.use(n);
      n.choices = current;
      E.changeProfile(n, { ...n.profile, method });
      return {
        page: "plan",
        message: "Plan and checklist updated. Nothing was booked or canceled.",
      };
    },
  };
}
