import * as E from "./engine.mjs";
import * as U from "./ui.mjs";

const { html } = U;

function label(review, includeEarlier) {
  const total = review.count(includeEarlier);
  const { undated, earlier } = review.plan;
  const saved = total === 1 ? "1 reminder" : `${total} reminders`;
  const left = includeEarlier ? 0 : earlier.length;
  return `${saved} in this file · ${left} earlier and ${undated} undated left out.`;
}
function group(heading, rows) {
  if (!rows.length) return null;
  return html`<section class="calendar-preview"><h3>${heading}</h3>
    <ul class="rows" role="list">${rows.map(
      (row) => html`<li><strong>${row.title}</strong><br>
      <span class="date">${E.when(row.day, row.last)}</span></li>`,
    )}</ul></section>`;
}

function entries(review, includeEarlier) {
  const { upcoming, earlier } = review.plan;
  if (!review.count(includeEarlier)) {
    return earlier.length
      ? html`<p>No upcoming dates. Include earlier dates to review those reminders.</p>`
      : html`<p>No unfinished checks with dates. Add a date or reopen a check in Plan.</p>`;
  }
  return html`${group("Today and ahead", upcoming)}${includeEarlier ? group("Earlier dates", earlier) : null}`;
}

export function panel(book, today = E.dayLocal()) {
  const review = new E.CalendarReview(book, today);
  const { earlier, conflicts } = review.plan;
  const any = review.count(true) > 0;
  const calendar = { review, includeEarlier: false };
  return {
    title: "Export calendar",
    label: any ? "Download calendar" : null,
    calendar,
    submitDisabled: !review.count(),
    body: html`<p id="calendar-count" role="status">${label(review, false)}</p>
       ${earlier.length ? U.check("earlier", `Include earlier dates (${earlier.length})`, false) : null}
       ${conflicts ? U.warning("Some dates conflict. Check your arrangements in Plan before importing.") : null}
       ${
         any
           ? html`<p class="caption">All-day reminders use generic titles. A range shows all possible days. Confirm the time directly.</p>
       <p class="caption">A shared calendar may show these dates to others. Later edits in Homer won’t update your calendar. Importing again can create duplicates.</p>`
           : null
       }
       <div id="calendar-rows">${entries(review, false)}</div>`,
  };
}

export function choose(dialog, calendar, field) {
  if (field.name !== "earlier" || !calendar.review.plan.earlier.length) return;
  const on = field.checked;
  calendar.includeEarlier = on;
  dialog.querySelector("#calendar-count").textContent = label(calendar.review, on);
  U.mount(dialog.querySelector("#calendar-rows"), entries(calendar.review, on));
  dialog.querySelector('button[type="submit"]').disabled = !calendar.review.count(on);
}

export function file(book, calendar, fields, now = new Date()) {
  if (fields.has("earlier") !== calendar.includeEarlier)
    throw new Error("Check the earlier dates again before exporting.");
  return calendar.review.export(book, calendar.includeEarlier, now);
}
