import * as Bids from "./bids.mjs";
import * as Decide from "./decide.mjs";
import * as E from "./engine.mjs";
import * as R from "./records.mjs";
import * as U from "./ui.mjs";

const { html, button, warning } = U;

function account(book, providers) {
  const { summary, repeated, outside } = providers;
  return html`<details class="bid-count"><summary>${summary}</summary>
 <p>Count each apparent provider once when there’s a written amount above zero, a named carrier and no flagged blanks. Similar names, shared registrations, versions and shortlist links can overlap. This cannot establish independence or reliability.</p>
 <p class="caption">${repeated} more in the same groups · ${outside.size} outside the count</p>
 ${outside.size ? html`<ul>${book.offers.map((offer, i) => (outside.has(offer.id) ? html`<li><strong>#${i + 1} · ${offer.terms.vendor}</strong> · ${Bids.omission[outside.get(offer.id)]}</li>` : null))}</ul>` : null}
 </details>`;
}
export function shortcut(book) {
  if (!book.offers.length) return null;
  return html`<div class="bid-shortcut">${account(book, Bids.providers(book))}
 <div class="actions">${book.offers.length >= 3 ? button("threeStart", "Compare three offers", "outline", "movers") : null}
 ${button("print", "Print comparison", "link", "print", "movers")}
 ${book.offers.length >= 2 ? button("compare", "Compare all", "link") : null}</div></div>`;
}
function chooser(book, s, other) {
  const options = Object.fromEntries(
    book.offers.flatMap((o, i) => {
      if (o.id === other.id) return [];
      return [
        [
          o.id,
          `#${i + 1} · ${o.terms.vendor} · ${E.OFFER[o.kind]}${book.selected === o.id ? " · In plan" : ""}`,
        ],
      ];
    }),
  );
  return U.select(`bid${s.letter}`, `Offer ${s.letter}`, s.id, options);
}
const sourceButton = (s) =>
  button("bidSource", `Open ${s.letter} · offer #${s.number}`, "outline small", "arrow", s.id);
function prompt(book, step) {
  const number = book.offers.findIndex((o) => o.id === step.source) + 1;
  return html`<li><strong>${step.label}</strong> · ${step.detail}
 <div>${button("bidSource", `Review offer #${number}`, "link", "arrow", step.source)}</div></li>`;
}
function first(book, p) {
  return html`<div class="bid-first" id="bid-first" tabindex="-1">
 ${p.disputed ? warning("Pause before paying or handing over your things. Check the original with an office you found independently.") : html`<p class="kicker">First checks</p>`}
 <ol>${prompt(book, p.next[0])}</ol>
 ${p.next.length > 1 ? html`<details><summary>${p.next.length - 1} more ${p.next.length === 2 ? "check" : "checks"}</summary><ol start="2">${p.next.slice(1).map((x) => prompt(book, x))}</ol></details>` : null}
 ${
   p.related.length
     ? html`<details><summary>Where these concerns came from (${p.related.length})</summary>
 <p>These records may be connected. The finding belongs to the offer where it was recorded. Check the original before drawing conclusions.</p>
 <ul>${p.related.map((r) => prompt(book, r))}</ul></details>`
     : null
 }
 <details><summary>${E.route(book.profile).title}</summary>${U.regulator(book.profile)}</details></div>`;
}

// Keep each label with its two values when space or text size requires
// a vertical layout. Amounts can wrap at the dash on a narrow phone.
function rows(data) {
  return html`<dl class="bid-rows">${data.map(
    ([name, left, right]) => html`<div><dt>${name}</dt>
 <dd><span>A</span>${left}</dd><dd><span>B</span>${right}</dd></div>`,
  )}</dl>`;
}
function who(s) {
  const t = s.offer.terms;
  return html`<div><span class="kicker">${s.label} · ${E.ROLE[t.role]}</span>
 <h3>${t.vendor}</h3>
 <p class="caption">${E.OFFER[s.offer.kind]} · ${E.PRICE[t.quoteType]}</p>
 <p>${t.carrier ? `Named carrier · ${t.carrier}` : t.role === "carrier" ? "Listed as the carrier" : "Carrier not named"}</p>
 ${s.handoff.parties.map((party, i) => html`<p class="caption">${i ? "Carrier" : "Company"} · ${party.label}</p>`)}
 ${s.omission ? html`<p class="concern">Outside count · ${Bids.omission[s.omission]}</p>` : null}</div>`;
}
function expenses(p) {
  const { a, b, difference: d } = p;
  return html`<div class="bid-cost">
 <p class="kicker">B compared with A</p><h3>${d.message}</h3>
 ${U.datalist([
   ["Quoted totals", d.quoteText],
   ["With known extras", d.knownText],
 ])}
 ${rows([
   ["Quote", E.priceText(a.offer.terms.total), E.priceText(b.offer.terms.total)],
   ["Separate prices", a.scope.additions, b.scope.additions],
   ["Known subtotal", a.scope.subtotal, b.scope.subtotal],
   ["Deposit requested", E.priceText(a.offer.terms.deposit), E.priceText(b.offer.terms.deposit)],
 ])}
 <p class="caption">No deposit is added here. The subtotals leave out unpriced work and changes to the load. Confirm the full price in writing.</p>
 <details><summary>How the range works</summary><p>${Bids.method}</p>
 <p>The quote may be verbal, proposed, hourly or nonbinding. These figures compare paperwork. They cannot predict the final bill or tell you what to pay.</p></details>
 </div>`;
}
function work(p) {
  const { a, b } = p;
  const different = a.scope.planned !== b.scope.planned;
  return html`<div class="bid-work"><h3>What’s covered?</h3>
 ${different ? warning("The planned carton counts differ. Check both against the same load.") : null}
 ${rows([
   ["Loose items", a.counts, b.counts],
   ["Boxes", a.boxes, b.boxes],
   ["Services", a.serviceStatus, b.serviceStatus],
   ...a.scope.services.map((s, i) => [
     R.SERVICE[s.service],
     s.summary,
     b.scope.services[i].summary,
   ]),
 ])}
 ${
   p.lines.length
     ? html`<details><summary>Different counts on ${p.lines.length} ${p.lines.length === 1 ? "line" : "lines"}</summary>
 <p>Unchecked means there’s no recorded answer. Zero means the item was omitted.</p>
 ${rows(p.lines.map((r) => [`${E.tag(r.piece)} · ${r.piece.label} · ${r.expected} on your list`, r.a ?? "Unchecked", r.b ?? "Unchecked"]))}</details>`
     : null
 }
 <details><summary>Terms that differ (${p.changes.length})</summary>
 ${p.changes.length ? rows(p.changes.map((c) => [c.name, c.from, c.to])) : html`<p>Compare each original. Matching entries can still leave questions.</p>`}
 </details></div>`;
}
function record(s) {
  const t = s.offer.terms;
  const details = [
    ...s.handoff.concerns,
    ...s.handoff.gaps,
    ...s.access,
    ...s.scope.findings,
    ...s.prompts
      .filter((x) => !["dispute", "access", "identity"].includes(x.kind))
      .map((x) => x.detail),
  ];
  return html`<div class="bid-source"><p class="kicker">${s.label} · ${E.OFFER[s.offer.kind]}</p>
 <h3>${t.vendor}</h3>
 <div class="actions">${sourceButton(s)}</div>
 <details><summary>Check ${s.letter} · dates, payment & protection</summary>
 ${details.length ? html`<ul>${[...new Set(details)].map((text) => html`<li>${text}</li>`)}</ul>` : null}
 ${U.datalist(E.termRows(t))}
 <p class="caption">Use the original paperwork to confirm dates, the valuation you chose, exceptions and cancellation terms.</p>
 ${button("bidFull", "Open full question list", "link", "file", s.id)}
 </details></div>`;
}
function pairLetters(first, second, source) {
  const explain = (side) => {
    const letter = "ABC"[source.ids.indexOf(side.id)];
    if (letter === side.letter) return null;
    return letter
      ? `Offer #${side.number} is ${side.letter} here and ${letter} in the three-offer review.`
      : `Offer #${side.number} is outside your three-offer review.`;
  };
  const notes = [explain(first), explain(second)].filter(Boolean);
  return notes.length ? html`<p class="caption">${notes.join(" ")}</p>` : null;
}
export function panel(book, selection = Decide.start(book), source = null) {
  const p = Decide.pair(book, selection),
    { a, b } = p;
  return {
    title: "Compare offers",
    temporary: true,
    bidChoice: p.selection,
    body: html`${p.disputed ? first(book, p) : null}<div class="bid-choice" id="bid-versions">
    ${U.pair(chooser(book, a, b), chooser(book, b, a))}
    <div class="line">${button("bidSwap", "Swap A and B", "link")}<small>Your plan stays the same.</small></div>
    ${source ? pairLetters(a, b, source) : book.offers.length >= 3 ? button("threeAdd", "Add a third offer", "link", "plus") : null}
    <span class="sr" role="status" id="bid-status"></span>
    </div>
    ${p.disputed ? null : first(book, p)}
    ${p.common ? warning(`${Bids.overlap[p.common]} Check the original names and registrations. A check on one offer never clears another.`) : null}
    <h3 class="sr">Who takes custody?</h3><div class="bid-who">${who(a)}${who(b)}</div>
    ${expenses(p)}
    <div class="actions">${button("bidQuestions", "Questions for A", "outline", "file", a.id)}${button("bidQuestions", "Questions for B", "outline", "file", b.id)}</div>
    ${work(p)}
    ${record(a)}${record(b)}
    ${account(book, p.providers)}
    <div class="actions">${button("bidTable", "Full comparison", "link", "movers")}${button("bidTop", "Back to offers A and B", "link")}</div>`,
  };
}
