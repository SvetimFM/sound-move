import * as D from "./bookings.mjs";
import * as E from "./engine.mjs";
import * as Loss from "./loss.mjs";
import * as Paperwork from "./paperwork.mjs";
import * as V from "./proof.mjs";
import * as Reading from "./reading.mjs";
import * as T from "./transport.mjs";
import * as U from "./ui.mjs";

const { html, button, check, warning, datalist } = U;
const hint = (text) => html`<p class="caption">${text}</p>`;
export function label(b, offer) {
  return E.offerReference(b, offer);
}

export function paste(b, id) {
  if (id && !E.byId(b.offers, id)) throw new Error("Reopen the earlier offer first.");
  const options = { "": "None · new quote" };
  for (const offer of b.offers) options[offer.id] = label(b, offer);
  return {
    title: "Check the fine print",
    label: "Read terms",
    intake: true,
    body: html`<p>Paste only the lines you need. Leave out private addresses, access codes, payment details and other personal information.</p>
    ${b.offers.length ? U.select("earlier", "Compare with", id, options) : null}
    <label class="field"><span>Estimate or agreement</span>
      <textarea name="selection" id="paste-selection" rows="6" required spellcheck="false" autocapitalize="off" autocorrect="off" placeholder="Company: Example Movers&#10;Total: $1,250&#10;Pickup: June 17, 2027"></textarea>
      <small>Use separate labeled lines with US dollars and a year. Up to 200 KB of plain text.</small>
    </label>
    ${hint("Reading happens in this tab. Homer discards the full selection after reading it. Only entries you review can become part of a saved copy. Keep the original separately.")}
    ${button("agreementManual", "Enter the terms by hand", "link", "edit")}`,
  };
}

export function readForm(b, fd) {
  const id = fd.get("earlier") || "";
  if (id && !E.byId(b.offers, id))
    throw new Error("The earlier offer is unavailable. Select another version.");
  return { id, reading: Reading.read(fd.get("selection")) };
}

function priorities(review) {
  if (!review.priorities.length)
    return hint("Check the full terms, including fees, protection and changes to dates.");
  return html`<ol class="term-priorities">${review.priorities.map(
    (q) => html`<li><strong>${Paperwork.topics[q.topic].title}</strong>
    <p>${q.reason}</p>${hint(q.ask)}</li>`,
  )}</ol>`;
}
function context(line) {
  return html`<p class="line-text"><small>Line ${line.line}</small> ${line.excerpt ?? "Check the original wording."}</p>`;
}
function checkAmounts({ prices, unresolved }) {
  if (!prices?.blocked.some((k) => unresolved.includes(k))) return null;
  if (prices.issue === "currency")
    return hint(
      "Check the currency throughout the document. Only use confirmed US dollar amounts.",
    );
  if (!prices.questions?.length)
    return hint(
      "The price check could not cover the whole selection. Check every page in the original.",
    );
  const notes = prices.questions
    .filter((q) => unresolved.includes(q.role))
    .map(({ role, lines }) => {
      const where = lines.length === 1 ? `line ${lines[0]}` : `lines ${lines.join(" and ")}`;
      return `Check the ${Reading.fields[role].toLowerCase()} on ${where}.`;
    });
  const help =
    prices.issue === "private"
      ? "To compare the amounts, open “Check charges & credits” and paste only the price lines. Leave out codes and personal information."
      : "Use “Check charges & credits” below to compare the amounts.";
  return hint(`${notes.join(" ")} ${help}`);
}
function checkDates(issue) {
  const name = Reading.fields[issue.field];
  if (issue.limited)
    return warning(
      `${name} left open. Review the original before entering a date. Part of this selection was too long to check.`,
    );
  const extra = issue.count > 1 ? " Check all other mentions too." : "";
  return warning(
    `${name} left open. Compare lines ${issue.anchor} and ${issue.line}. The date may have changed.${extra}`,
  );
}
export function suggestions(reading, prior) {
  const review = Reading.compare(prior?.terms, reading.terms, E.dayLocal(), reading);
  const unclear = reading.unresolved.filter(
    (field) => !reading.dateIssues?.some((item) => item.field === field),
  );
  return html`<div class="paperwork">
     <div id="first-pass">
       <h3>${prior ? "First look at the changes" : "Check before you decide"}</h3>
       ${priorities(review)}
     </div>
     ${unclear.length ? warning(`Unclear in the original · ${unclear.map((key) => Reading.fields[key]).join(", ")}. Enter only what you can confirm.`) : null}
     ${reading.dateIssues?.map(checkDates)}
     ${checkAmounts(reading)}
     ${
       reading.hints.length
         ? html`<details><summary>Check labeled lines (${reading.hints.length})</summary>
       ${reading.hints.map(
         (
           row,
         ) => html`<div class="passage"><strong>${Reading.fields[row.field]} · ${row.used ? "Suggested" : "Left open"}</strong>
       ${context(row)}</div>`,
       )}</details>`
         : warning("No supported labels found. Enter the details by hand.")
     }
     ${reading.sections.length ? hint("Check the context of each mention. It may describe an exception. Up to three examples are shown per topic.") : null}
     ${reading.sections.map(
       (
         group,
       ) => html`<details><summary>${Paperwork.topics[group.topic].title} (${group.count})</summary>
       <p>${Paperwork.topics[group.topic].ask}</p>${group.passages.map(context)}</details>`,
     )}
     ${reading.skipped ? warning("Some lines were too long to check. Review them in the original.") : null}
     ${hint("Use the original lines to check your entries. Review the result before saving.")}
    </div>`;
}
function differences(changes) {
  if (!changes.length) return hint("No changes in these fields. Check the full wording.");
  return html`<ul class="term-diff">${changes.map((c) => html`<li><strong>${c.name}</strong> · ${c.from} → ${c.to}</li>`)}</ul>`;
}
export function summary(b, o, previous, changes, featured = false) {
  const review = Reading.compare(previous.terms, o.terms);
  const title = html`${changes.length ? "Changes from" : "Compare with"} ${label(b, previous)}`;
  return html`<div class="changes">${featured ? html`<h3>${title}</h3>` : html`<h4>${title}</h4>`}
    ${priorities(review)}
    <details><summary>Recorded differences (${changes.length})</summary>${differences(changes)}</details>
    ${button("clarify", "Draft a request for clarification", "link", "file", o.id)}
  </div>`;
}
export function request(b, o) {
  if (!o) throw new Error("Reopen this offer first.");
  const previous = E.byId(b.offers, o.baselineId);
  if (!previous) throw new Error("The earlier offer is no longer available.");
  return Reading.compare(previous.terms, o.terms).request;
}

function reviewOffer(next, reading) {
  const o = next.offers.at(-1);
  const old = E.byId(next.offers, o.baselineId);
  const current = Reading.compare(old?.terms, o.terms, E.dayLocal(), reading);
  const issues = E.conflicts({ ...next, selected: o.id }, false);
  const ledger = E.receipts(next, o.id);
  const corrected = reading?.hints
    .filter((h) => h.used && !Reading.sameField(h.field, reading.terms, o.terms))
    .map((h) => Reading.fields[h.field]);
  return html`<p class="kicker">${E.OFFER[o.kind]}</p>
     <h3>${o.terms.vendor} · ${E.priceText(o.terms.total)}</h3>
     <p>${old ? `Compared with ${label(next, old)}` : "A separate offer"}</p>
     ${ledger.review ? warning(ledger.review) : null}
     ${ledger.included ? hint(`Earlier receipts on this version · ${ledger.included} · ${E.dollars(ledger.linkedCents)} net. Check each credit.`) : null}
     ${priorities(current)}
     ${corrected?.length ? hint(`Edited after reading · ${corrected.join(", ")}`) : null}
     ${old ? html`<h4>What changed</h4>${differences(E.offerReview(next, o).changes)}` : null}
     ${issues.map(warning)}
     <details><summary>All terms to save</summary>${datalist([...E.termRows(o.terms), V.sizeKey(next, o)])}</details>
     <details><summary>Questions to ask</summary><pre>${current.request}</pre>
       ${hint("Check against your copy. Saving a revision also gives you an editable draft.")}</details>
     ${o.kind === "agreed" ? warning("Use agreed terms only if both sides have already agreed. Keep the signed copy.") : null}
     ${hint("Saving leaves your selection, dates and payments alone. It doesn’t sign or accept an agreement.")}`;
}
function reviewBooking(next) {
  const row = T.all(next).at(-1);
  const prior = T.earlier(next, row.id)[0];
  const changes = prior
    ? D.differences(prior.terms, row.terms).map((c) => ({ name: c.key, from: c.old, to: c.value }))
    : [];
  const issues = T.issues(row.terms, {
    ...E.dates(next),
    delivery: next.profile.deliveryOn || E.chosen(next)?.terms.delivery?.latestOn || null,
  });
  return html`<h3>Check the confirmation</h3>
     ${datalist(D.bookingFields(row.terms))}
     ${prior ? html`<h4>Changes from ${prior.terms.vendor} · ${E.instant(prior.occurredAt)}</h4>${differences(changes)}` : null}
     ${issues.map(warning)}
     ${hint("Saving records these details. It won’t change your move dates, make a booking or pay a bill.")}`;
}

// Review the result of the real write on an isolated copy. Capture the book
// identity and every form input, including raw money and version choices.
// Books are immutable between edits. Neither the reading nor this temporary
// receipt goes into the book, export or print data.
function signature(fd) {
  return JSON.stringify([...fd].filter(([k]) => k !== "checkedTerms"));
}
export function stage(view, b, fd) {
  if (!view.reviewTerms) throw new Error("Open the terms form first.");
  const next = E.update(b, (n) => view.apply(n, fd));
  const preview =
    view.reviewTerms === "booking" ? reviewBooking(next) : reviewOffer(next, view.reading);
  const snapshot = signature(fd);
  const day = E.dayLocal();
  return {
    panel: html`<div class="paperwork review-result">
        ${preview}
        ${view.reviewTerms === "booking" ? null : Loss.link()}
        ${button("editTerms", "Edit entries", "link", "edit")}
        ${check("checkedTerms", "I checked these entries against the original.", false)}
      </div>`,
    verify(sheet, base, final) {
      if (view !== sheet || b !== base || signature(final) !== snapshot || day !== E.dayLocal())
        throw new Error("The details changed. Review the current terms again.");
      if (final.get("checkedTerms") !== "on")
        throw new Error("Check the entries against your original and tick the box to save.");
    },
  };
}
