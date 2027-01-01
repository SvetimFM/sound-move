import * as E from "./engine.mjs";
import * as M from "./measure.mjs";
import * as R from "./records.mjs";
import * as T from "./transport.mjs";
import * as U from "./ui.mjs";

const { html, button, go, input, select, money, date, group, pair, datalist, warning } = U;
const hint = (text) => html`<p class="caption">${text}</p>`;
const read = (fd, key) => String(fd.get(key) ?? "").trim();
function window(fd, prefix) {
  const w = E.windowOf(read(fd, `${prefix}First`), read(fd, `${prefix}Last`));
  if (w && w.earliestOn === w.latestOn) w.flexibility = "exact";
  return w;
}
const span = (w) => (w ? E.when(w.earliestOn, w.latestOn) : "Not stated");

export function rental(b, id) {
  const old = id ? T.current(b).find((r) => r.id === id) : null;
  if (id && !old) throw new Error("That booking has changed. Review its latest version.");
  const t = old?.terms;
  const kind = t?.kind ?? (b.profile.method === "container" ? "container" : "truck");
  const [start, end] = T.serviceNames[kind];
  return {
    title: old ? "Record a booking change" : "Record equipment or help",
    label: "Review booking",
    saveLabel: old ? "Keep new version" : "Add booking",
    reviewTerms: "booking",
    body: html`<p>${old ? "Check every field against the new confirmation. The earlier version stays in history." : "Use the confirmation from the provider. Record each service once. Saving here doesn’t place an order."}</p>
    ${input("vendor", "Company", t?.vendor, { required: true })}
    ${select("kind", "Service", kind, R.RENTAL)}
    ${input("equipment", "Size or package", t?.equipment, { max: 120, placeholder: "15 ft truck or two-person crew" })}
    ${pair(input("fromCity", "Start city", t?.fromCity, { max: 80 }), input("toCity", "End city", t?.toCity, { max: 80 }))}
    ${group(html`<span id="start-label">${start}</span>`, pair(date("startFirst", "First day", t?.startWindow?.earliestOn), date("startLast", "Last possible day", U.separateEnd(t?.startWindow))))}
    ${group(html`<span id="end-label">${end}</span>`, pair(date("endFirst", "First day", t?.endWindow?.earliestOn), date("endLast", "Last possible day", U.separateEnd(t?.endWindow))))}
    ${hint("For a single day, set just the first day. Booking dates stay separate from your planned move dates.")}
    ${pair(input("workers", "Workers", t?.workers, { mode: "numeric", max: 3 }), input("hours", "Booked hours", t?.hours, { mode: "decimal", max: 6 }))}
    ${money("total", "Confirmed total", t?.total)}
    ${input("coverage", "Protection named in the terms", t?.coverage, { max: 350, type: "area", hint: "Leave out policy numbers, reservation codes, credentials, addresses and payment details." })}
    ${hint("Leave unknowns blank. Keep the original confirmation, receipt and cancellation terms separately.")}`,
    apply(n, fd) {
      const terms = {
        vendor: read(fd, "vendor"),
        kind: read(fd, "kind"),
        startWindow: window(fd, "start"),
        endWindow: window(fd, "end"),
        workers: R.readNumber(read(fd, "workers"), "Workers", 100, true, 1),
        hours: M.parse(read(fd, "hours"), "hours", 500),
        total: E.readUSD(read(fd, "total")),
      };
      for (const key of ["equipment", "fromCity", "toCity", "coverage"])
        terms[key] = read(fd, key) || null;
      const row = E.make({ supersedesId: old?.id ?? null, terms });
      R.use(n).reservations.push(row);
      return {
        page: "transport",
        anchor: `rental-${row.id}`,
        message: old
          ? "Booking revised. Previous details kept."
          : "Booking recorded. Your move dates are unchanged.",
      };
    },
  };
}
export const bookingFields = (t) => [
  ["Company", t.vendor],
  ["Service", R.RENTAL[t.kind]],
  ["Equipment", t.equipment ?? "Not stated"],
  ["From", t.fromCity ?? "Not stated"],
  ["To", t.toCity ?? "Not stated"],
  [T.serviceNames[t.kind][0], span(t.startWindow)],
  [T.serviceNames[t.kind][1], span(t.endWindow)],
  ["Workers", t.workers ?? "Not stated"],
  ["Hours", t.hours ?? "Not stated"],
  ["Protection", t.coverage ?? "Not stated"],
  ["Total", E.priceText(t.total)],
];
export function differences(before, after) {
  const prior = bookingFields(before);
  return bookingFields(after).flatMap(([key, value], i) =>
    prior[i][1] === value ? [] : [{ key, old: prior[i][1], value }],
  );
}
function row(b, r) {
  const t = r.terms;
  const previous = T.earlier(b, r.id);
  const changes = previous.length ? differences(previous[0].terms, t) : [];
  const conflicts = T.issues(t, {
    ...E.dates(b),
    delivery: b.profile.deliveryOn || E.chosen(b)?.terms.delivery?.latestOn || null,
  });
  return html`<article id="rental-${r.id}" tabindex="-1" class="rental">
   <div class="line"><strong>${t.vendor} · ${R.RENTAL[t.kind]}</strong><strong>${E.priceText(t.total)}</strong></div>
   <p class="subtle">${t.equipment ? `${t.equipment} · ` : null}${span(t.startWindow)}${t.endWindow ? ` → ${span(t.endWindow)}` : null}</p>
   ${conflicts.map(warning)}
   ${changes.length ? html`<div class="changes"><h4>What changed</h4><ul>${changes.map((c) => html`<li>${c.key} · ${c.old} → ${c.value}</li>`)}</ul></div>` : null}
   <details><summary>Booking & questions</summary>
     ${datalist(bookingFields(t))}
     <p class="caption">Recorded ${E.instant(r.occurredAt)}</p>
     <h4>Ask the provider</h4>
     <ul>${T.questions(t).map((q) => html`<li>${q}</li>`)}</ul>
     ${
       previous.length
         ? html`<h4>Earlier confirmations</h4>
       ${previous.map(
         (
           p,
         ) => html`<details><summary>${p.terms.vendor} · ${E.instant(p.occurredAt)}</summary>${datalist(bookingFields(p.terms))}
        ${button("eraseRental", "Remove earlier version", "link", "bin", p.id)}</details>`,
       )}
        ${button("eraseRental", "Remove booking and all versions", "link", "bin", r.id, "all")}`
         : null
     }</details>
    <div class="actions">${button("rental", "Record change", "link", "edit", r.id)}
      ${U.iconBtn("eraseRental", `Remove current booking for ${t.vendor}`, "bin", r.id)}</div>
   </article>`;
}
export function bookings(b) {
  const latest = T.current(b);
  const totals = T.totals(b);
  return html`<section class="rentals"><h2>Rentals & labor</h2>
   ${
     latest.length
       ? html`<p>Current priced bookings · <strong>${E.dollars(totals.known)}</strong></p>
     ${totals.missing ? hint(`Missing totals · ${totals.missing}. Ask about additional fees before relying on this sum.`) : null}
     ${hint("Booking prices stay separate from mover quotes and actual payments. Check for overlap. Earlier versions are excluded.")}
     ${latest.map((r) => row(b, r))}`
       : hint(
           "Keep confirmed dates, costs and changes for your truck, container, helpers or storage.",
         )
   }
   <div class="actions">${button("rental", "Add booking", "outline", "plus")}${button("profile", "Check move dates", "link", "plan")}</div></section>`;
}
export function eraseRental(b, id, additional) {
  const item = T.all(b).find((r) => r.id === id);
  const latest = T.current(b).some((r) => r.id === id);
  const whole = additional === "all";
  return {
    title: whole ? "Remove all versions?" : "Remove this version?",
    label: whole ? "Remove all versions" : "Remove version",
    danger: true,
    body: html`<p>${item.terms.vendor} · ${span(item.terms.startWindow)} · ${E.priceText(item.terms.total)}</p>
      ${warning(whole ? "This removes this booking and its complete history." : latest && item.supersedesId ? "The prior version becomes active again." : "The details of this version will be erased from this move.")}
      <p>Downloads and calendars you’ve already made stay unchanged.</p>`,
    apply(n) {
      T.erase(n, id, whole);
      return { page: "transport", message: "Booking records updated." };
    },
  };
}
export function schedule(b) {
  const bookings = T.current(b);
  const history = [...T.previous(b)].reverse();
  const revised = new Set(b.bookings.map((x) => x.supersedesId));
  const other = b.bookings.filter((x) => revised.has(x.id));
  return html`
   ${
     bookings.length
       ? html`<h3>Equipment & help</h3>${bookings.map((r) => html`<div class="reserve"><strong>${r.terms.vendor} · ${R.RENTAL[r.terms.kind]}</strong><small>${span(r.terms.startWindow)}${r.terms.endWindow ? ` → ${span(r.terms.endWindow)}` : null}</small></div>`)}
   ${go("transport", "Manage bookings")}`
       : null
   }
   ${
     history.length || other.length
       ? html`<details><summary>Earlier dates (${history.length + other.length})</summary>
      ${history.map((r) => html`<div class="reserve"><strong>${E.STAGES[r.kind]} · ${E.dayName(r.previousOn)}</strong><small>Changed ${E.instant(r.occurredAt)}</small></div>`)}
      ${[...other].reverse().map((x) => html`<div class="reserve"><strong>${x.label}</strong><small>${E.when(x.startOn, x.endOn)}</small></div>`)}
      ${history.length ? button("eraseDates", "Remove earlier move dates", "link", "bin") : null}</details>`
       : null
   }`;
}
export function eraseDates() {
  return {
    title: "Remove earlier move dates?",
    label: "Remove history",
    danger: true,
    body: html`<p>This clears superseded pickup and delivery dates. Current plans, reminders, completed tasks and past bookings stay in place.</p>
 ${warning("Older downloads will not change.")}`,
    apply(n) {
      R.use(n).earlierDates = [];
      return { message: "Earlier pickup and delivery dates removed." };
    },
  };
}

const ends = ["pickup", "delivery"];
const then = (day) =>
  new Intl.DateTimeFormat("en-US", { weekday: "long", timeZone: "UTC" }).format(
    new Date(`${day}T12:00:00Z`),
  );
export function currentDays(b) {
  const window = (kind) => {
    const day = b.profile[`${kind}On`],
      offered = E.chosen(b)?.terms[kind];
    if (day) return `${then(day)} · ${E.dayName(day)}`;
    return offered
      ? `Offer · ${span(offered)}. Reminders start ${E.dayName(offered.earliestOn)}.`
      : "Open";
  };
  return html`<h3>Your current timeline</h3>${datalist(ends.map((k) => [E.STAGES[k], window(k)]))}`;
}

export function proposalInput(focused = false) {
  const body = html`
    <label class="field"><span>Paste just the lines about dates</span>
       <textarea name="proposedDates" id="f-proposedDates" maxlength="2048" rows="3" spellcheck="false" autocorrect="off"
        autocapitalize="none" aria-describedby="proposal-hint" placeholder="Shift pickup from Tuesday to Wednesday&#10;Delivery: 2028-03-03"></textarea>
       <small id="proposal-hint">One change per line in English or Spanish. Check the date and year with the sender. Leave out addresses, access codes and private notes. Only the dates you choose can enter your plan.</small></label>
    <div id="date-suggestions" role="status"></div>`;
  return focused
    ? body
    : html`<details class="reading"><summary>Read a proposed change</summary>${body}</details>`;
}

const conflictGroup = (title, items, summary = false) => {
  if (!items.length) return null;
  const first = summary ? items.slice(0, 2) : items;
  const all = html`<ul>${first.map((message) => html`<li>${message}</li>`)}</ul>`;
  return html`<div class="date-warnings"><strong>${title}</strong>${all}
    ${
      items.length > first.length
        ? html`<details><summary>Show ${items.length - first.length} more</summary>
      <ul>${items.slice(first.length).map((m) => html`<li>${m}</li>`)}</ul></details>`
        : null
    }</div>`;
};

export function weekQuestion(requests) {
  const questions = requests.filter((x) => x.requested);
  if (!questions.length) return "";
  const lines = ["Hello, could you clarify the proposed schedule?"];
  for (const { kind, requested } of questions)
    lines.push(
      `Which ${requested} did you mean for ${kind}? Please include the full date, year and arrival window.`,
    );
  lines.push("Please leave the current booking unchanged until I confirm in writing.");
  return lines.join("\n\n");
}

function dateOption(b, request, day, profile, used) {
  const impact = E.choiceImpact(b, request, day, profile);
  const active = used[request.kind]?.day === day;
  const label = request.requested ? `${request.requested} · ${E.dayName(day)}` : E.dayName(day);
  const direction = day < request.current ? "Earlier" : "Later";
  const buttonText = active ? "In this review" : `Use ${request.kind} · ${E.dayName(day)}`;
  return html`<div class="day-option">
    <strong>${label}</strong>
    ${request.requested ? hint(`${direction} than ${E.dayName(request.current)}`) : null}
    ${conflictGroup("New conflicts", impact.added, true)}
    ${impact.continuing.length ? html`<details><summary>Still to check (${impact.continuing.length})</summary>${impact.continuing.map((m) => html`<p>${m}</p>`)}</details>` : null}
    ${!impact.messages.length ? hint("No conflicts found in the dates on file. Check the time with each provider.") : null}
    ${
      active
        ? html`<span class="date-used"><strong>${buttonText}</strong> ${button("undoDay", "Undo", "link", null, request.kind)}</span>`
        : button("suggestDate", buttonText, "outline small", null, request.kind, day)
    }
  </div>`;
}
export function suggested(b, raw, profile = b.profile, used = {}) {
  if (!raw.trim()) return null;
  try {
    const requests = E.dateRequest(b, raw),
      ask = weekQuestion(requests);
    return html`<p class="caption">Your move stays unchanged until you update the plan. Each option uses the other date shown in this form.</p>
    ${requests.map(
      (r) => html`<div class="day-request">
      <h3>${E.STAGES[r.kind]} · ${r.requested ? `Which ${r.requested}?` : `Line ${r.line}`}</h3>
      ${r.requested ? hint(`Line ${r.line} gives a weekday only. Ask for the exact date before choosing.`) : null}
      ${r.inferred ? warning("A year came from your current plan. Confirm both dates and the year.") : null}
      ${r.choices.map((choice) => dateOption(b, r, choice, profile, used))}
    </div>`,
    )}
    ${
      ask
        ? html`<details><summary>Ask which date they meant</summary>
       ${input("weekQuestion", "Draft question", ask, { type: "area", max: 1800 })}
       ${hint("Editing the dates resets this draft. Nothing is sent.")}
       ${button("copyWeek", "Copy question", "link", "copy")}</details>`
        : null
    }`;
  } catch (error) {
    return warning(error.message);
  }
}

export function reviewDates(b, next, used = {}) {
  try {
    const preview = E.previewProfile(b, next);
    const clearing = preview.changes.some((c) => c.from && !c.to);
    const effective = ends.some((k) => !next[`${k}On`] && preview.after[k]);
    const body = html`${
      preview.changes.length
        ? html`<h3>Review before updating</h3>
      ${datalist(preview.changes.map((c) => [E.STAGES[c.kind], `${E.dayName(c.from)} → ${E.dayName(c.to)}`]))}
      ${preview.changes.map(({ kind, to }) => {
        const v = used[kind];
        if (!v) return to ? hint(`${E.STAGES[kind]} · Entered by hand.`) : null;
        return hint(
          `${E.STAGES[kind]} · Line ${v.line} · ${v.requested ? "You chose the week." : v.inferred ? "Year inferred from the plan." : "Date from your message."}`,
        );
      })}
      ${effective ? hint(`Reminders use the first day of any offer window · Pickup ${E.dayName(preview.after.pickup)} · Delivery ${E.dayName(preview.after.delivery)}.`) : null}`
        : null
    }
      ${conflictGroup("New conflicts to check", preview.added)}
      ${conflictGroup("Still to check", preview.continuing)}
      ${
        preview.reply
          ? html`<details><summary>Reply without accepting</summary>
       ${input("reply", "Draft reply", preview.reply, { type: "area", max: 3000 })}
       ${hint("Copy before changing the dates again. Close without saving to leave the plan unchanged. Nothing is sent.")}
       ${button("copyReply", "Copy reply", "link", "copy")}</details>`
          : null
      }`;
    return { body, clearing, changed: preview.changes.length > 0 };
  } catch (error) {
    return { body: warning(error.message), clearing: false, changed: false };
  }
}

// Keep only day references for the choices made in this editor. A new
// selection restores the manual day that each of those choices replaced.
function daysSnapshot(b) {
  return JSON.stringify([
    b.stage,
    b.profile,
    b.selected,
    E.chosen(b)?.terms.pickup,
    E.chosen(b)?.terms.delivery,
    b.bookings.map((x) => [x.id, x.kind, x.startOn, x.endOn, x.label, x.supersedesId]),
    T.current(b).map((r) => [
      r.id,
      r.terms.kind,
      r.terms.vendor,
      r.terms.startWindow,
      r.terms.endWindow,
    ]),
  ]);
}
export class DateReview {
  constructor(b, focused = false) {
    this.focused = focused;
    this.start = daysSnapshot(b);
    this.used = {};
    this.approval = null;
  }
  get needsReview() {
    return this.focused || Object.keys(this.used).length > 0;
  }
  choose(b, raw, profile, kind, day) {
    this.checkStart(b);
    if (!ends.includes(kind)) throw new Error("Check the dates again.");
    const request = E.dateRequest(b, raw).find((q) => q.kind === kind);
    if (!request?.choices.includes(day)) throw new Error("Compare the new dates first.");
    const old = this.used[kind];
    const before = profile[`${kind}On`];
    this.used[kind] = {
      kind,
      day,
      line: request.line,
      requested: request.requested,
      inferred: request.inferred,
      original: old && before === old.day ? old.original : before,
    };
    this.approval = null;
    return day;
  }
  undo(kind, present) {
    const item = this.used[kind];
    if (!ends.includes(kind) || !item) return present;
    delete this.used[kind];
    this.approval = null;
    return item.day === present ? item.original : present;
  }
  change(field, profile) {
    this.approval = null;
    if (ends.includes(field)) delete this.used[field];
    const restore = {};
    if (field === "proposedDates" || field === "method") {
      for (const kind of Object.keys(this.used)) {
        const present = profile[`${kind}On`];
        const old = this.undo(kind, present);
        if (old !== present) restore[kind] = old;
      }
    }
    return restore;
  }
  checkStart(b) {
    if (this.start !== daysSnapshot(b))
      throw new Error("The schedule changed. Reopen the plan and compare dates again.");
  }
  token(next) {
    return JSON.stringify([next.method, next.pickupOn, next.deliveryOn, this.used]);
  }
  approve(b, next, on) {
    this.approval = null;
    if (!on) return;
    this.checkStart(b);
    if (!E.previewProfile(b, next).changes.length) throw new Error("Choose a new day to review.");
    this.approval = this.token(next);
  }
  validate(b, next, fd) {
    this.checkStart(b);
    if (!this.needsReview) return;
    if (!fd.has("acceptDates") || this.approval !== this.token(next))
      throw new Error("Review the date changes and check the box before updating your timeline.");
    const picked = Object.values(this.used);
    if (!picked.length) return;
    const requests = E.dateRequest(b, String(fd.get("proposedDates") ?? ""));
    for (const item of picked) {
      const request = requests.find((c) => c.kind === item.kind);
      if (
        next[`${item.kind}On`] !== item.day ||
        !request?.choices.includes(item.day) ||
        request.line !== item.line ||
        request.requested !== item.requested ||
        request.inferred !== item.inferred
      )
        throw new Error("The message changed. Check the current dates before saving.");
    }
  }
}
